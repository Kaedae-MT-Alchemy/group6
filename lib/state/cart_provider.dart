import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../core/result.dart';
import '../data/models.dart';
import 'providers.dart';

/// Cart with local durability. Financial totals are re-validated by the
/// server on checkout — this state is UX-only, not authoritative.
class CartState {
  final List<CartLine> lines;
  final bool loaded;

  const CartState({this.lines = const [], this.loaded = false});

  int get cartCount => lines.fold(0, (sum, l) => sum + l.qty);
  double get subtotal =>
      lines.fold(0, (sum, l) => sum + l.product.price * l.qty);
  double get shipping =>
      lines.any((l) => !l.product.isDigital) ? 15.0 : 0.0;
  double get total => subtotal + shipping;
  bool get isEmpty => lines.isEmpty;
  bool get hasPhysical => lines.any((l) => !l.product.isDigital);

  CartState copyWith({List<CartLine>? lines, bool? loaded}) => CartState(
        lines: lines ?? this.lines,
        loaded: loaded ?? this.loaded,
      );
}

class CartNotifier extends Notifier<CartState> {
  @override
  CartState build() {
    Future.microtask(_load);
    return const CartState();
  }

  Future<void> _load() async {
    final products = ref.read(productRepositoryProvider);
    final catalogue = (await products.listProducts()).dataOrNull ?? const <Product>[];
    final lines = await ref.read(cartRepositoryProvider).load(catalogue);
    state = CartState(lines: lines, loaded: true);
  }

  Future<void> _persist() async {
    await ref.read(cartRepositoryProvider).save(state.lines);
  }

  /// Adds to cart after checking live stock when backend is available.
  Future<Result<void>> add(Product product, {int qty = 1}) async {
    final stockRepo = ref.read(productRepositoryProvider);
    final stock =
        (await stockRepo.stockFor(product)).dataOrNull ?? product.stock;
    if (stock <= 0) {
      return const Failure(
          AppFailure('That item is out of stock.', code: 'validation'));
    }
    final lines = List<CartLine>.from(state.lines);
    final idx = lines.indexWhere((l) => l.product.id == product.id);
    if (idx >= 0) {
      lines[idx] = CartLine(product, (lines[idx].qty + qty).clamp(1, stock));
    } else {
      lines.add(CartLine(product, qty.clamp(1, stock)));
    }
    state = state.copyWith(lines: lines);
    await _persist();
    return const Success(null);
  }

  Future<void> setQty(Product product, int qty) async {
    final lines = List<CartLine>.from(state.lines);
    final idx = lines.indexWhere((l) => l.product.id == product.id);
    if (idx < 0) return;
    if (qty <= 0) {
      lines.removeAt(idx);
    } else {
      final stock =
          (await ref.read(productRepositoryProvider).stockFor(product))
                  .dataOrNull ??
              product.stock;
      lines[idx] = CartLine(product, qty.clamp(1, stock));
    }
    state = state.copyWith(lines: lines);
    await _persist();
  }

  Future<void> clear() async {
    state = state.copyWith(lines: const []);
    await ref.read(cartRepositoryProvider).clear();
  }

  /// Optimistic stock rejection then server-side create at checkout time.
  Future<Result<Order>> checkout({
    required String customerName,
    required String customerEmail,
    String? couponCode,
    double shippingOverride = 0,
  }) async {
    if (state.isEmpty) {
      return const Failure(AppFailure('Your cart is empty.', code: 'validation'));
    }
    final subtotal = state.subtotal;
    var shipping = state.hasPhysical ? 15.0 : 0.0;
    if (state.hasPhysical) shipping = shippingOverride > 0 ? shippingOverride : shipping;
    var tax = 0.0; // SST only when confirmed business rules are configured
    var discount = 0.0;
    if (couponCode != null && couponCode.isNotEmpty) {
      final result = await ref
          .read(orderRepositoryProvider)
          .validateCoupon(couponCode, subtotal);
      if (result is Failure<double>) {
        return Failure(result.failureOrNull ?? const AppFailure('Coupon invalid.'));
      }
      discount = result.dataOrNull ?? 0;
    }
    final total = (subtotal + shipping + tax - discount)
        .clamp(0, double.infinity)
        .toDouble();

    // Inventory check before creating the order.
    for (final line in state.lines) {
      final live =
          (await ref.read(productRepositoryProvider).stockFor(line.product))
                  .dataOrNull ??
              line.product.stock;
      if (live < line.qty) {
        return Failure(AppFailure(
            'Only ${line.product.name} ×$live left in stock. Adjust your cart.',
            code: 'validation'));
      }
    }

    final idempotencyKey =
        'chk-${DateTime.now().microsecondsSinceEpoch}-${state.cartCount}';
    final result = await ref.read(orderRepositoryProvider).createOrder(
          lines: state.lines,
          customerName: customerName,
          customerEmail: customerEmail,
          couponCode: couponCode,
          subtotal: subtotal,
          shipping: shipping,
          tax: tax,
          discount: discount,
          total: total,
          idempotencyKey: idempotencyKey,
        );
    if (result is Success<Order>) {
      await clear();
    }
    return result;
  }
}

final cartProvider = NotifierProvider<CartNotifier, CartState>(CartNotifier.new);

/// Shipping rate label — configurable when backend provides rates.
/// Never presented as a live carrier quote.
final shippingNoticeProvider = Provider<String>((ref) {
  if (AppConfig.isProduction) {
    return 'Standard flat-rate shipping: RM15.00.';
  }
  return 'Standard shipping RM15.00 (sample rate — configure live rates before production).';
});

/// Course catalogue list.
final coursesProvider = FutureProvider((ref) async {
  final result = await ref.watch(courseRepositoryProvider).listCourses();
  return result;
});

final productsProvider = FutureProvider((ref) async {
  final result = await ref.watch(productRepositoryProvider).listProducts();
  return result;
});

/// Demo-mode flag: true when backend is not configured (UI must label).
final demoModeProvider = Provider<bool>((ref) => !ref.watch(backendConfiguredProvider));

// Keep json import used if we add line serialization helpers later.
// ignore: unused_element
String _encode(List<CartLine> lines) =>
    jsonEncode([for (final l in lines) l.toJson()]);
