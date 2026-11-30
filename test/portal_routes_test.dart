import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mt_alchemy/data/models.dart';
import 'package:mt_alchemy/repositories/auth_repository.dart';
import 'package:mt_alchemy/repositories/order_repository.dart';
import 'package:mt_alchemy/routes.dart';
import 'package:mt_alchemy/state/providers.dart';

class _NoOpCartRepository extends CartRepository {
  _NoOpCartRepository() : super(cache: null);
  @override
  Future<List<CartLine>> load(List<Product> catalogue) async => const [];
  @override
  Future<void> save(List<CartLine> lines) async {}
  @override
  Future<void> clear() async {}
}

class _AuthTestApp extends ConsumerWidget {
  final String route;
  const _AuthTestApp(this.route);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      onGenerateRoute: createOnGenerateRoute(ref),
      initialRoute: route,
    );
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  const adminProfile = UserProfile(
    id: 'admin-1',
    email: 'admin@mtalchemy.my',
    displayName: 'Test Admin',
    role: 'administrator',
    organizationId: 'org-1',
    emailVerified: true,
  );

  const portalRoutesToPump = [
    '/dashboard',
    '/player',
    '/quiz',
    '/certificate',
    '/orders',
    '/confirmation',
    '/employer',
    '/employer/employees',
    '/employer/assign',
    '/employer/reports',
    '/trainer',
    '/admin',
  ];

  testWidgets('all authenticated LMS, commerce, and portal routes render cleanly',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final r in portalRoutesToPump) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cartRepositoryProvider.overrideWithValue(_NoOpCartRepository()),
            authGateProvider.overrideWithValue(const AuthGate.signedIn(adminProfile)),
            userProfileProvider.overrideWith((ref) async => adminProfile),
          ],
          child: _AuthTestApp(r),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull, reason: 'authenticated route $r');
    }
  });
}
