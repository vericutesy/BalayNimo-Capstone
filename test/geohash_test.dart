import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/core/utils/geohash.dart';

void main() {
  test('encodes known coordinates', () {
    expect(Geohash.encode(57.64911, 10.40744, precision: 11), 'u4pruydqqvj');
    expect(Geohash.encode(42.6, -5.6, precision: 5), 'ezs42');
  });

  test('is deterministic and distinguishes distant places', () {
    expect(Geohash.encode(14.4081, 121.0415), Geohash.encode(14.4081, 121.0415));
    final manila = Geohash.encode(14.5995, 120.9842, precision: 5);
    final london = Geohash.encode(51.5074, -0.1278, precision: 5);
    expect(manila.substring(0, 1), isNot(london.substring(0, 1)));
  });

  test('default precision is 9', () {
    expect(Geohash.encode(14.4, 121.0).length, 9);
  });
}

