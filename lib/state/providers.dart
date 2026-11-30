import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import '../core/backend.dart';
import '../core/local_cache.dart';
import '../repositories/auth_repository.dart';
import '../repositories/catalog_repository.dart';
import '../repositories/learning_repository.dart';
import '../repositories/order_repository.dart';
import '../repositories/portal_repository.dart';

/// Set once in main() before runApp.
final localCacheProvider = Provider<LocalCache>((ref) =>
    throw UnimplementedError('Override localCacheProvider in main'));

final authRepositoryProvider = Provider<AuthRepository>((ref) => AuthRepository());

final courseRepositoryProvider = Provider<CourseRepository>(
    (ref) => CourseRepository(cache: ref.watch(localCacheProvider)));

final productRepositoryProvider =
    Provider<ProductRepository>((ref) => ProductRepository());

final enquiryRepositoryProvider = Provider<EnquiryRepository>((ref) => EnquiryRepository());

final cartRepositoryProvider = Provider<CartRepository>(
    (ref) => CartRepository(cache: ref.watch(localCacheProvider)));

final orderRepositoryProvider = Provider<OrderRepository>((ref) => OrderRepository());

final digitalLibraryRepositoryProvider =
    Provider<DigitalLibraryRepository>((ref) => DigitalLibraryRepository());

final quizRepositoryProvider = Provider<QuizRepository>((ref) => QuizRepository());

final progressRepositoryProvider =
    Provider<ProgressRepository>((ref) => ProgressRepository());

final certificateRepositoryProvider =
    Provider<CertificateRepository>((ref) => CertificateRepository());

/// Current authenticated user (null when signed out or backend off).
final currentUserProvider = StreamProvider<User?>((ref) {
  final auth = ref.watch(authRepositoryProvider);
  if (!auth.isConfigured) return const Stream.empty();
  return auth.authStates.map((e) => e.session?.user);
});

/// Trusted profile (role from backend). Null when signed out.
final userProfileProvider = FutureProvider<UserProfile?>((ref) async {
  final user = await ref.watch(currentUserProvider.future);
  if (user == null) return null;
  final auth = ref.watch(authRepositoryProvider);
  final result = await auth.loadProfile(user.id);
  return result.dataOrNull;
});

/// Convenience auth status for guards.
final authGateProvider = Provider<AuthGate>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  final profile = ref.watch(userProfileProvider).valueOrNull;
  if (user == null) return const AuthGate.signedOut();
  if (profile == null) return AuthGate.loading(user.id);
  return AuthGate.signedIn(profile);
});

enum AuthStatus { signedOut, loading, signedIn, unconfigured }

class AuthGate {
  final AuthStatus status;
  final UserProfile? profile;

  const AuthGate.signedOut()
      : status = AuthStatus.signedOut,
        profile = null;

  const AuthGate.loading(String userId)
      : status = AuthStatus.loading,
        profile = null;

  const AuthGate.signedIn(this.profile)
      : status = AuthStatus.signedIn;

  const AuthGate.unconfigured()
      : status = AuthStatus.unconfigured,
        profile = null;

  bool get isSignedIn => status == AuthStatus.signedIn;
  bool get canEnterLearner =>
      isSignedIn && (profile!.isLearner || profile!.isEmployer || profile!.isAdmin);
  bool get canEnterEmployer =>
      isSignedIn && (profile!.isEmployer || profile!.isAdmin);
  bool get canEnterAdmin => isSignedIn && profile!.isAdmin;
}

/// Portal repository scoped to the signed-in organisation.
final portalRepositoryProvider = Provider<PortalRepository?>((ref) {
  final profile = ref.watch(userProfileProvider).valueOrNull;
  if (profile == null) return null;
  return PortalRepository(organizationId: profile.organizationId);
});

final adminRepositoryProvider = Provider<AdminRepository>((ref) => AdminRepository());

/// Backend configuration flag for UI banners.
final backendConfiguredProvider = Provider<bool>((ref) => Backend.isConfigured);
