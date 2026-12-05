import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/search/domain/property_search.dart';

Property _at(String id, double lat, double lng, {int price = 1000000}) => Property(
      id: id,
      landlordId: 'l',
      landlordName: 'L',
      landlordVerified: true,
      title: id,
      description: 'd',
      type: PropertyType.apartment,
      status: PropertyStatus.active,
      priceCentavos: price,
      depositMonths: 1,
      advanceMonths: 1,
      bedrooms: 1,
      bathrooms: 1,
      floorAreaSqm: 20,
      maxOccupants: 2,
      furnishing: Furnishing.semi,
      petsAllowed: false,
      smokingAllowed: false,
      minLeaseMonths: 6,
      maxLeaseMonths: 12,
      address: const PropertyAddress(city: 'X'),
      location: GeoLocation(lat: lat, lng: lng, geohash: ''),
      availableFrom: DateTime(2027, 1, 1),
    );

// Center: Poblacion, Muntinlupa. ~1 degree of latitude = 111 km.
const _center = NearPoint(lat: 14.4081, lng: 121.0415, label: 'PLMun');
final _near = _at('near', 14.4090, 121.0420); // ~0.1 km
final _mid = _at('mid', 14.4531, 121.0415); // ~5 km north
final _far = _at('far', 14.5995, 120.9842); // Manila, ~22 km

List<String> ids(List<Property> l) => l.map((p) => p.id).toList();

void main() {
  final all = [_far, _near, _mid];

  test('withNear sets default radius and distance sort', () {
    final f = const PropertyFilter().withNear(_center);
    expect(f.near, isNotNull);
    expect(f.radiusKm, PropertyFilter.defaultRadiusKm);
    expect(f.sort, SortOption.distance);
  });

  test('distance sort orders nearest first', () {
    final f = const PropertyFilter().withNear(_center).withRadius(null);
    expect(ids(PropertySearch.apply(all, f)), ['near', 'mid', 'far']);
  });

  test('radius cuts off distant listings', () {
    final f = const PropertyFilter().withNear(_center, radiusKm: 1);
    expect(ids(PropertySearch.apply(all, f)), ['near']);
    final g = const PropertyFilter().withNear(_center, radiusKm: 10);
    expect(ids(PropertySearch.apply(all, g)), ['near', 'mid']);
    final h = const PropertyFilter().withNear(_center, radiusKm: 25);
    expect(ids(PropertySearch.apply(all, h)), ['near', 'mid', 'far']);
  });

  test('withRadius(null) keeps the center but removes the cutoff', () {
    final f = const PropertyFilter().withNear(_center, radiusKm: 1).withRadius(null);
    expect(f.near, isNotNull);
    expect(f.radiusKm, isNull);
    expect(PropertySearch.apply(all, f).length, 3);
  });

  test('clearing the center drops radius and falls back from distance sort', () {
    final f = const PropertyFilter().withNear(_center).withNear(null);
    expect(f.near, isNull);
    expect(f.radiusKm, isNull);
    expect(f.sort, SortOption.newest);
  });

  test('clearing the center keeps a non-distance sort the user chose', () {
    final f = const PropertyFilter()
        .withNear(_center)
        .withSort(SortOption.priceAsc)
        .withNear(null);
    expect(f.sort, SortOption.priceAsc);
  });

  test('other filters survive center changes', () {
    final f = const PropertyFilter(verifiedOnly: true, minBedrooms: 2)
        .withQuery('abc')
        .withNear(_center);
    expect(f.verifiedOnly, isTrue);
    expect(f.minBedrooms, 2);
    expect(f.query, 'abc');
  });

  test('distanceKm is null without a center and sensible with one', () {
    expect(PropertySearch.distanceKm(_near, const PropertyFilter()), isNull);
    final d = PropertySearch.distanceKm(_mid, const PropertyFilter().withNear(_center))!;
    expect(d, closeTo(5.0, 0.2));
  });

  test('distance sort without a center falls back to newest', () {
    final out = PropertySearch.apply(all, const PropertyFilter(sort: SortOption.distance));
    expect(out.length, 3);
  });

  test('location does not count as an advanced filter', () {
    expect(const PropertyFilter().withNear(_center).activeCount, 0);
  });
}
