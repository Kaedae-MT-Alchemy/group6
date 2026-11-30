import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend.dart';
import '../core/result.dart';

/// Authenticated user profile with server-trusted role.
class UserProfile {
  final String id;
  final String email;
  final String displayName;
  final String role;
  final String? organizationId;
  final bool emailVerified;

  const UserProfile({
    required this.id,
    required this.email,
    required this.displayName,
    required this.role,
    this.organizationId,
    this.emailVerified = false,
  });

  bool get isLearner => role == 'learner';
  bool get isEmployer => role == 'employer' || role == 'trainer';
  bool get isAdmin => role == 'administrator';

  /// Route this role should land on after sign-in.
  String get homeRoute => switch (role) {
        'administrator' => '/admin',
        'trainer' => '/trainer',
        'employer' => '/employer',
        _ => '/dashboard',
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: '${json['id']}',
        email: '${json['email'] ?? ''}',
        displayName: '${json['display_name'] ?? ''}',
        role: '${json['role'] ?? 'learner'}',
        organizationId: json['organization_id']?.toString(),
        emailVerified: json['email_verified'] == true,
      );
}

/// Real authentication against Supabase Auth + profiles table.
///
/// Roles come only from backend data — never from a client selection.
class AuthRepository {
  AuthRepository({BackendAccessor? backend})
      : _backend = backend ?? const BackendAccessor();

  final BackendAccessor _backend;

  bool get isConfigured => _backend.isConfigured;

  SupabaseClient? get _client => _backend.clientOrNull;

  GoTrueClient? get _auth => _client?.auth;

  /// Emits profile updates on sign-in/out/token refresh.
  Stream<AuthState> get authStates {
    final auth = _auth;
    if (auth == null) return const Stream.empty();
    return auth.onAuthStateChange;
  }

  User? get currentUser => _auth?.currentUser;

  /// Loads the trusted profile row for [userId].
  Future<Result<UserProfile>> loadProfile(String userId) async {
    if (!isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final row = await _client!
          .from('profiles')
          .select()
          .eq('id', userId)
          .maybeSingle();
      if (row == null) {
        return const Failure(
            AppFailure('Profile not found. Contact an administrator.', code: 'not_found'));
      }
      return Success(UserProfile.fromJson(row));
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not load your profile.'));
    }
  }

  Future<Result<UserProfile>> signUp({
    required String email,
    required String password,
    required String displayName,
    String role = 'learner',
    String? organizationName,
  }) async {
    if (!isConfigured) return const Failure(AppFailure.unconfigured());
    // Role is a request; the DB trigger / default enforces allowed values.
    if (!const {'learner', 'employer', 'trainer'}.contains(role)) {
      return const Failure(
          AppFailure('That account type cannot self-register.', code: 'validation'));
    }
    try {
      final res = await _auth!.signUp(
        email: email.trim(),
        password: password,
        data: {
          'display_name': displayName.trim(),
          'requested_role': role,
          if (organizationName != null && organizationName.isNotEmpty)
            'organization_name': organizationName.trim(),
        },
      );
      final user = res.user;
      if (user == null) {
        return const Failure(AppFailure(
            'Sign-up could not be completed. Try again or contact support.'));
      }
      if (res.session == null) {
        // Email confirmation required — profile is created after verify.
        return Success(UserProfile(
          id: user.id,
          email: user.email ?? email,
          displayName: displayName,
          role: role,
          emailVerified: false,
        ));
      }
      final profile = await loadProfile(user.id);
      if (profile is Success<UserProfile>) return profile;
      // Profile row may lag slightly after first session.
      return Success(UserProfile(
        id: user.id,
        email: user.email ?? email,
        displayName: displayName,
        role: role,
        emailVerified: true,
      ));
    } on AuthException catch (e) {
      return Failure(AppFailure(e.message, code: e.statusCode ?? 'auth'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Sign-up failed. Please try again.'));
    }
  }

  Future<Result<UserProfile>> signIn({
    required String email,
    required String password,
  }) async {
    if (!isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final res = await _auth!.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = res.user;
      if (user == null) {
        return const Failure(
            AppFailure('Sign-in failed. Check your email and password.'));
      }
      final profile = await loadProfile(user.id);
      if (profile is Success<UserProfile>) return profile;
      return Success(UserProfile(
        id: user.id,
        email: user.email ?? email,
        displayName: user.userMetadata?['display_name']?.toString() ??
            email.split('@').first,
        role: 'learner',
        emailVerified: user.emailConfirmedAt != null,
      ));
    } on AuthException catch (e) {
      return Failure(AppFailure(_mapAuthMessage(e),
          code: e.statusCode ?? 'auth'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Sign-in failed. Please try again.'));
    }
  }

  Future<Result<void>> signOut() async {
    if (!isConfigured) return const Success(null);
    try {
      await _auth!.signOut();
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Sign-out failed. You may still be signed in on the server.'));
    }
  }

  Future<Result<void>> sendPasswordReset(String email) async {
    if (!isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      await _auth!.resetPasswordForEmail(email.trim());
      return const Success(null);
    } on AuthException catch (e) {
      return Failure(AppFailure(_mapAuthMessage(e), code: e.statusCode ?? 'auth'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not send the reset link.'));
    }
  }

  Future<Result<void>> resendConfirmation(String email) async {
    if (!isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      await _auth!.resend(email: email.trim(), type: OtpType.signup);
      return const Success(null);
    } on AuthException catch (e) {
      return Failure(AppFailure(_mapAuthMessage(e), code: e.statusCode ?? 'auth'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not resend the confirmation email.'));
    }
  }

  Future<Result<UserProfile>> updatePassword(String newPassword) async {
    if (!isConfigured) return const Failure(AppFailure.unconfigured());
    final user = currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized('Sign in first.'));
    try {
      await _auth!.updateUser(UserAttributes(password: newPassword));
      return await loadProfile(user.id);
    } on AuthException catch (e) {
      return Failure(AppFailure(_mapAuthMessage(e), code: e.statusCode ?? 'auth'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Password update failed.'));
    }
  }

  Future<Result<UserProfile>> updateDisplayName(String name) async {
    if (!isConfigured) return const Failure(AppFailure.unconfigured());
    final user = currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized('Sign in first.'));
    try {
      await _auth!.updateUser(UserAttributes(data: {'display_name': name.trim()}));
      await _client!
          .from('profiles')
          .update({'display_name': name.trim()}).eq('id', user.id);
      return await loadProfile(user.id);
    } on AuthException catch (e) {
      return Failure(AppFailure(_mapAuthMessage(e), code: e.statusCode ?? 'auth'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not update your profile.'));
    }
  }

  static String _mapAuthMessage(AuthException e) {
    final msg = e.message.toLowerCase();
    if (msg.contains('invalid login')) {
      return 'Email or password is incorrect.';
    }
    if (msg.contains('email not confirmed')) {
      return 'Confirm your email address before signing in.';
    }
    if (msg.contains('already registered')) {
      return 'An account with that email already exists.';
    }
    if (msg.contains('password should be')) {
      return 'Password does not meet the minimum requirements.';
    }
    return e.message;
  }
}

/// Indirection so tests can inject a fake backend without Supabase.
class BackendAccessor {
  const BackendAccessor();

  bool get isConfigured => Backend.isConfigured;

  SupabaseClient? get clientOrNull =>
      Backend.isConfigured ? Backend.client : null;
}
