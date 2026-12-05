import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/map/data/geocoding_service.dart';
import 'package:balaynimo/features/map/domain/place.dart';

const _sample = {
  'lat': '14.4081',
  'lon': '121.0415',
  'display_name': 'Pamantasan ng Lungsod ng Muntinlupa, Poblacion, Muntinlupa, Metro Manila, 1776, Philippines',
  'address': {
    'house_number': '12',
    'road': 'University Road',
    'suburb': 'Poblacion',
    'city': 'Muntinlupa',
    'state': 'Metro Manila',
    'postcode': '1776',
  },
};

void main() {
  group('Place.fromNominatim', () {
    test('maps address fields', () {
      final p = Place.fromNominatim(_sample)!;
      expect(p.lat, 14.4081);
      expect(p.lng, 121.0415);
      expect(p.street, '12 University Road');
      expect(p.barangay, 'Poblacion');
      expect(p.city, 'Muntinlupa');
      expect(p.province, 'Metro Manila');
      expect(p.zip, '1776');
      expect(p.shortLabel, 'Pamantasan ng Lungsod ng Muntinlupa');
    });

    test('falls back across alternative keys', () {
      final p = Place.fromNominatim({
        'lat': '10.3',
        'lon': '123.9',
        'display_name': 'Somewhere',
        'address': {'quarter': 'Lahug', 'town': 'Cebu', 'state_district': 'Cebu Province'},
      })!;
      expect(p.barangay, 'Lahug');
      expect(p.city, 'Cebu');
      expect(p.province, 'Cebu Province');
    });

    test('returns null for bad coordinates and tolerates missing address', () {
      expect(Place.fromNominatim({'lat': 'x', 'lon': '1'}), isNull);
      final p = Place.fromNominatim({'lat': '1', 'lon': '2', 'display_name': 'A, B'})!;
      expect(p.city, '');
      expect(p.shortLabel, 'A');
    });
  });

  group('NominatimGeocodingService', () {
    test('search sends PH-restricted query with an identifying user agent', () async {
      late http.Request seen;
      final svc = NominatimGeocodingService(MockClient((req) async {
        seen = req;
        return http.Response(jsonEncode([_sample]), 200);
      }));
      final r = await svc.search('PLMun');
      expect(r.single.city, 'Muntinlupa');
      expect(seen.url.host, 'nominatim.openstreetmap.org');
      expect(seen.url.path, '/search');
      expect(seen.url.queryParameters['countrycodes'], 'ph');
      expect(seen.url.queryParameters['q'], 'PLMun');
      expect(seen.headers['User-Agent'], contains('BalayNimo'));
    });

    test('short queries make no request', () async {
      var calls = 0;
      final svc = NominatimGeocodingService(MockClient((_) async {
        calls++;
        return http.Response('[]', 200);
      }));
      expect(await svc.search('ab'), isEmpty);
      expect(calls, 0);
    });

    test('rate limit and server errors become friendly failures', () async {
      final limited =
          NominatimGeocodingService(MockClient((_) async => http.Response('', 429)));
      expect(() => limited.search('muntinlupa'), throwsA(isA<Failure>()));
      final broken =
          NominatimGeocodingService(MockClient((_) async => http.Response('', 500)));
      expect(() => broken.search('muntinlupa'), throwsA(isA<Failure>()));
    });

    test('reverse returns a place or null', () async {
      final ok = NominatimGeocodingService(
          MockClient((_) async => http.Response(jsonEncode(_sample), 200)));
      expect((await ok.reverse(14.4, 121.0))!.barangay, 'Poblacion');
      final none = NominatimGeocodingService(MockClient(
          (_) async => http.Response(jsonEncode({'error': 'Unable to geocode'}), 200)));
      expect(await none.reverse(0, 0), isNull);
    });
  });
}
