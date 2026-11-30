import 'package:flutter_test/flutter_test.dart';
import 'package:mt_alchemy/config/app_config.dart';
import 'package:mt_alchemy/utils/gmail_links.dart';

void main() {
  group('GmailLinks', () {
    test('inbox URI targets Gmail', () {
      expect(GmailLinks.inboxUri.host, 'mail.google.com');
      expect(GmailLinks.inboxUri.path, '/mail/u/0/');
      expect(GmailLinks.inboxUri.fragment, 'inbox');
    });

    test('compose URI pre-fills recipient, subject and body', () {
      final uri = GmailLinks.composeUri(
        to: 'hello@example.com',
        subject: 'Hello',
        body: 'Body text',
      );
      expect(uri.host, 'mail.google.com');
      expect(uri.queryParameters['to'], 'hello@example.com');
      expect(uri.queryParameters['subject'], 'Hello');
      expect(uri.queryParameters['body'], 'Body text');
    });

    test('compose omits the recipient when missing or invalid', () {
      final valid = GmailLinks.composeUri(
        to: 'mentor@mtalchemy.my',
        subject: 'Hi',
        body: 'Body',
      );
      expect(valid.queryParameters.containsKey('to'), isTrue);
      final invalid = GmailLinks.composeUri(
        to: 'not-an-email',
        subject: 'Hi',
        body: 'Body',
      );
      expect(invalid.queryParameters.containsKey('to'), isFalse);
    });

    test('contact compose falls back to inbox when no contact email is set',
        () {
      expect(GmailLinks.contactComposeUri(subject: 'Hi', body: 'Body'), isNull);
    });
  });

  test('AppConfig reports no contact email unless configured', () {
    expect(AppConfig.hasContactEmail, isFalse);
  });
}