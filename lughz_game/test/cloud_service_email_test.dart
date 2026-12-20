import 'package:flutter_test/flutter_test.dart';
import 'package:lughz/src/services/cloud_service.dart';

void main() {
  group('CloudService email helpers', () {
    test('normalizes surrounding spaces and email case', () {
      expect(
        CloudService.normalizeEmail('  PLAYER@Example.COM  '),
        'player@example.com',
      );
    });

    test('accepts a normal email address', () {
      expect(CloudService.isValidEmail('player@example.com'), isTrue);
    });

    test('rejects incomplete email addresses', () {
      expect(CloudService.isValidEmail('player@'), isFalse);
      expect(CloudService.isValidEmail('player.example.com'), isFalse);
      expect(CloudService.isValidEmail(''), isFalse);
    });
  });
}
