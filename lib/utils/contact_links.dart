import 'package:flutter/material.dart';

import 'gmail_links.dart';

/// Compatibility helpers used by existing screens.
/// Delegates to [GmailLinks] so mail actions open Gmail in the browser.
class ContactLinks {
  ContactLinks._();

  static Future<void> email(BuildContext context, String address) =>
      GmailLinks.openGmail(context, to: address);

  /// Contact action honouring the configured CONTACT_EMAIL (or Gmail inbox).
  static Future<void> contact(BuildContext context,
          {String subject = '', String body = ''}) =>
      GmailLinks.openContact(context, subject: subject, body: body);

  static Future<void> phone(BuildContext context, String number) =>
      GmailLinks.phone(context, number);
}
