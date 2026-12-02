import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/backend.dart';
import '../core/result.dart';

/// Validated Supabase Storage helper for avatars, course materials, and private assets.
class StorageRepository {
  static const int maxAvatarBytes = 2 * 1024 * 1024; // 2 MB
  static const int maxMaterialBytes = 25 * 1024 * 1024; // 25 MB

  static const Set<String> imageExtensions = {'png', 'jpg', 'jpeg', 'webp'};
  static const Set<String> materialExtensions = {'pdf', 'png', 'jpg', 'jpeg'};

  /// Validates extension and byte size before calling Storage APIs.
  static AppFailure? validateUpload({
    required String fileName,
    required int byteLength,
    required Set<String> allowedExtensions,
    required int maxBytes,
  }) {
    if (byteLength <= 0) {
      return const AppFailure.validation('File is empty.');
    }
    if (byteLength > maxBytes) {
      final mb = (maxBytes / (1024 * 1024)).toStringAsFixed(0);
      return AppFailure.validation('File exceeds the ${mb}MB size limit.');
    }
    final dot = fileName.lastIndexOf('.');
    final ext = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : '';
    if (!allowedExtensions.contains(ext)) {
      return AppFailure.validation(
          'Unsupported file type. Allowed: ${allowedExtensions.join(', ')}');
    }
    return null;
  }

  Future<Result<String>> uploadAvatar({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    final uid = Backend.client.auth.currentUser?.id;
    if (uid == null) return const Failure(AppFailure.unauthorized());

    final err = validateUpload(
      fileName: fileName,
      byteLength: bytes.length,
      allowedExtensions: imageExtensions,
      maxBytes: maxAvatarBytes,
    );
    if (err != null) return Failure(err);

    final ext = fileName.split('.').last.toLowerCase();
    final path = '$uid/avatar.$ext';
    try {
      await Backend.client.storage.from('avatars').uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );
      return Success(path);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not upload avatar.'));
    }
  }

  /// Validates storage object keys to prevent path traversal or empty paths.
  static AppFailure? validateObjectPath(String objectPath) {
    final trimmed = objectPath.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('/') ||
        trimmed.contains('..') ||
        trimmed.contains('\\')) {
      return const AppFailure.validation('Invalid storage object path.');
    }
    return null;
  }

  Future<Result<String>> signedUrl({
    required String bucket,
    required String objectPath,
    int expiresInSeconds = 120,
  }) async {
    if (!Backend.isConfigured) return const Failure(AppFailure.unconfigured());
    if (Backend.client.auth.currentUser == null) {
      return const Failure(AppFailure.unauthorized());
    }
    final pathErr = validateObjectPath(objectPath);
    if (pathErr != null) return Failure(pathErr);
    final ttl = expiresInSeconds.clamp(10, 3600);
    try {
      final url = await Backend.client.storage
          .from(bucket)
          .createSignedUrl(objectPath.trim(), ttl);
      return Success(url);
    } on Exception catch (e) {
      return Failure(
          AppFailure.fromObject(e, fallback: 'Could not generate signed URL.'));
    }
  }
}
