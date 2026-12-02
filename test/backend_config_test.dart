import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mt_alchemy/config/app_config.dart';
import 'package:mt_alchemy/core/backend.dart';
import 'package:mt_alchemy/core/error_codes.dart';
import 'package:mt_alchemy/core/result.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('AppConfig.validateValues', () {
    test('reports missing SUPABASE_URL and SUPABASE_ANON_KEY when empty', () {
      final res = AppConfig.validateValues(url: '', anonKey: '');
      expect(res.isValid, isFalse);
      expect(res.missingKeys, containsAll(['SUPABASE_URL', 'SUPABASE_ANON_KEY']));
      expect(res.invalidKeys, isEmpty);
    });

    test('rejects placeholder values and non-HTTPS URLs in production', () {
      final placeholder = AppConfig.validateValues(
        url: 'https://YOUR_PROJECT.supabase.co',
        anonKey: 'YOUR_ANON_KEY',
        env: AppEnvironment.production,
      );
      expect(placeholder.isValid, isFalse);
      expect(placeholder.invalidKeys,
          containsAll(['SUPABASE_URL', 'SUPABASE_ANON_KEY']));

      final httpProd = AppConfig.validateValues(
        url: 'http://localhost:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.valid_sample_key_12345',
        env: AppEnvironment.production,
      );
      expect(httpProd.isValid, isFalse);
      expect(httpProd.invalidKeys, contains('SUPABASE_URL'));
    });

    test('allows localhost http in development and valid https in production', () {
      final localDev = AppConfig.validateValues(
        url: 'http://127.0.0.1:54321',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.valid_sample_key_12345',
        env: AppEnvironment.development,
      );
      expect(localDev.isValid, isTrue);

      final prod = AppConfig.validateValues(
        url: 'https://abcdefghijklmno.supabase.co',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.valid_sample_key_12345',
        env: AppEnvironment.production,
        sandboxEnabled: false,
      );
      expect(prod.isValid, isTrue);
    });

    test('prevents staging placeholders and sandbox flags from mixing into production',
        () {
      final stagingPlaceholder = AppConfig.validateValues(
        url: 'https://YOUR_STAGING_PROJECT.supabase.co',
        anonKey: 'YOUR_STAGING_SUPABASE_PUBLISHABLE_ANON_KEY',
        env: AppEnvironment.staging,
        sandboxEnabled: true,
      );
      expect(stagingPlaceholder.isValid, isFalse);
      expect(stagingPlaceholder.invalidKeys,
          containsAll(['SUPABASE_URL', 'SUPABASE_ANON_KEY']));

      final prodWithSandbox = AppConfig.validateValues(
        url: 'https://abcdefghijklmno.supabase.co',
        anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.valid_sample_key_12345',
        env: AppEnvironment.production,
        sandboxEnabled: true,
      );
      expect(prodWithSandbox.isValid, isFalse);
      expect(prodWithSandbox.invalidKeys, contains('PAYMENT_SANDBOX'));
    });
  });

  group('Backend status distinction', () {
    test('distinguishes missing configuration from temporary network unavailability',
        () {
      Backend.debugReset(status: BackendStatus.configurationMissing);
      expect(Backend.isConfigured, isFalse);
      expect(Backend.hasConfigProblem, isTrue);
      expect(Backend.statusLabel, 'Configuration missing');
      expect(Backend.diagnosticMessage.contains('--dart-define'), isFalse);
      expect(Backend.diagnosticMessage.contains('SUPABASE_ANON_KEY'), isFalse);

      Backend.debugReset(status: BackendStatus.unavailable);
      expect(Backend.isConfigured, isTrue);
      expect(Backend.isUnavailable, isTrue);
      expect(Backend.hasConfigProblem, isFalse);
      expect(Backend.statusLabel, 'Temporarily unavailable');

      Backend.debugReset(status: BackendStatus.connected, configured: true);
      expect(Backend.isConfigured, isTrue);
      expect(Backend.isConnected, isTrue);
      expect(Backend.statusLabel, 'Connected');

      Backend.debugReset();
    });
  });

  group('AppFailure classification', () {
    test('maps PostgrestException, TimeoutException, and socket failures accurately',
        () {
      final rls = AppFailure.fromObject(
        const PostgrestException(message: 'denied', code: '42501'),
      );
      expect(rls.code, ErrorCodes.unauthorized);

      final dup = AppFailure.fromObject(
        const PostgrestException(message: 'duplicate', code: '23505'),
      );
      expect(dup.code, ErrorCodes.conflict);

      final timeout = AppFailure.fromObject(TimeoutException('timed out'));
      expect(timeout.code, ErrorCodes.network);

      final sock = AppFailure.fromObject(
          Exception('SocketException: Failed host lookup'));
      expect(sock.code, ErrorCodes.network);
    });
  });
}
