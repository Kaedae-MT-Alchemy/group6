import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_config.dart';
import '../../core/backend.dart';
import '../../data/models.dart';
import '../../state/learning_providers.dart';
import '../../state/providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

class ConfirmationScreen extends ConsumerStatefulWidget {
  const ConfirmationScreen({super.key});

  @override
  ConsumerState<ConfirmationScreen> createState() => _ConfirmationScreenState();
}

class _ConfirmationScreenState extends ConsumerState<ConfirmationScreen> {
  Order? _updatedOrder;
  bool _busy = false;
  String? _error;

  Future<void> _sandboxPay(Order order, String outcome) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref
        .read(orderRepositoryProvider)
        .recordSandboxPayment(order.id, outcome: outcome);
    if (mounted) {
      res.when(
        success: (updated) {
          setState(() {
            _busy = false;
            _updatedOrder = updated;
          });
          ref.read(ordersProvider.notifier).refresh();
          ref.read(libraryProvider.notifier).refresh();
        },
        failure: (f) {
          setState(() {
            _busy = false;
            _error = f.message;
          });
        },
      );
    }
  }

  Future<void> _payViaGateway(Order order) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref
        .read(orderRepositoryProvider)
        .createPaymentCheckout(order.id);
    if (!mounted) return;
    await res.when(
      success: (session) async {
        setState(() => _busy = false);
        final uri = Uri.tryParse(session.url);
        if (uri == null || !await canLaunchUrl(uri)) {
          if (!mounted) return;
          setState(() => _error = 'Could not launch payment link on this device.');
          return;
        }
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      },
      failure: (f) async {
        setState(() {
          _busy = false;
          _error = f.message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    final ordersState = ref.watch(ordersProvider);
    final Order? order = _updatedOrder ??
        (args is Order
            ? args
            : (ordersState.orders.isNotEmpty ? ordersState.orders.first : null));

    if (order == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 70, horizontal: 20),
        child: EmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'No order selected',
          message: Backend.isConfigured
              ? 'View your recent orders or browse the store.'
              : 'Checkout and order confirmation require a configured backend.',
          action: PrimaryButton(
            label: 'Go to store',
            onPressed: () => Navigator.pushNamed(context, '/store'),
          ),
        ),
      );
    }

    final isPaid = order.status == OrderStatus.paid ||
        order.status == OrderStatus.fulfilled;
    final isFailed = order.status == OrderStatus.failed ||
        order.status == OrderStatus.cancelled;
    final isPending = order.status == OrderStatus.pending;
    final hasPhysical =
        order.type == 'physical' || order.type == 'mixed' || order.lines.any((l) => !l.digital);
    final hasDigital =
        order.type == 'digital' || order.type == 'mixed' || order.lines.any((l) => l.digital);

    final Color badgeColor = isPaid
        ? AppColors.success
        : isFailed
            ? AppColors.danger
            : AppColors.warning;
    final IconData badgeIcon = isPaid
        ? Icons.check_rounded
        : isFailed
            ? Icons.close_rounded
            : Icons.hourglass_top_rounded;

    final String heading = isPaid
        ? 'Thank you for your order.'
        : isFailed
            ? 'Payment did not complete.'
            : 'Order created — awaiting payment.';

    final String subheading = isPaid
        ? 'Payment confirmed. Digital downloads are unlocked in your library.'
        : isFailed
            ? 'No charge was captured. You can review your orders or try again.'
            : 'Order ${order.displayId} is recorded in pending state until payment is confirmed.';

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Container(
            padding: const EdgeInsets.all(34),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.border),
              boxShadow: [
                BoxShadow(
                  color: badgeColor.withValues(alpha: .12),
                  blurRadius: 46,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: .15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(badgeIcon, size: 40, color: badgeColor),
                    ).animate().scale(
                        begin: const Offset(.6, .6),
                        end: const Offset(1, 1),
                        duration: 520.ms,
                        curve: Curves.elasticOut),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(heading,
                              style: const TextStyle(
                                  fontSize: 27, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                            subheading,
                            style: const TextStyle(
                                height: 1.55, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Wrap(
                  spacing: 18,
                  runSpacing: 18,
                  children: [
                    _Info(label: 'Order number', value: order.displayId),
                    _Info(label: 'Amount', value: order.amountLabel),
                    _Info(
                        label: 'Status',
                        value: OrderStatus.label(order.status)),
                    if (order.date.isNotEmpty)
                      _Info(label: 'Date', value: order.date),
                  ],
                ),
                if (isPending && Backend.isConfigured) ...[
                  const SizedBox(height: 22),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.softYellow.withValues(alpha: .22),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.softYellow),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppConfig.paymentSandbox && !AppConfig.isProduction
                              ? 'Payment & sandbox verification'
                              : 'Complete online payment',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: AppColors.ink),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Payments settle securely via signed gateway webhook and unlock your downloads automatically.',
                          style: TextStyle(
                              fontSize: 13, height: 1.5, color: AppColors.ink),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: 10),
                          Text(_error!,
                              style: const TextStyle(
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13)),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            PrimaryButton(
                              label: _busy
                                  ? 'Processing…'
                                  : 'Pay online (Billplz)',
                              icon: Icons.open_in_new_rounded,
                              compact: true,
                              onPressed: _busy
                                  ? () {}
                                  : () => _payViaGateway(order),
                            ),
                            if (AppConfig.paymentSandbox &&
                                !AppConfig.isProduction) ...[
                              GhostButton(
                                label: 'Complete sandbox payment',
                                compact: true,
                                onPressed: _busy
                                    ? () {}
                                    : () => _sandboxPay(order, OrderStatus.paid),
                              ),
                              GhostButton(
                                label: 'Simulate failed payment',
                                compact: true,
                                onPressed: _busy
                                    ? () {}
                                    : () =>
                                        _sandboxPay(order, OrderStatus.failed),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.bg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Items',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      const SizedBox(height: 10),
                      if (order.lines.isNotEmpty)
                        for (final l in order.lines)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                Icon(
                                    l.digital
                                        ? Icons.download_rounded
                                        : Icons.inventory_2_outlined,
                                    size: 16,
                                    color: AppColors.indigo),
                                const SizedBox(width: 8),
                                Expanded(
                                    child: Text('${l.name} ×${l.qty}',
                                        style: const TextStyle(fontSize: 14))),
                                Text(
                                    'RM${(l.price * l.qty).toStringAsFixed(2)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5)),
                              ],
                            ),
                          )
                      else
                        Text(
                          order.items.isNotEmpty ? order.items : 'Order items',
                          style: const TextStyle(height: 1.6, fontSize: 14.5),
                        ),
                      if (hasPhysical) ...[
                        const SizedBox(height: 14),
                        const Row(
                          children: [
                            Icon(Icons.local_shipping_rounded,
                                size: 18, color: AppColors.indigo),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Shipping information: tracking details are updated once the order is fulfilled.',
                                style: TextStyle(fontSize: 13.5),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (hasDigital && isPaid)
                      PrimaryButton(
                        label: 'Open digital library',
                        icon: Icons.download_rounded,
                        onPressed: () =>
                            Navigator.pushNamed(context, '/digital-library'),
                      ),
                    GhostButton(
                      label: 'View my orders',
                      onPressed: () => Navigator.pushNamed(context, '/orders'),
                    ),
                    GhostButton(
                      label: 'Continue shopping',
                      onPressed: () => Navigator.pushNamed(context, '/store'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ).animate().fadeIn(duration: 460.ms);
  }
}

class _Info extends StatelessWidget {
  final String label;
  final String value;
  const _Info({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(),
                style: const TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w800,
                    color: AppColors.muted)),
            const SizedBox(height: 6),
            Text(value,
                style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: AppColors.ink)),
          ],
        ),
      );
}
