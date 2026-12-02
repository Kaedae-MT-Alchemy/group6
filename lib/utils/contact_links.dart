import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'gmail_links.dart';

/// Reusable WhatsApp, Gmail, and telephone contact helpers.
class ContactLinks {
  ContactLinks._();

  /// Normalizes a phone string into international digits without `+`, spaces,
  /// hyphens, or brackets (as required by `https://wa.me/<digits>`).
  ///
  /// Local Malaysian mobile numbers beginning with `0` (e.g. `011-7239 9249`)
  /// are normalized to `60...`. Returns `null` if not enough digits remain.
  static String? normalizeWhatsAppNumber(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    var digits = trimmed.replaceAll(RegExp(r'[^\d]'), '');
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0') && digits.length >= 9 && digits.length <= 11) {
      digits = '60${digits.substring(1)}';
    }
    if (digits.length < 8 || digits.length > 15) return null;
    return digits;
  }

  /// Builds a `https://wa.me/<digits>` URI with an optional pre-filled message.
  static Uri? whatsappUri(String phone, {String? message}) {
    final digits = normalizeWhatsAppNumber(phone);
    if (digits == null) return null;
    final trimmedMsg = message?.trim() ?? '';
    return Uri.https(
      'wa.me',
      '/$digits',
      trimmedMsg.isEmpty ? null : {'text': trimmedMsg},
    );
  }

  /// Primary phone action: opens WhatsApp chat for [phone] on Android and Web.
  static Future<bool> openWhatsApp(
    BuildContext context,
    String phone, {
    String? message,
  }) async {
    final uri = whatsappUri(phone, message: message);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Invalid phone number for WhatsApp.')),
        );
      }
      return false;
    }

    try {
      final ok = await launchUrl(
        uri,
        mode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (ok) return true;
    } on Exception {
      // Fall through to clipboard fallback.
    }

    await Clipboard.setData(ClipboardData(text: phone));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Could not open WhatsApp — phone number copied: $phone'),
        ),
      );
    }
    return false;
  }

  /// Opens WhatsApp as the default phone-number click behavior.
  static Future<bool> phone(
    BuildContext context,
    String number, {
    String? message,
  }) =>
      openWhatsApp(context, number, message: message);

  /// Separate telephone dialer action when an explicit Call button is shown.
  static Future<bool> call(BuildContext context, String number) =>
      GmailLinks.dial(context, number);

  /// Opens Gmail compose with [address] prefilled (falls back to `mailto:`).
  static Future<bool> email(
    BuildContext context,
    String address, {
    String subject = '',
    String body = '',
  }) =>
      GmailLinks.openGmail(
        context,
        to: address,
        subject: subject,
        body: body,
      );

  /// Opens Gmail compose for configured `CONTACT_EMAIL` (or Gmail inbox).
  static Future<bool> contact(
    BuildContext context, {
    String subject = '',
    String body = '',
  }) =>
      GmailLinks.openContact(context, subject: subject, body: body);
}
