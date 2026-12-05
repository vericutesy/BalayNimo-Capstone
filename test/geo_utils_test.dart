import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/core/utils/geo_utils.dart';

void main() {
  group('GeoMath.distanceKm', () {
    test('same point is zero', () {
      expect(GeoMath.distanceKm(14.4, 121.0, 14.4, 121.0), closeTo(0, 1e-9));
    });

    test('Manila to Muntinlupa is roughly 22 km', () {
      final d = GeoMath.distanceKm(14.5995, 120.9842, 14.4081, 121.0415);
      expect(d, inInclusiveRange(21.0, 23.5));
    });

    test('one degree of latitude is about 111 km', () {
      expect(GeoMath.distanceKm(10, 120, 11, 120), closeTo(111.2, 0.5));
    });

    test('is symmetric', () {
      final a = GeoMath.distanceKm(14.6, 121.0, 10.3, 123.9);
      final b = GeoMath.distanceKm(10.3, 123.9, 14.6, 121.0);
      expect(a, closeTo(b, 1e-9));
    });

    test('Manila to Cebu is roughly 570 km', () {
      final d = GeoMath.distanceKm(14.5995, 120.9842, 10.3157, 123.8854);
      expect(d, inInclusiveRange(560, 590));
    });
  });

  group('GeoMath.formatDistance', () {
    test('uses meters, one decimal km, then whole km', () {
      expect(GeoMath.formatDistance(0.85), '850 m');
      expect(GeoMath.formatDistance(2.44), '2.4 km');
      expect(GeoMath.formatDistance(23.4), '23 km');
    });
  });
}
