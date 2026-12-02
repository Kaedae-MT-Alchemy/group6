import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../core/backend.dart';
import '../core/result.dart';
import '../data/models.dart';

/// Hosted gateway session returned by `create-payment-checkout`.
class PaymentCheckoutSession {
  final String url;
  final String billId;
  final String provider;
  final bool sandbox;

  const PaymentCheckoutSession({
    required this.url,
    required this.billId,
    required this.provider,
    required this.sandbox,
  });
}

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
    String? idempotencyKey,
  }) async {
    if (!Backend.isConfigured) {
      return const Failure(AppFailure.unconfigured());
    }
    if (lines.isEmpty) {
      return const Failure(AppFailure('Your cart is empty.', code: 'validation'));
    }
    try {
      // Server re-validates stock, coupons, and pricing before insert.
      final payload = {
        'p_customer_name': customerName.trim(),
        'p_customer_email': customerEmail.trim(),
        'p_coupon_code': couponCode,
        'p_subtotal': subtotal,
        'p_shipping': shipping,
        'p_tax': tax,
        'p_discount': discount,
        'p_amount': total,
        'p_currency': 'MYR',
        'p_status': OrderStatus.pending,
        'p_lines': [
          for (final l in lines)
            {
              'product_id': l.product.id,
              'name': l.product.name,
              'qty': l.qty,
              'digital': l.product.isDigital,
              'price': l.product.price,
            },
        ],
        if (idempotencyKey != null && idempotencyKey.isNotEmpty)
          'p_idempotency_key': idempotencyKey,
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

  /// Creates a hosted Malaysia Billplz payment bill for a pending order.
  Future<Result<PaymentCheckoutSession>> createPaymentCheckout(
      String orderId) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final user = Backend.client.auth.currentUser;
    if (user == null) return const Failure(AppFailure.unauthorized());
    final trimmed = orderId.trim();
    if (trimmed.isEmpty) {
      return const Failure(AppFailure('Order ID is missing.', code: 'validation'));
    }
    try {
      final res = await Backend.client.functions
          .invoke('create-payment-checkout', body: {'orderId': trimmed})
          .timeout(const Duration(seconds: 20));
      final data = res.data;
      if (data is Map && data['paymentUrl'] is String) {
        return Success(PaymentCheckoutSession(
          url: '${data['paymentUrl']}'.trim(),
          billId: '${data['billId'] ?? ''}'.trim(),
          provider: '${data['provider'] ?? 'billplz'}'.trim(),
          sandbox: data['sandbox'] == true,
        ));
      }
      final msg = data is Map ? data['message']?.toString() : null;
      return Failure(AppFailure(
          msg ?? 'Could not open online payment gateway right now.'));
    } on TimeoutException {
      return const Failure(AppFailure(
          'Payment gateway timed out. Try again shortly.',
          code: 'timeout'));
    } on FunctionException catch (e) {
      final details = e.details;
      final serverMessage =
          details is Map ? details['message']?.toString().trim() : null;
      return Failure(AppFailure(
          serverMessage ?? 'Online payment gateway is unavailable yet.',
          code: e.status == 503 ? 'unconfigured' : 'gateway_error'));
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not initialize payment session.'));
    }
  }

  /// Sandbox-only payment completion (blocked when PAYMENT_SANDBOX=false or
  /// disabled on the server). Live payments must complete via webhook only.
  Future<Result<Order>> recordSandboxPayment(
    String orderId, {
    String outcome = OrderStatus.paid,
  }) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    if (!AppConfig.paymentSandbox || AppConfig.isProduction) {
      return const Failure(AppFailure(
          'Sandbox payment is disabled in this environment.',
          code: 'forbidden'));
    }
    try {
      final row = await Backend.client.rpc('record_sandbox_payment', params: {
        'p_order_id': orderId,
        'p_outcome': outcome,
      });
      if (row is Map<String, dynamic>) {
        return Success(Order.fromJson(row));
      }
      return const Failure(
          AppFailure('Could not record sandbox payment result.'));
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Sandbox payment failed.'));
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
      try {
        final fnRes = await Backend.client.functions.invoke(
          'signed-download',
          body: {'entitlementId': entitlementId},
        );
        final data = fnRes.data;
        if (data is Map && data['url'] != null && '${data['url']}'.isNotEmpty) {
          return Success('${data['url']}');
        }
      } on Exception {
        // Fall through to SQL RPC check if Edge Function is not deployed yet.
      }
      final row = await Backend.client.rpc(
        'signed_download_url',
        params: {'p_entitlement_id': entitlementId},
      );
      final url = row is Map ? row['url']?.toString() : row?.toString();
      if (url == null || url.isEmpty) {
        return const Failure(AppFailure(
            'Download links require the signed-download Edge Function and storage bucket.',
            code: 'unconfigured'));
      }
      return Success(url);
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e,
          fallback: 'Could not create a download link.'));
    }
  }
}
