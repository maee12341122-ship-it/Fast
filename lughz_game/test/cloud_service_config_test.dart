import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/services/cloud_service.dart';

void main() {
  group('CloudService public Supabase key validation', () {
    test('accepts a publishable key', () {
      expect(
        CloudService.isSupportedPublicKey(
          'sb_publishable_abcdefghijklmnopqrstuvwxyz123456',
        ),
        isTrue,
      );
    });

    test('accepts a legacy anon JWT only when role is anon', () {
      final payload = base64Url.encode(utf8.encode(jsonEncode({
        'role': 'anon',
        'iss': 'supabase',
      }))).replaceAll('=', '');
      expect(
        CloudService.isSupportedPublicKey('header.$payload.signature'),
        isTrue,
      );
    });

    test('rejects secret, service role and malformed keys', () {
      expect(CloudService.isSupportedPublicKey('sb_secret_abcdef123456'), isFalse);
      expect(CloudService.isSupportedPublicKey('service_role_abcdef'), isFalse);
      expect(CloudService.isSupportedPublicKey('not-a-supabase-key'), isFalse);

      final payload = base64Url.encode(utf8.encode(jsonEncode({
        'role': 'service_role',
      }))).replaceAll('=', '');
      expect(
        CloudService.isSupportedPublicKey('header.$payload.signature'),
        isFalse,
      );
    });

    test('requires an HTTPS project URL', () {
      expect(
        CloudService.isValidProjectUrl('https://example.supabase.co'),
        isTrue,
      );
      expect(
        CloudService.isValidProjectUrl('http://example.supabase.co'),
        isFalse,
      );
      expect(CloudService.isValidProjectUrl('not-a-url'), isFalse);
    });

    test('explains an Invalid API key response as a project/key mismatch', () {
      final message = CloudService.authErrorForUi(
        Exception('Invalid API key'),
      );
      expect(message, contains('SUPABASE_URL'));
      expect(message, contains('SUPABASE_PUBLISHABLE_KEY'));
      expect(message, contains('LUGHZ'));
    });
  });
}
