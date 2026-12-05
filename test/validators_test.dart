import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/core/utils/validators.dart';

void main() {
  group('Validators.phPhone', () {
    test('accepts valid PH numbers', () {
      expect(Validators.phPhone('09171234567'), isNull);
      expect(Validators.phPhone('+639171234567'), isNull);
      expect(Validators.phPhone('0917 123 4567'), isNull);
    });
    test('rejects invalid numbers', () {
      expect(Validators.phPhone('12345'), isNotNull);
      expect(Validators.phPhone(''), isNotNull);
    });
    test('normalizes to +63', () {
      expect(Validators.normalizePhone('09171234567'), '+639171234567');
      expect(Validators.normalizePhone('639171234567'), '+639171234567');
    });
  });

  group('Validators.password', () {
    test('requires length, letter and digit', () {
      expect(Validators.password('abc12345'), isNull);
      expect(Validators.password('abcdefgh'), isNotNull);
      expect(Validators.password('12345678'), isNotNull);
      expect(Validators.password('a1'), isNotNull);
    });
  });

  group('Validators.email', () {
    test('basic checks', () {
      expect(Validators.email('a@b.com'), isNull);
      expect(Validators.email('nope'), isNotNull);
    });
  });
}
