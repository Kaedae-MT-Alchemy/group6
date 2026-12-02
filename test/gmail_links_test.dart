import 'package:flutter_test/flutter_test.dart';
import 'package:mt_alchemy/config/app_config.dart';
import 'package:mt_alchemy/data/brand_data.dart';
import 'package:mt_alchemy/utils/contact_links.dart';
import 'package:mt_alchemy/utils/gmail_links.dart';

void main() {
  group('GmailLinks', () {
    test('inbox URI targets Gmail', () {
      expect(GmailLinks.inboxUri.host, 'mail.google.com');
      expect(GmailLinks.inboxUri.path, '/mail/u/0/');
      expect(GmailLinks.inboxUri.fragment, 'inbox');
    });

    test('compose URI uses Gmail view=cm and pre-fills recipient, subject and body', () {
      final uri = GmailLinks.composeUri(
        to: 'hello@example.com',
        subject: 'Hello World',
        body: 'Body text & details',
      );
      expect(uri.host, 'mail.google.com');
      expect(uri.path, '/mail/');
      expect(uri.queryParameters['view'], 'cm');
      expect(uri.queryParameters['to'], 'hello@example.com');
      expect(uri.queryParameters['su'], 'Hello World');
      expect(uri.queryParameters['body'], 'Body text & details');
    });

    test('compose omits the recipient when missing or invalid', () {
      final valid = GmailLinks.composeUri(
        to: 'mentor@mtalchemy.my',
        subject: 'Hi',
        body: 'Body',
      );
      expect(valid.queryParameters['to'], 'mentor@mtalchemy.my');
      final invalid = GmailLinks.composeUri(
        to: 'not-an-email',
        subject: 'Hi',
        body: 'Body',
      );
      expect(invalid.queryParameters.containsKey('to'), isFalse);
    });

    test('mailtoUri encodes recipient, subject and body and rejects invalid email', () {
      final mailto = GmailLinks.mailtoUri(
        to: 'support@mtalchemy.my',
        subject: 'Training Enquiry',
        body: 'Hello team',
      );
      expect(mailto, isNotNull);
      expect(mailto!.scheme, 'mailto');
      expect(mailto.path, 'support@mtalchemy.my');
      expect(mailto.toString(), contains('subject=Training%20Enquiry'));
      expect(mailto.toString(), contains('body=Hello%20team'));

      expect(
        GmailLinks.mailtoUri(to: 'invalid-email'),
        isNull,
      );
    });

    test('contact compose falls back cleanly when no contact email is set', () {
      expect(GmailLinks.contactComposeUri(subject: 'Hi', body: 'Body'), isNull);
    });
  });

  group('ContactLinks WhatsApp normalization', () {
    test('normalizes existing MT Alchemy phone number into wa.me digits', () {
      expect(ContactLinks.normalizeWhatsAppNumber(Brand.phone), '601172399249');
      expect(
        ContactLinks.normalizeWhatsAppNumber('+60 (11) 7239-9249'),
        '601172399249',
      );
      expect(
        ContactLinks.normalizeWhatsAppNumber('011-7239 9249'),
        '601172399249',
      );
      expect(ContactLinks.normalizeWhatsAppNumber('123'), isNull);
    });

    test('builds wa.me URI with optional prefilled text', () {
      final plain = ContactLinks.whatsappUri(Brand.phone);
      expect(plain.toString(), 'https://wa.me/601172399249');

      final withText = ContactLinks.whatsappUri(
        Brand.phone,
        message: 'Hi MT Alchemy team!',
      );
      expect(withText, isNotNull);
      expect(withText!.scheme, 'https');
      expect(withText.host, 'wa.me');
      expect(withText.path, '/601172399249');
      expect(withText.queryParameters['text'], 'Hi MT Alchemy team!');
    });
  });

  test('AppConfig reports no contact email unless configured', () {
    expect(AppConfig.hasContactEmail, isFalse);
  });
}
