import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:mt_alchemy/data/models.dart';
import 'package:mt_alchemy/repositories/order_repository.dart';
import 'package:mt_alchemy/routes.dart';

import 'package:mt_alchemy/state/providers.dart';

/// Pumps every app route at mobile width. Any layout exception
/// (overflow, unbounded constraints, missing args handling) fails
/// the test at the offending route.
void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  const routes = [
    '/',
    '/about',
    '/services',
    '/upskilling',
    '/course',
    '/register',
    '/login',
    '/dashboard',
    '/player',
    '/quiz',
    '/certificate',
    '/store',
    '/product',
    '/cart',
    '/checkout',
    '/confirmation',
    '/orders',
    '/digital-library',
    '/insights',
    '/contact',
    '/employer',
    '/employer/employees',
    '/employer/assign',
    '/employer/reports',
    '/trainer',
    '/admin',
  ];

  testWidgets('every route builds at mobile width without errors',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    for (final r in routes) {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cartRepositoryProvider.overrideWithValue(_FakeCartRepository()),
          ],
          child: MaterialApp(
            onGenerateRoute: onGenerateRoute,
            initialRoute: r,
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 2));
      final err = tester.takeException();
      expect(err, isNull, reason: 'route $r');
    }
  });
}

class _FakeCartRepository extends CartRepository {
  _FakeCartRepository() : super(cache: null);

  @override
  Future<List<CartLine>> load(List<Product> catalogue) async => const [];

  @override
  Future<void> save(List<CartLine> lines) async {}

  @override
  Future<void> clear() async {}
}