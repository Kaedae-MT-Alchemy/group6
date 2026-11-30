import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'config/app_config.dart';
import 'core/backend.dart';
import 'core/local_cache.dart';
import 'routes.dart';
import 'services/realtime_service.dart';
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
    // Rebuild when cart badge count, profile, or backend status changes.
    ref.watch(cartProvider.select((c) => c.cartCount));
    ref.watch(userProfileProvider);
    ref.watch(backendStatusProvider);
    ref.watch(realtimeCoordinatorProvider);

    return MaterialApp(
      title: 'MT Alchemy — Alchemy360 Platform',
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

/// Accurate status banner distinguishing missing config from offline/error states.
class BackendStatusBanner extends ConsumerWidget {
  const BackendStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(backendStatusProvider);
    if (status == BackendStatus.connected ||
        status == BackendStatus.configured) {
      return const SizedBox.shrink();
    }

    final isConfigIssue = status == BackendStatus.configurationMissing ||
        status == BackendStatus.configurationInvalid;
    final canRetry = status == BackendStatus.unavailable ||
        status == BackendStatus.initializationError ||
        status == BackendStatus.error;

    final Color bgColor;
    final IconData icon;
    if (status == BackendStatus.unavailable) {
      bgColor = AppColors.softYellow;
      icon = Icons.wifi_off_rounded;
    } else if (isConfigIssue && !AppConfig.isProduction) {
      bgColor = AppColors.softYellow;
      icon = Icons.settings_suggest_rounded;
    } else if (status == BackendStatus.initializing) {
      bgColor = AppColors.purpleSoft;
      icon = Icons.sync_rounded;
    } else {
      bgColor = AppColors.danger.withValues(alpha: 0.14);
      icon = Icons.error_outline_rounded;
    }

    final String message = switch (status) {
      BackendStatus.initializing => 'Connecting to Alchemy360 backend…',
      BackendStatus.configurationMissing ||
      BackendStatus.configurationInvalid =>
        AppConfig.isProduction
            ? 'Service configuration error (${Backend.validation.summary}). Contact support.'
            : 'Preview mode (${Backend.statusLabel}: ${Backend.validation.summary}). '
                'Pass --dart-define-from-file=config/dev.json for live backend.',
      BackendStatus.unavailable =>
        'Backend is configured, but temporarily unreachable. Check your internet connection.',
      BackendStatus.initializationError ||
      BackendStatus.error =>
        Backend.diagnosticMessage,
      BackendStatus.configured || BackendStatus.connected => '',
    };

    return Material(
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.ink),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
            ),
            if (canRetry)
              TextButton.icon(
                onPressed: () =>
                    ref.read(backendStatusProvider.notifier).retry(),
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Retry'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.deepBlue,
                  visualDensity: VisualDensity.compact,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
