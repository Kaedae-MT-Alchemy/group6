import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/result.dart';
import '../repositories/auth_repository.dart';
import 'providers.dart';

/// Auth actions used by login / register / reset screens.
class AuthController {
  AuthController(this._ref);

  final Ref _ref;

  AuthRepository get _repo => _ref.read(authRepositoryProvider);

  bool get isConfigured => _repo.isConfigured;

  Future<Result<UserProfile>> signIn({
    required String email,
    required String password,
  }) async {
    final result = await _repo.signIn(email: email, password: password);
    if (result is Success<UserProfile>) {
      _ref.invalidate(userProfileProvider);
      _ref.invalidate(currentUserProvider);
    }
    return result;
  }

  Future<Result<UserProfile>> signUp({
    required String email,
    required String password,
    required String displayName,
    String role = 'learner',
    String? organizationName,
  }) async {
    final result = await _repo.signUp(
      email: email,
      password: password,
      displayName: displayName,
      role: role,
      organizationName: organizationName,
    );
    if (result is Success<UserProfile>) {
      _ref.invalidate(userProfileProvider);
      _ref.invalidate(currentUserProvider);
    }
    return result;
  }

  Future<Result<void>> signOut() async {
    final result = await _repo.signOut();
    _ref.invalidate(userProfileProvider);
    _ref.invalidate(currentUserProvider);
    return result;
  }

  Future<Result<void>> sendPasswordReset(String email) =>
      _repo.sendPasswordReset(email);

  Future<Result<void>> resendConfirmation(String email) =>
      _repo.resendConfirmation(email);

  Future<Result<UserProfile>> updatePassword(String newPassword) async {
    final result = await _repo.updatePassword(newPassword);
    if (result is Success<UserProfile>) {
      _ref.invalidate(userProfileProvider);
    }
    return result;
  }

  Future<Result<UserProfile>> updateDisplayName(String name) async {
    final result = await _repo.updateDisplayName(name);
    if (result is Success<UserProfile>) {
      _ref.invalidate(userProfileProvider);
    }
    return result;
  }
}

final authControllerProvider =
    Provider<AuthController>((ref) => AuthController(ref));
