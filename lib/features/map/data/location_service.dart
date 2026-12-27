import 'package:geolocator/geolocator.dart';

enum LocationFailure { serviceDisabled, denied, deniedForever, unavailable }

class LocationResult {
  const LocationResult.ok(double this.lat, double this.lng) : failure = null;
  const LocationResult.fail(LocationFailure this.failure)
      : lat = null,
        lng = null;
  final double? lat;
  final double? lng;
  final LocationFailure? failure;
  bool get isOk => failure == null;
}

String locationFailureMessage(LocationFailure f) => switch (f) {
      LocationFailure.serviceDisabled =>
        'Turn on location services to use this.',
      LocationFailure.denied => 'Location permission was denied.',
      LocationFailure.deniedForever =>
        'Location is blocked. Enable it for BalayNimo in system settings.',
      LocationFailure.unavailable => 'Could not get your location. Try again.',
    };

abstract class LocationService {
  /// Asks for permission if needed, then returns the current position.
  Future<LocationResult> current();
  Future<void> openSettings();
}

class GeolocatorLocationService implements LocationService {
  @override
  Future<LocationResult> current() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationResult.fail(LocationFailure.serviceDisabled);
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) {
        return const LocationResult.fail(LocationFailure.denied);
      }
      if (perm == LocationPermission.deniedForever) {
        return const LocationResult.fail(LocationFailure.deniedForever);
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return LocationResult.ok(pos.latitude, pos.longitude);
    } catch (_) {
      return const LocationResult.fail(LocationFailure.unavailable);
    }
  }

  @override
  Future<void> openSettings() async {
    await Geolocator.openAppSettings();
  }
}
