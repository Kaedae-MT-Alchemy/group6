import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend.dart';
import '../../data/models.dart';
import '../../state/learning_providers.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

class MyOrdersScreen extends ConsumerWidget {
  const MyOrdersScreen({super.key});

  static bool _hasDigital(Order order) =>
      order.lines.any((l) => l.digital) ||
      order.type == 'digital' ||
      order.type == 'mixed';

  void _showDetail(BuildContext context, Order order) {
    final digital = _hasDigital(order);
    final isPaid = order.status == OrderStatus.paid ||
        order.status == OrderStatus.fulfilled;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Order ${order.displayId}'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusChip(status: OrderStatus.label(order.status)),
                  Tag(label: order.type, color: AppColors.indigo),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                  '${order.date.isEmpty ? 'Recent' : order.date} · ${order.customer.isEmpty ? 'Customer' : order.customer}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              const Divider(height: 28),
              if (order.lines.isEmpty)
                Text(order.items, style: const TextStyle(fontSize: 14))
              else
                for (final l in order.lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Icon(
                            l.digital
                                ? Icons.download_rounded
                                : Icons.inventory_2_outlined,
                            size: 18,
                            color: AppColors.indigo),
                        const SizedBox(width: 10),
                        Expanded(
                            child: Text('${l.name} ×${l.qty}',
                                style: const TextStyle(fontSize: 14))),
                        Text('RM${(l.price * l.qty).toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13)),
                      ],
                    ),
                  ),
              const Divider(height: 28),
              Row(
                children: [
                  const Expanded(
                      child: Text('Total',
                          style: TextStyle(fontWeight: FontWeight.w700))),
                  Text(order.amountLabel,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 18,
                          color: AppColors.deepBlue)),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (order.status == OrderStatus.pending)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, '/confirmation', arguments: order);
              },
              child: const Text('Complete order'),
            )
          else if (digital && isPaid)
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, '/digital-library');
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Open library'),
            ),
        ],
      ),
    );
  }

  void _showTracking(BuildContext context, Order order) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.local_shipping_rounded, color: AppColors.indigo),
            SizedBox(width: 10),
            Text('Order fulfilment'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Order ${order.displayId} · status: ${OrderStatus.label(order.status)}.',
                style: const TextStyle(height: 1.6)),
            const SizedBox(height: 10),
            const Text(
              'Physical orders progress Pending → Paid → Fulfilled. Digital items unlock in your Digital Library immediately after payment confirmation.',
              style: TextStyle(
                  fontSize: 13.5, height: 1.6, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersState = ref.watch(ordersProvider);
    final orders = ordersState.orders;

    if (!ordersState.loaded) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 80),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (orders.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 70, horizontal: 20),
        child: EmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'No orders yet',
          message: Backend.isConfigured
              ? 'When you purchase courses or products they will appear here.'
              : 'Sign in with a configured Supabase backend to view persisted orders.',
          action: PrimaryButton(
              label: 'Browse the store',
              onPressed: () => Navigator.pushNamed(context, '/store')),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('My orders',
                            style: TextStyle(
                                fontSize: 26, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(
                            '${orders.length} order(s) · tap a row for details',
                            style: const TextStyle(color: AppColors.muted)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh orders',
                    onPressed: () => ref.read(ordersProvider.notifier).refresh(),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                  const SizedBox(width: 8),
                  GhostButton(
                    label: 'Digital library',
                    compact: true,
                    onPressed: () =>
                        Navigator.pushNamed(context, '/digital-library'),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Panel(
                child: ResponsiveBuilder(
                  builder: (context, type) {
                    if (type == ScreenType.mobile) {
                      return Column(
                        children: [
                          for (final o in orders)
                            InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _showDetail(context, o),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 14),
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: AppColors.bg,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(o.displayId,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800)),
                                        const Spacer(),
                                        StatusChip(
                                            status: OrderStatus.label(o.status)),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(o.items,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13.5)),
                                    const SizedBox(height: 10),
                                    Row(
                                      children: [
                                        Text(o.date,
                                            style: const TextStyle(
                                                fontSize: 13,
                                                color: AppColors.muted)),
                                        const Spacer(),
                                        Text(o.amountLabel,
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      );
                    }
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowColor: WidgetStateProperty.all(AppColors.bg),
                        columns: const [
                          DataColumn(label: Text('Order')),
                          DataColumn(label: Text('Date')),
                          DataColumn(label: Text('Items')),
                          DataColumn(label: Text('Amount')),
                          DataColumn(label: Text('Status')),
                          DataColumn(label: Text('Action')),
                        ],
                        rows: [
                          for (final o in orders)
                            DataRow(
                                onSelectChanged: (_) => _showDetail(context, o),
                                cells: [
                                  DataCell(Text(o.displayId,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700))),
                                  DataCell(Text(o.date)),
                                  DataCell(SizedBox(
                                      width: 340,
                                      child: Text(o.items,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis))),
                                  DataCell(Text(o.amountLabel)),
                                  DataCell(StatusChip(
                                      status: OrderStatus.label(o.status))),
                                  DataCell(
                                    o.status == OrderStatus.pending
                                        ? TextButton(
                                            onPressed: () =>
                                                Navigator.pushNamed(
                                                    context, '/confirmation',
                                                    arguments: o),
                                            child: const Text('Pay / Status'),
                                          )
                                        : _hasDigital(o)
                                            ? TextButton(
                                                onPressed: () =>
                                                    Navigator.pushNamed(context,
                                                        '/digital-library'),
                                                child: const Text('Library'),
                                              )
                                            : TextButton(
                                                onPressed: () =>
                                                    _showTracking(context, o),
                                                child: const Text('Track'),
                                              ),
                                  ),
                                ]),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.purpleSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_rounded, color: AppColors.purple),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Physical orders move Pending → Paid → Fulfilled. Digital orders unlock in your library as soon as payment succeeds.',
                        style: TextStyle(fontSize: 13.5, height: 1.55),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String status;
  const StatusChip({super.key, required this.status});

  Color get _color => switch (status) {
        'Paid' || 'Fulfilled' => AppColors.success,
        'Shipped' => AppColors.indigo,
        'Available' => AppColors.teal,
        'Pending' => AppColors.warning,
        'Failed' || 'Cancelled' || 'Refunded' => AppColors.danger,
        _ => AppColors.muted,
      };

  @override
  Widget build(BuildContext context) => Tag(label: status, color: _color);
}
