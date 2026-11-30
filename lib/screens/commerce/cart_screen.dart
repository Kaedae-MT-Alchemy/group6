import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../state/cart_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/common.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);

    if (cart.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 70),
        child: EmptyState(
          icon: Icons.shopping_cart_outlined,
          title: 'Your cart is empty',
          message: 'Browse the store to add digital or physical products.',
          action: PrimaryButton(
              label: 'Go to store',
              onPressed: () => Navigator.pushNamed(context, '/store')),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Cart (${cart.cartCount})',
                      style: Theme.of(context).textTheme.headlineSmall),
                  const Spacer(),
                  GhostButton(
                    label: 'Clear cart',
                    compact: true,
                    onPressed: () =>
                        ref.read(cartProvider.notifier).clear(),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Expanded(
                child: ListView.builder(
                  itemCount: cart.lines.length,
                  itemBuilder: (context, i) {
                    final line = cart.lines[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: NetworkImg(
                              url: line.product.image,
                              width: 64,
                              height: 64,
                              radius: BorderRadius.circular(10),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(line.product.name,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15)),
                                const SizedBox(height: 4),
                                Text(
                                  '${line.product.isDigital ? 'Digital' : 'Physical'} · RM${line.product.price.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                      fontSize: 13, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                onPressed: () => ref
                                    .read(cartProvider.notifier)
                                    .setQty(line.product, line.qty - 1),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              Text('${line.qty}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              IconButton(
                                onPressed: () => ref
                                    .read(cartProvider.notifier)
                                    .setQty(line.product, line.qty + 1),
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                            ],
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'RM${(line.product.price * line.qty).toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ],
                      ),
                    ).animate().fadeIn(duration: 300.ms);
                  },
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Subtotal: RM${cart.subtotal.toStringAsFixed(2)}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                          Text(
                            cart.hasPhysical
                                ? 'Shipping RM${cart.shipping.toStringAsFixed(2)} added at checkout (sample rate).'
                                : 'Digital items — no shipping.',
                            style: const TextStyle(
                                fontSize: 12.5, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    PrimaryButton(
                      label: 'Checkout · RM${cart.total.toStringAsFixed(2)}',
                      icon: Icons.lock_rounded,
                      onPressed: () =>
                          Navigator.pushNamed(context, '/checkout'),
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
