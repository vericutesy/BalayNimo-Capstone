import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'package:balaynimo/features/map/data/geocoding_service.dart';
import 'package:balaynimo/features/map/data/location_service.dart';

final locationServiceProvider =
    Provider<LocationService>((ref) => GeolocatorLocationService());

final geocodingServiceProvider = Provider<GeocodingService>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return NominatimGeocodingService(client);
});
