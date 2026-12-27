import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/map/data/location_service.dart';
import 'package:balaynimo/features/map/domain/place.dart';
import 'package:balaynimo/features/map/presentation/map_providers.dart';
import 'package:balaynimo/features/map/presentation/map_widgets.dart';
import 'package:balaynimo/features/map/presentation/place_search_page.dart';
import 'package:balaynimo/features/property/domain/property_rules.dart';

/// Result of the picker: the exact pin plus, when reverse geocoding worked,
/// the address details to prefill the listing form.
class PickedLocation {
  const PickedLocation({required this.lat, required this.lng, this.place});
  final double lat;
  final double lng;
  final Place? place;
}

/// Landlord tool: tap the map (or search / use GPS) to place the exact pin.
class LocationPickerPage extends ConsumerStatefulWidget {
  const LocationPickerPage({super.key, this.initialLat, this.initialLng});
  final double? initialLat;
  final double? initialLng;

  @override
  ConsumerState<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends ConsumerState<LocationPickerPage> {
  final _map = MapController();
  LatLng? _pin;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final lat = widget.initialLat, lng = widget.initialLng;
    if (lat != null &&
        lng != null &&
        PropertyRules.isValidPhCoordinate(lat, lng)) {
      _pin = LatLng(lat, lng);
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _moveTo(LatLng p, {double zoom = 17}) {
    setState(() => _pin = p);
    _map.move(p, zoom);
  }

  Future<void> _search() async {
    final place = await Navigator.of(context).push<Place>(
      MaterialPageRoute(
          builder: (_) => const PlaceSearchPage(title: 'Find the property')),
    );
    if (place != null) _moveTo(LatLng(place.lat, place.lng));
  }

  Future<void> _useMyLocation() async {
    final res = await ref.read(locationServiceProvider).current();
    if (!mounted) return;
    if (res.isOk) {
      _moveTo(LatLng(res.lat!, res.lng!));
    } else {
      showMessage(context, locationFailureMessage(res.failure!), error: true);
    }
  }

  Future<void> _confirm() async {
    final pin = _pin;
    if (pin == null) return;
    if (!PropertyRules.isValidPhCoordinate(pin.latitude, pin.longitude)) {
      showMessage(context, 'Pick a location inside the Philippines.',
          error: true);
      return;
    }
    setState(() => _busy = true);
    Place? place;
    try {
      place = await ref
          .read(geocodingServiceProvider)
          .reverse(pin.latitude, pin.longitude);
    } catch (_) {
      // Address autofill is optional; the pin alone is still valid.
    }
    if (!mounted) return;
    Navigator.of(context).pop(
        PickedLocation(lat: pin.latitude, lng: pin.longitude, place: place));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Set exact location'),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: _search,
          ),
        ],
      ),
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _pin ?? kDefaultMapCenter,
            initialZoom: _pin == null ? kDefaultZoom : 17,
            onTap: (_, point) => setState(() => _pin = point),
          ),
          children: [
            osmTileLayer(),
            if (_pin != null) MarkerLayer(markers: [pinMarker(_pin!)]),
            osmAttribution(),
          ],
        ),
        Positioned(
          right: 12,
          bottom: 110,
          child: FloatingActionButton.small(
            heroTag: 'picker-gps',
            tooltip: 'Use my location',
            onPressed: _useMyLocation,
            child: const Icon(Icons.my_location),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Material(
                color: Colors.black.withAlpha(170),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    _pin == null
                        ? 'Tap the map to drop the pin on the property.'
                        : '${_pin!.latitude.toStringAsFixed(6)}, ${_pin!.longitude.toStringAsFixed(6)}',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: (_pin == null || _busy) ? null : _confirm,
                child: _busy
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('Confirm location'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
