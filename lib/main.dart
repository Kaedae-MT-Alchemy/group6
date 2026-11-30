import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/backend.dart';
import 'core/local_cache.dart';
import 'routes.dart';
import 'state/cart_provider.dart';
import 'state/providers.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Backend.init();
  final cache = await LocalCache.open();

  runApp(
    ProviderScope(
      overrides: [
        localCacheProvider.overrideWithValue(cache),
      ],
      child: const MtAlchemyApp(),
    ),
  );
}

class MtAlchemyApp extends ConsumerStatefulWidget {
  const MtAlchemyApp({super.key});

  @override
  ConsumerState<MtAlchemyApp> createState() => _MtAlchemyAppState();
}

class _MtAlchemyAppState extends ConsumerState<MtAlchemyApp> {
  late final RouteFactory _onGenerateRoute;

  @override
  void initState() {
    super.initState();
    // Bound once; WidgetRef is adapted to the container for route guards.
    _onGenerateRoute = createOnGenerateRoute(ref);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when cart badge count changes (scoped, not whole tree).
    ref.watch(cartProvider.select((c) => c.cartCount));
    ref.watch(userProfileProvider);

    return MaterialApp(
      title: 'MT Alchemy — Corporate Platform',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      onGenerateRoute: _onGenerateRoute,
      initialRoute: '/',
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.mouse,
          PointerDeviceKind.touch,
          PointerDeviceKind.stylus,
          PointerDeviceKind.trackpad,
        },
      ),
    );
  }
}

/// Honest banner when the backend is not configured.
class BackendStatusBanner extends ConsumerWidget {
  const BackendStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (Backend.isConfigured) return const SizedBox.shrink();
    return Material(
      color: AppColors.softYellow,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Backend not configured — demo mode. Auth, payments and persistence are unavailable. See README → Setup.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
