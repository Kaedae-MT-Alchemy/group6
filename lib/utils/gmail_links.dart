import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

/// Gmail-first contact actions.
///
/// Requirements:
/// - A control labelled **Gmail** opens Gmail in the browser.
/// - Contact compose uses [AppConfig.contactEmail] only when configured;
///   otherwise open Gmail's inbox or show a configuration message.
/// - Never route a Gmail control to another mail client.
/// - Never invent or hard-code a contact address.
class GmailLinks {
  GmailLinks._();

  static const gmailWebBase = 'https://mail.google.com/mail/u/0/';

  /// Inbox URL for Gmail-labelled controls when no contact email is set.
  static final Uri inboxUri = Uri.parse('$gmailWebBase#inbox');

  /// Gmail compose with [to] prefilled. [to] must be a valid email.
  static Uri composeUri({
    String? to,
    String subject = '',
    String body = '',
  }) {
    final params = <String, String>{
      if (to != null && to.isNotEmpty && _isEmail(to)) 'to': to,
      if (subject.isNotEmpty) 'subject': subject,
      if (body.isNotEmpty) 'body': body,
    };
    return Uri.parse('$gmailWebBase#compose').replace(queryParameters: params);
  }

  /// Contact compose when a contact email is configured; otherwise null
  /// so the caller can fall back to the inbox or a configuration message.
  static Uri? contactComposeUri({String subject = '', String body = ''}) {
    if (!AppConfig.hasContactEmail) return null;
    return composeUri(
      to: AppConfig.contactEmail.trim(),
      subject: subject,
      body: body,
    );
  }

  static bool _isEmail(String value) {
    final v = value.trim();
    if (v.isEmpty || v.contains(' ')) return false;
    return RegExp(r'^[\w.+-]+@[\w-]+\.[\w.-]{2,}$').hasMatch(v);
  }

  /// Opens [uri] in the browser (Gmail). Falls back to clipboard copy
  /// of [fallbackValue] and shows [context] feedback on failure.
  static Future<bool> open(
    BuildContext context,
    Uri uri, {
    String fallbackValue = '',
    String label = 'Gmail',
  }) async {
    try {
      final ok = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (ok) return true;
      throw Exception('launch returned false');
    } on Exception {
      if (fallbackValue.isNotEmpty) {
        await Clipboard.setData(ClipboardData(text: fallbackValue));
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              fallbackValue.isNotEmpty
                  ? 'Could not open $label â€” link copied to clipboard: $fallbackValue'
                  : 'Could not open $label in your browser.',
            ),
          ),
        );
      }
      return false;
    }
  }

  /// Gmail control entry point used by UI buttons labelled "Gmail".
  static Future<bool> openGmail(
    BuildContext context, {
    String? to,
    String subject = '',
    String body = '',
  }) {
    final uri = to == null || to.isEmpty
        ? inboxUri
        : composeUri(to: to, subject: subject, body: body);
    return open(
      context,
      uri,
      fallbackValue: to ?? gmailWebBase,
      label: 'Gmail',
    );
  }

  /// Contact action: prefilled compose when configured, else inbox +
  /// clear configuration message.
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
        fallbackValue: AppConfig.contactEmail,
        label: 'Gmail',
      );
    }
    final opened = await open(
      context,
      inboxUri,
      fallbackValue: gmailWebBase,
      label: 'Gmail',
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No contact email is configured. Opening Gmail â€” set CONTACT_EMAIL at build time to prefill the recipient.',
          ),
        ),
      );
    }
    return opened;
  }

  /// Phone / other deep links still use the platform handler.
  static Future<void> phone(BuildContext context, String number) async {
    final dialable = number.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: dialable);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } on Exception {
      // fall through to clipboard
    }
    await Clipboard.setData(ClipboardData(text: number));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No dialer found â€” number copied: $number')),
      );
    }
  }
}
