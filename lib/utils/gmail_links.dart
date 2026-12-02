import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

/// Gmail-first email contact helpers with `mailto:` and clipboard fallbacks.
class GmailLinks {
  GmailLinks._();

  static const gmailWebHost = 'mail.google.com';

  /// Inbox URL for Gmail-labelled controls when no contact email is configured.
  static final Uri inboxUri = Uri.parse('https://mail.google.com/mail/u/0/#inbox');

  /// Gmail compose URL (`https://mail.google.com/mail/?view=cm&to=EMAIL`).
  static Uri composeUri({
    String? to,
    String subject = '',
    String body = '',
  }) {
    final params = <String, String>{
      'view': 'cm',
      if (to != null && to.trim().isNotEmpty && isValidEmail(to))
        'to': to.trim(),
      if (subject.isNotEmpty) 'su': subject,
      if (body.isNotEmpty) 'body': body,
    };
    return Uri.https(gmailWebHost, '/mail/', params);
  }

  /// Standard `mailto:` fallback URI with encoded subject and body.
  static Uri? mailtoUri({
    required String to,
    String subject = '',
    String body = '',
  }) {
    final trimmed = to.trim();
    if (!isValidEmail(trimmed)) return null;
    final pairs = <String>[
      if (subject.isNotEmpty) 'subject=${Uri.encodeComponent(subject)}',
      if (body.isNotEmpty) 'body=${Uri.encodeComponent(body)}',
    ];
    return Uri(
      scheme: 'mailto',
      path: trimmed,
      query: pairs.isEmpty ? null : pairs.join('&'),
    );
  }

  /// Contact compose when a contact email is configured; otherwise null.
  static Uri? contactComposeUri({String subject = '', String body = ''}) {
    if (!AppConfig.hasContactEmail) return null;
    return composeUri(
      to: AppConfig.contactEmail.trim(),
      subject: subject,
      body: body,
    );
  }

  static bool isValidEmail(String value) {
    final v = value.trim();
    if (v.isEmpty || v.contains(' ')) return false;
    return RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]{2,}$').hasMatch(v);
  }

  /// Launches [uri]; on mobile, optionally falls back to [mailtoFallback].
  static Future<bool> open(
    BuildContext context,
    Uri uri, {
    Uri? mailtoFallback,
    String fallbackValue = '',
    String label = 'Gmail',
  }) async {
    try {
      final ok = await launchUrl(
        uri,
        mode: kIsWeb
            ? LaunchMode.platformDefault
            : LaunchMode.externalApplication,
      );
      if (ok) return true;
    } on Exception {
      // Fall through to mobile mailto or clipboard fallback.
    }

    if (!kIsWeb && mailtoFallback != null) {
      try {
        final okMail = await launchUrl(mailtoFallback);
        if (okMail) return true;
      } on Exception {
        // Fall through to clipboard.
      }
    }

    if (fallbackValue.isNotEmpty) {
      await Clipboard.setData(ClipboardData(text: fallbackValue));
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            fallbackValue.isNotEmpty
                ? 'Could not open $label — copied to clipboard: $fallbackValue'
                : 'Could not open $label.',
          ),
        ),
      );
    }
    return false;
  }

  /// Opens Gmail compose with [to] prefilled (or Gmail inbox if [to] is empty).
  static Future<bool> openGmail(
    BuildContext context, {
    String? to,
    String subject = '',
    String body = '',
  }) {
    final trimmed = to?.trim() ?? '';
    final uri = trimmed.isEmpty
        ? inboxUri
        : composeUri(to: trimmed, subject: subject, body: body);
    final mailto = trimmed.isEmpty
        ? null
        : mailtoUri(to: trimmed, subject: subject, body: body);
    return open(
      context,
      uri,
      mailtoFallback: mailto,
      fallbackValue: trimmed.isEmpty ? uri.toString() : trimmed,
      label: 'Gmail',
    );
  }

  /// Opens prefilled Gmail compose when `CONTACT_EMAIL` is set; otherwise inbox.
  static Future<bool> openContact(
    BuildContext context, {
    String subject = '',
    String body = '',
  }) async {
    final compose = contactComposeUri(subject: subject, body: body);
    if (compose != null) {
      return open(
        context,
        compose,
        mailtoFallback: mailtoUri(
          to: AppConfig.contactEmail.trim(),
          subject: subject,
          body: body,
        ),
        fallbackValue: AppConfig.contactEmail.trim(),
        label: 'Gmail',
      );
    }
    final opened = await open(
      context,
      inboxUri,
      fallbackValue: inboxUri.toString(),
      label: 'Gmail',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No contact email is configured. Opening Gmail — set CONTACT_EMAIL to prefill the recipient.',
          ),
        ),
      );
    }
    return opened;
  }

  /// Dialer helper (preserved alongside WhatsApp).
  static Future<bool> dial(BuildContext context, String number) async {
    final dialable = number.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: dialable);
    try {
      if (await launchUrl(uri)) return true;
    } on Exception {
      // fall through to clipboard
    }
    await Clipboard.setData(ClipboardData(text: number));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No dialer found — number copied: $number')),
      );
    }
    return false;
  }
}
