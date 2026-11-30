import 'dart:convert';

import '../core/backend.dart';
import '../core/result.dart';
import '../data/models.dart';

/// Cart persistence (local cache for UX; server re-validates on checkout).
class CartRepository {
  CartRepository({this.cache});

  final dynamic cache; // LocalCache — avoid circular import issues in tests

  static const _key = 'cart';

  Future<List<CartLine>> load(List<Product> catalogue) async {
    final store = cache;
    if (store == null) return const [];
    try {
      final raw = await store.readJson(_key) as CachedReadLike?;
      if (raw == null) return const [];
      final list = jsonDecode(raw.json) as List;
      final lines = <CartLine>[];
      for (final item in list) {
        final map = item as Map<String, dynamic>;
        for (final p in catalogue) {
          if (p.id == '${map['product_id']}') {
            final qty = (map['qty'] as num?)?.toInt() ?? 0;
            if (qty > 0) lines.add(CartLine(p, qty));
            break;
          }
        }
      }
      return lines;
    } on Exception {
      return const [];
    }
  }

  Future<void> save(List<CartLine> lines) async {
    final store = cache;
    if (store == null) return;
    await store.writeJson(_key, jsonEncode([
      for (final l in lines) l.toJson(),
    ]));
  }

  Future<void> clear() async {
    final store = cache;
    if (store == null) return;
    await store.remove(_key);
  }
}

/// Minimal shape so CartRepository does not import LocalCache in tests.
abstract class CachedReadLike {
  String get json;
}

/// Server-authoritative checkout.
///
/// Creates an order in `pending` state. Payment completion is only
/// recorded by a signed webhook — never by a client redirect.
class OrderRepository {
  Future<Result<Order>> createOrder({
    required List<CartLine> lines,
    required String customerName,
    required String customerEmail,
    String? couponCode,
    required double subtotal,
    required double shipping,
    required double tax,
    required double discount,
    required double total,
  }) async {
    if (!Backend.isConfigured) {
      return const Failure(AppFailure.unconfigured());
    }
    if (lines.isEmpty) {
      return const Failure(AppFailure('Your cart is empty.', code: 'validation'));
    }
    try {
      // Server re-validates stock and pricing before insert.
      final payload = {
        'customer_name': customerName.trim(),
        'customer_email': customerEmail.trim(),
        'coupon_code': couponCode,
        'subtotal': subtotal,
        'shipping': shipping,
        'tax': tax,
        'discount': discount,
        'amount': total,
        'currency': 'MYR',
        'status': OrderStatus.pending,
        'lines': [
          for (final l in lines)
            {
              'product_id': l.product.id,
              'name': l.product.name,
              'qty': l.qty,
              'digital': l.product.isDigital,
              'price': l.product.price,
            },
        ],
      };
      final row = await Backend.client.rpc('create_order', params: payload);
      if (row is Map<String, dynamic>) {
        return Success(Order.fromJson(row));
      }
      return const Failure(
          AppFailure('Order could not be created. Try again.'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not create your order.'));
    }
  }

  Future<Result<List<Order>>> myOrders() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    try {
      final rows = await Backend.client
          .from('orders')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);
      return Success([
        for (final r in rows) Order.fromJson(r),
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load your orders.'));
    }
  }

  Future<Result<List<Order>>> organizationOrders(String organizationId) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final rows = await Backend.client
          .from('orders')
          .select()
          .eq('organization_id', organizationId)
          .order('created_at', ascending: false);
      return Success([
        for (final r in rows) Order.fromJson(r),
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load organisation orders.'));
    }
  }

  /// Coupon validation is server-side; returns discount amount or error.
  Future<Result<double>> validateCoupon(String code, double subtotal) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final row = await Backend.client
          .from('coupons')
          .select()
          .eq('code', code.trim().toUpperCase())
          .eq('is_active', true)
          .maybeSingle();
      if (row == null) {
        return const Failure(AppFailure('That coupon code is not valid.', code: 'not_found'));
      }
      final expires = row['expires_at']?.toString();
      if (expires != null) {
        final exp = DateTime.tryParse(expires);
        if (exp != null && exp.isBefore(DateTime.now().toUtc())) {
          return const Failure(AppFailure('That coupon has expired.', code: 'validation'));
        }
      }
      final min = (row['min_subtotal'] as num?)?.toDouble() ?? 0;
      if (subtotal < min) {
        return Failure(AppFailure(
            'This coupon requires a subtotal of RM${min.toStringAsFixed(2)} or more.',
            code: 'validation'));
      }
      final pct = (row['percent_off'] as num?)?.toDouble();
      final fixed = (row['fixed_off'] as num?)?.toDouble() ?? 0;
      final discount = pct != null ? subtotal * (pct / 100) : fixed;
      return Success(discount.clamp(0, subtotal));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not validate the coupon.'));
    }
  }
}

/// Digital library entitlements (ownership checked server-side).
class DigitalLibraryRepository {
  Future<Result<List<Map<String, dynamic>>>> myEntitlements() async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    try {
      final rows = await Backend.client
          .from('entitlements')
          .select('id, product_id, name, file_meta, granted_at, products(name, file_path)')
          .eq('user_id', user.id)
          .order('granted_at', ascending: false);
      return Success([
        for (final r in rows) r,
      ]);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not load your library.'));
    }
  }

  /// Short-lived signed download URL after ownership verification.
  Future<Result<String>> signedDownloadUrl(String entitlementId) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    try {
      final owned = await Backend.client
          .from('entitlements')
          .select('id')
          .eq('id', entitlementId)
          .eq('user_id', user.id)
          .maybeSingle();
      if (owned == null) {
        return const Failure(AppFailure.unauthorized(
            'You do not own this download.'));
      }
      final row = await Backend.client.rpc(
        'signed_download_url',
        params: {'p_entitlement_id': entitlementId},
      );
      final url = row is Map ? row['url']?.toString() : row?.toString();
      if (url == null || url.isEmpty) {
        return const Failure(AppFailure(
            'Download links are not configured on the server.',
            code: 'unconfigured'));
      }
      return Success(url);
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not create a download link.'));
    }
  }
}
