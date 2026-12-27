import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/map/data/location_service.dart';
import 'package:balaynimo/features/map/domain/place.dart';
import 'package:balaynimo/features/map/presentation/map_providers.dart';
import 'package:balaynimo/features/map/presentation/map_widgets.dart';
import 'package:balaynimo/features/map/presentation/place_search_page.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/widgets/property_widgets.dart';
import 'package:balaynimo/features/search/domain/property_search.dart';
import 'package:balaynimo/features/search/presentation/search_providers.dart';

/// Tenant "Map" tab. Shows the same filtered results as Explore as price pins.
class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key});

  @override
  ConsumerState<MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<MapPage> {
  final _map = MapController();
  bool _ready = false;
  bool _fitted = false;
  String? _selectedId;
  LatLng? _me;

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  void _fitTo(List<Property> items) {
    if (!_ready || _fitted || items.isEmpty) return;
    _fitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _map.fitCamera(CameraFit.coordinates(
        coordinates: [
          for (final p in items) LatLng(p.location.lat, p.location.lng)
        ],
        padding: const EdgeInsets.all(56),
        maxZoom: 16,
      ));
    });
  }

  Future<void> _locateMe() async {
    final res = await ref.read(locationServiceProvider).current();
    if (!mounted) return;
    if (!res.isOk) {
      showMessage(context, locationFailureMessage(res.failure!), error: true);
      return;
    }
    final p = LatLng(res.lat!, res.lng!);
    setState(() => _me = p);
    _map.move(p, 15);
  }

  Future<void> _searchArea() async {
    final place = await Navigator.of(context).push<Place>(
      MaterialPageRoute(builder: (_) => const PlaceSearchPage()),
    );
    if (place == null) return;
    ref.read(searchFilterProvider.notifier).update((f) => f.withNear(
          NearPoint(lat: place.lat, lng: place.lng, label: place.shortLabel),
        ));
    _fitted = true; // we are centering on the place instead
    _map.move(LatLng(place.lat, place.lng), 14);
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(searchFilterProvider);
    final results = ref.watch(searchResultsProvider);
    final items = results.valueOrNull ?? const <Property>[];
    _fitTo(items);

    Property? selected;
    for (final p in items) {
      if (p.id == _selectedId) selected = p;
    }

    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: kDefaultMapCenter,
            initialZoom: kDefaultZoom,
            onMapReady: () {
              _ready = true;
              _fitTo(ref.read(searchResultsProvider).valueOrNull ?? const []);
            },
            onTap: (_, __) => setState(() => _selectedId = null),
          ),
          children: [
            osmTileLayer(),
            if (filter.near != null && filter.radiusKm != null)
              CircleLayer(circles: [
                CircleMarker(
                  point: LatLng(filter.near!.lat, filter.near!.lng),
                  radius: filter.radiusKm! * 1000,
                  useRadiusInMeter: true,
                  color: Colors.blue.withAlpha(30),
                  borderColor: Colors.blue,
                  borderStrokeWidth: 1.5,
                ),
              ]),
            MarkerLayer(markers: [
              for (final p in items)
                propertyMarker(
                  p,
                  selected: p.id == _selectedId,
                  onTap: () => setState(() => _selectedId = p.id),
                ),
              if (_me != null) userMarker(_me!),
            ]),
            osmAttribution(),
          ],
        ),
        // Top bar: place search + result count.
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Material(
              elevation: 3,
              borderRadius: BorderRadius.circular(28),
              child: InkWell(
                borderRadius: BorderRadius.circular(28),
                onTap: _searchArea,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(children: [
                    const Icon(Icons.search),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        filter.near?.label ??
                            'Search a school, workplace or area',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (filter.near != null)
                      GestureDetector(
                        onTap: () => ref
                            .read(searchFilterProvider.notifier)
                            .update((f) => f.withNear(null)),
                        child: const Icon(Icons.close),
                      )
                    else
                      Text('${items.length} homes',
                          style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
            ),
          ),
        ),
        if (results.isLoading && !results.hasValue)
          const Center(child: CircularProgressIndicator()),
        Positioned(
          right: 12,
          bottom: selected == null ? 16 : 190,
          child: FloatingActionButton.small(
            heroTag: 'map-gps',
            tooltip: 'My location',
            onPressed: _locateMe,
            child: const Icon(Icons.my_location),
          ),
        ),
        if (selected != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: _PreviewCard(property: selected, filter: filter),
          ),
      ]),
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.property, required this.filter});
  final Property property;
  final PropertyFilter filter;

  @override
  Widget build(BuildContext context) {
    return PropertyCard(
      property: property,
      distanceKm: PropertySearch.distanceKm(property, filter),
      onTap: () => context.push('/property/${property.id}'),
    );
  }
}
