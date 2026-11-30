import 'dart:convert';

import '../config/app_config.dart';
import '../core/backend.dart';
import '../core/local_cache.dart';
import '../core/result.dart';
import '../data/brand_data.dart';
import '../data/models.dart';

/// Catalogue reads with optional backend + local cache.
///
/// Public catalogue falls back to the bundled demo catalogue (labelled
/// as sample data in the UI) when the backend is not configured.
class CourseRepository {
  CourseRepository({this.cache});

  final LocalCache? cache;

  static const _cacheKey = 'courses';

  Future<Result<List<Course>>> listCourses({bool preferCache = true}) async {
    if (Backend.isConfigured) {
      try {
        final rows = await Backend.client
            .from('courses')
            .select()
            .eq('is_published', true)
            .order('created_at', ascending: false);
        final courses = [
          for (final r in rows) Course.fromJson(r),
        ];
        await cache?.writeJson(_cacheKey, jsonEncode([
          for (final c in courses)
            {
              'id': c.id,
              'title': c.title,
              'category': c.category,
              'instructor': c.instructor,
              'duration': c.duration,
              'level': c.level,
              'modules': c.modules,
              'rating': c.rating,
              'price': c.price,
              'image': c.image,
              'blurb': c.blurb,
              'objectives': c.objectives,
              'curriculum': c.curriculum,
            },
        ]));
        return Success(courses);
      } on Exception catch (e) {
        final fallback = _fromCache();
        if (fallback != null) {
          return Success(fallback); // stale-while-revalidate
        }
        return Failure(AppFailure.fromObject(e,
            fallback: 'Could not load courses. Pull to retry.'));
      }
    }
    if (AppConfig.isProduction) {
      return const Failure(AppFailure.unconfigured(
          'Catalogue unavailable — backend configuration is missing.'));
    }
    // Non-production unconfigured fallback: serve bundled demo catalogue.
    return Success(Content.courses);
  }

  List<Course>? _fromCache() {
    final raw = cache?.readJson(_cacheKey);
    if (raw == null) return null;
    try {
      final list = jsonDecode(raw.json) as List;
      return [
        for (final c in list) Course.fromJson(c as Map<String, dynamic>),
      ];
    } on Exception {
      return null;
    }
  }

  Future<Result<Course?>> byId(String id) async {
    final all = await listCourses();
    final courses = all.dataOrNull;
    if (courses == null) return Failure(all.failureOrNull ?? const AppFailure("Unavailable"));
    for (final c in courses) {
      if (c.id == id) return Success(c);
    }
    return const Success(null);
  }
}

class ProductRepository {
  ProductRepository({this.cache});

  final LocalCache? cache;

  Future<Result<List<Product>>> listProducts() async {
    if (Backend.isConfigured) {
      try {
        final rows = await Backend.client
            .from('products')
            .select()
            .eq('is_active', true)
            .order('name');
        final products = [
          for (final r in rows) Product.fromJson(r),
        ];
        return Success(products);
      } on Exception catch (e) {
        return Failure(AppFailure.fromObject(e,
            fallback: 'Could not load products.'));
      }
    }
    if (AppConfig.isProduction) {
      return const Failure(AppFailure.unconfigured(
          'Storefront unavailable — backend configuration is missing.'));
    }
    return Success(Content.products);
  }

  Future<Result<Product?>> byId(String id) async {
    final all = await listProducts();
    final products = all.dataOrNull;
    if (products == null) {
      return Failure(all.failureOrNull ?? const AppFailure("Unavailable"));
    }
    for (final p in products) {
      if (p.id == id) return Success(p);
    }
    return const Success(null);
  }

  /// Live stock from backend (never trusts local overrides for fulfilment).
  Future<Result<int>> stockFor(Product product) async {
    if (!Backend.isConfigured) return Success(product.stock);
    try {
      final row = await Backend.client
          .from('products')
          .select('stock')
          .eq('id', product.id)
          .maybeSingle();
      if (row == null) return Success(product.stock);
      return Success((row['stock'] as num?)?.toInt() ?? 0);
    } on Exception catch (e) {
      return Failure(AppFailure.fromObject(e, fallback: 'Could not check stock.'));
    }
  }

  Future<Result<void>> adjustStock(String productId, int delta) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    try {
      final row = await Backend.client
          .from('products')
          .select('stock')
          .eq('id', productId)
          .maybeSingle();
      if (row == null) return const Failure(AppFailure.notFound('Product not found.'));
      final current = (row['stock'] as num?)?.toInt() ?? 0;
      final next = (current + delta).clamp(0, 99999);
      await Backend.client
          .from('products')
          .update({'stock': next}).eq('id', productId);
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not update stock.'));
    }
  }
}

class EnquiryRepository {
  Future<Result<void>> submit({
    required String name,
    required String email,
    required String type,
    required String message,
    bool consent = false,
  }) async {
    if (!consent) {
      return const Failure(AppFailure(
          'Consent is required before we can store your enquiry.',
          code: 'validation'));
    }
    if (!Backend.isConfigured) {
      return const Failure(AppFailure.unconfigured());
    }
    try {
      await Backend.client.from('enquiries').insert({
        'name': name.trim(),
        'email': email.trim(),
        'type': type,
        'message': message.trim(),
        'consent': true,
        'consent_at': DateTime.now().toUtc().toIso8601String(),
      });
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not send your enquiry.'));
    }
  }

  Future<Result<void>> subscribe(String email, {bool consent = false}) async {
    if (!consent) {
      return const Failure(AppFailure(
          'Consent is required to join the newsletter.',
          code: 'validation'));
    }
    if (!Backend.isConfigured) {
      return const Failure(AppFailure.unconfigured());
    }
    try {
      await Backend.client.from('newsletter_subscribers').upsert(
        {
          'email': email.trim().toLowerCase(),
          'consent': true,
          'consent_at': DateTime.now().toUtc().toIso8601String(),
          'subscribed_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'email',
      );
      return const Success(null);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not subscribe that address.'));
    }
  }
}
