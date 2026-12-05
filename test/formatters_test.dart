import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/core/utils/formatters.dart';

void main() {
  group('Money.parsePesos', () {
    test('parses plain, comma and decimal input', () {
      expect(Money.parsePesos('12500'), 1250000);
      expect(Money.parsePesos('12,500'), 1250000);
      expect(Money.parsePesos('₱ 8,999.50'), 899950);
    });
    test('rejects invalid input', () {
      expect(Money.parsePesos(''), isNull);
      expect(Money.parsePesos('abc'), isNull);
      expect(Money.parsePesos('-5'), isNull);
      expect(Money.parsePesos(null), isNull);
    });
  });

  group('Money.compactPeso', () {
    test('shortens for map pins', () {
      expect(Money.compactPeso(65000), '₱650');
      expect(Money.compactPeso(850000), '₱8.5k');
      expect(Money.compactPeso(1200000), '₱12k');
      expect(Money.compactPeso(1250000), '₱12.5k');
    });
  });

  group('Money.peso', () {
    test('formats whole and fractional amounts', () {
      expect(Money.peso(1250000), '₱12,500');
      expect(Money.peso(899950), '₱8,999.50');
    });
  });
}
