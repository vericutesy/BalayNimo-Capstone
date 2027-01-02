import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

/// Default map center when nothing else is known (Muntinlupa City).
const kDefaultMapCenter = LatLng(14.4081, 121.0415);
const kDefaultZoom = 13.0;

/// OpenStreetMap tiles. The OSM tile policy requires an identifying
/// user agent and visible attribution; keep both when changing tile sources.
Widget osmTileLayer() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'com.balaynimo.balaynimo',
      maxNativeZoom: 19,
    );

Widget osmAttribution() =>
    const SimpleAttributionWidget(source: Text('OpenStreetMap contributors'));

/// Price pill marker for a listing.
Marker propertyMarker(
  Property p, {
  required bool selected,
  required VoidCallback onTap,
}) {
  return Marker(
    point: LatLng(p.location.lat, p.location.lng),
    width: 76,
    height: 34,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? Colors.black : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.black26),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
        ),
        child: Text(
          Money.compactPeso(p.priceCentavos),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : Colors.black87,
          ),
        ),
      ),
    ),
  );
}

/// Blue dot for the user's current position.
Marker userMarker(LatLng point) => Marker(
      point: point,
      width: 22,
      height: 22,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.blue,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black38)],
        ),
      ),
    );

/// Pin whose tip is at [point].
Marker pinMarker(LatLng point, {Color color = Colors.red}) => Marker(
      point: point,
      width: 44,
      height: 44,
      alignment: Alignment.topCenter,
      child: Icon(Icons.location_on, size: 44, color: color),
    );

/// Small map on the listing details page. Tap it to open the full map.
class PropertyMiniMap extends StatelessWidget {
  const PropertyMiniMap({super.key, required this.lat, required this.lng});
  final double lat;
  final double lng;

  @override
  Widget build(BuildContext context) {
    final point = LatLng(lat, lng);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 200,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => _FullMapPage(point: point))),
          child: Stack(children: [
            AbsorbPointer(
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: 15,
                  interactionOptions:
                      const InteractionOptions(flags: InteractiveFlag.none),
                ),
                children: [
                  osmTileLayer(),
                  MarkerLayer(markers: [pinMarker(point)]),
                  osmAttribution(),
                ],
              ),
            ),
            const Positioned(
              top: 8,
              right: 8,
              child: Chip(
                avatar: Icon(Icons.open_in_full, size: 16),
                label: Text('View map'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FullMapPage extends StatelessWidget {
  const _FullMapPage({required this.point});
  final LatLng point;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Location')),
      body: FlutterMap(
        options: MapOptions(initialCenter: point, initialZoom: 16),
        children: [
          osmTileLayer(),
          MarkerLayer(markers: [pinMarker(point)]),
          osmAttribution(),
        ],
      ),
    );
  }
}