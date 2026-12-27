import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/map/domain/place.dart';

abstract class GeocodingService {
  /// Forward search restricted to the Philippines.
  Future<List<Place>> search(String query);

  /// Reverse geocode a pin. Returns null if nothing was found.
  Future<Place?> reverse(double lat, double lng);
}

/// OpenStreetMap Nominatim client.
/// Usage policy: max 1 request/second, identify the app in User-Agent, no
/// bulk use. Callers must debounce (the place search page waits 700 ms).
/// For production traffic switch to a hosted geocoder.
class NominatimGeocodingService implements GeocodingService {
  NominatimGeocodingService(this._client);
  final http.Client _client;

  static const _host = 'nominatim.openstreetmap.org';
  static const _headers = {
    'User-Agent': 'BalayNimo-Capstone/1.0 (student project)',
    'Accept-Language': 'en',
  };

  @override
  Future<List<Place>> search(String query) async {
    final q = query.trim();
    if (q.length < 3) return const [];
    final uri = Uri.https(_host, '/search', {
      'q': q,
      'format': 'jsonv2',
      'addressdetails': '1',
      'limit': '8',
      'countrycodes': 'ph',
    });
    final body = await _get(uri);
    final list = (jsonDecode(body) as List).cast<Map<String, dynamic>>();
    return list.map(Place.fromNominatim).whereType<Place>().toList();
  }

  @override
  Future<Place?> reverse(double lat, double lng) async {
    final uri = Uri.https(_host, '/reverse', {
      'lat': '$lat',
      'lon': '$lng',
      'format': 'jsonv2',
      'addressdetails': '1',
      'zoom': '18',
    });
    final decoded = jsonDecode(await _get(uri));
    if (decoded is! Map<String, dynamic> || decoded.containsKey('error')) {
      return null;
    }
    return Place.fromNominatim(decoded);
  }

  Future<String> _get(Uri uri) async {
    try {
      final res = await _client
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 12));
      if (res.statusCode == 429) {
        throw const Failure('Too many searches. Wait a moment and try again.');
      }
      if (res.statusCode != 200) {
        throw const Failure('Place search is unavailable right now.');
      }
      return res.body;
    } on Failure {
      rethrow;
    } catch (_) {
      throw const Failure(
          'Could not reach the place search. Check your connection.');
    }
  }
}
