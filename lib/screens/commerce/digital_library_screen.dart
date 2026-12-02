import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/backend.dart';
import '../../data/brand_data.dart';
import '../../state/learning_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/common.dart';

class DigitalLibraryScreen extends ConsumerStatefulWidget {
  const DigitalLibraryScreen({super.key});

  @override
  ConsumerState<DigitalLibraryScreen> createState() =>
      _DigitalLibraryScreenState();
}

class _DigitalLibraryScreenState extends ConsumerState<DigitalLibraryScreen> {
  String? _downloadingId;

  String _idOf(Map<String, dynamic> item) => '${item['id'] ?? ''}'.trim();

  String _nameOf(Map<String, dynamic> item) {
    final direct = item['name']?.toString().trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final product = item['products'];
    if (product is Map && product['name'] != null) {
      return '${product['name']}'.trim();
    }
    return 'Digital product';
  }

  String _purchasedOf(Map<String, dynamic> item) {
    final direct = item['purchased']?.toString().trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final granted = item['granted_at']?.toString().trim();
    if (granted == null || granted.isEmpty) return '—';
    return granted.length >= 10 ? granted.substring(0, 10) : granted;
  }

  String _fileOf(Map<String, dynamic> item) {
    final meta = item['file_meta']?.toString().trim();
    if (meta != null && meta.isNotEmpty) return meta;
    final legacy = item['file']?.toString().trim();
    if (legacy != null && legacy.isNotEmpty) return legacy;
    final product = item['products'];
    if (product is Map && product['file_path'] != null) {
      final path = '${product['file_path']}'.trim();
      if (path.isNotEmpty) return path.split('/').last;
    }
    return 'Digital download';
  }

  void _preview(BuildContext context, Map<String, dynamic> item) {
    final name = _nameOf(item);
    final purchased = _purchasedOf(item);
    final file = _fileOf(item);
    final match = Content.products.where((p) => p.name == name);
    final blurb = match.isEmpty ? null : match.first.blurb;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Tag(label: 'VERIFIED PURCHASE', color: AppColors.success),
            const SizedBox(height: 12),
            if (blurb != null)
              Text(blurb, style: const TextStyle(height: 1.6, fontSize: 14)),
            const SizedBox(height: 12),
            Text(
              'Purchased: $purchased\nFormat: $file',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.muted,
                height: 1.6,
              ),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _download(
    BuildContext context,
    Map<String, dynamic> item,
  ) async {
    final id = _idOf(item);
    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Missing download entitlement reference.'),
        ),
      );
      return;
    }

    setState(() => _downloadingId = id);
    final res = await ref.read(libraryProvider.notifier).download(id);
    if (!mounted) return;
    setState(() => _downloadingId = null);

    await res.when(
      success: (url) async {
        final uri = Uri.tryParse(url);
        if (uri == null || !await canLaunchUrl(uri)) {
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Download link could not be opened on this device.'),
            ),
          );
          return;
        }
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      failure: (f) async {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(f.message)),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider);

    return AppShell(
      route: '/library',
      child: Band(
        color: AppColors.bg,
        padding: const EdgeInsets.symmetric(vertical: 42),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const SectionHeader(
                  eyebrow: 'Digital Library',
                  title: 'Your purchased toolkits & downloads',
                  subtitle:
                      'Files are issued via signed URLs after verifying your account entitlement.',
                ),
                GhostButton(
                  label: 'Refresh',
                  icon: Icons.refresh_rounded,
                  compact: true,
                  onPressed: () => ref.read(libraryProvider.notifier).refresh(),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (!Backend.isConfigured) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.softYellow.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.softYellow),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        color: AppColors.deepBlue, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        Backend.diagnosticMessage,
                        style: const TextStyle(fontSize: 13.5, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
            ],
            if (!lib.loaded)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (lib.error != null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lib.error!,
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    GhostButton(
                      label: 'Retry',
                      compact: true,
                      onPressed: () =>
                          ref.read(libraryProvider.notifier).refresh(),
                    ),
                  ],
                ),
              )
            else if (lib.items.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'No digital products yet',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Toolkits, card decks and manuals you purchase in the Store will appear here once your order is confirmed.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Visit Store',
                      compact: true,
                      onPressed: () => Navigator.pushNamed(context, '/store'),
                    ),
                  ],
                ),
              )
            else
              ResponsiveBuilder(
                builder: (context, type) {
                  Widget card(Map<String, dynamic> item) {
                    final id = _idOf(item);
                    final name = _nameOf(item);
                    final purchased = _purchasedOf(item);
                    final file = _fileOf(item);
                    final busy = _downloadingId == id;

                    return Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.deepBlue.withValues(alpha: .06),
                            blurRadius: 22,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  color: AppColors.purpleSoft,
                                  borderRadius: BorderRadius.circular(15),
                                ),
                                child: const Icon(
                                  Icons.description_rounded,
                                  color: AppColors.purple,
                                  size: 26,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Purchased: $purchased',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Tag(
                                label: 'VERIFIED',
                                color: AppColors.success,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.bg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.lock_outline_rounded,
                                  size: 16,
                                  color: AppColors.success,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    file,
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              PrimaryButton(
                                label: busy ? 'Preparing…' : 'Download',
                                icon: Icons.download_rounded,
                                compact: true,
                                onPressed:
                                    busy ? null : () => _download(context, item),
                              ),
                              GhostButton(
                                label: 'Preview',
                                compact: true,
                                onPressed: () => _preview(context, item),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ).animate().fadeIn(duration: 420.ms);
                  }

                  final perRow = type == ScreenType.mobile
                      ? 1
                      : type == ScreenType.tablet
                          ? 2
                          : 3;
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 18.0;
                      final w = constraints.maxWidth;
                      final itemW = perRow == 1
                          ? w
                          : (w - gap * (perRow - 1)) / perRow;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final item in lib.items)
                            SizedBox(width: itemW, child: card(item)),
                        ],
                      );
                    },
                  );
                },
              ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.deepBlue,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Row(
                children: [
                  Icon(Icons.shield_rounded,
                      color: AppColors.softYellow, size: 20),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Purchase verification: the server checks that your account owns this product before any download link is issued.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        height: 1.55,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
