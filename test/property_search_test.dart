import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/search/domain/property_search.dart';

Property _p(
  String id, {
  int price = 1000000,
  PropertyType type = PropertyType.apartment,
  PropertyStatus status = PropertyStatus.active,
  int bedrooms = 2,
  int occupants = 3,
  bool pets = false,
  bool smoking = false,
  Furnishing furnishing = Furnishing.semi,
  List<String> amenities = const [],
  int minLease = 6,
  int maxLease = 24,
  DateTime? available,
  ListingVerification verification = ListingVerification.unverified,
  bool pano = false,
  String title = 'Sunny place',
  String barangay = 'Poblacion',
  String city = 'Muntinlupa',
  DateTime? created,
}) =>
    Property(
      id: id,
      landlordId: 'l',
      landlordName: 'L',
      landlordVerified: true,
      title: title,
      description: 'Near the school and market',
      type: type,
      status: status,
      verification: verification,
      priceCentavos: price,
      depositMonths: 1,
      advanceMonths: 1,
      bedrooms: bedrooms,
      bathrooms: 1,
      floorAreaSqm: 30,
      maxOccupants: occupants,
      furnishing: furnishing,
      petsAllowed: pets,
      smokingAllowed: smoking,
      minLeaseMonths: minLease,
      maxLeaseMonths: maxLease,
      amenities: amenities,
      address: PropertyAddress(barangay: barangay, city: city),
      location: const GeoLocation(lat: 14.4, lng: 121.0, geohash: 'wdw'),
      availableFrom: available ?? DateTime(2027, 1, 1),
      hasPanorama: pano,
      createdAt: created,
    );

List<String> ids(List<Property> l) => l.map((p) => p.id).toList();

void main() {
  test('only active listings are ever returned', () {
    final r = PropertySearch.apply([
      _p('a'),
      _p('d', status: PropertyStatus.draft),
      _p('r', status: PropertyStatus.pendingReview),
      _p('i', status: PropertyStatus.inactive),
    ], const PropertyFilter());
    expect(ids(r), ['a']);
  });

  test('text query matches every token across title, address and type', () {
    final all = [
      _p('a', barangay: 'Alabang'),
      _p('b', barangay: 'Poblacion', type: PropertyType.house),
    ];
    expect(ids(PropertySearch.apply(all, const PropertyFilter(query: 'alabang'))), ['a']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(query: 'poblacion house'))), ['b']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(query: 'POBLACION   muntinlupa'))), ['b']);
    expect(PropertySearch.apply(all, const PropertyFilter(query: 'cebu')), isEmpty);
  });

  test('price range is inclusive', () {
    final all = [_p('a', price: 500000), _p('b', price: 1000000), _p('c', price: 2000000)];
    const f = PropertyFilter(minPriceCentavos: 500000, maxPriceCentavos: 1000000);
    expect(ids(PropertySearch.apply(all, f))..sort(), ['a', 'b']);
  });

  test('type, bedrooms, occupants, furnishing', () {
    final all = [
      _p('a', type: PropertyType.condo, bedrooms: 1, occupants: 2, furnishing: Furnishing.full),
      _p('b', type: PropertyType.house, bedrooms: 3, occupants: 6),
    ];
    expect(ids(PropertySearch.apply(all, const PropertyFilter(types: {PropertyType.condo}))), ['a']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(minBedrooms: 2))), ['b']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(occupants: 4))), ['b']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(furnishings: {Furnishing.full}))), ['a']);
  });

  test('pets, smoking, verified, 360 toggles', () {
    final all = [
      _p('a', pets: true, smoking: true, verification: ListingVerification.verified, pano: true),
      _p('b'),
    ];
    expect(ids(PropertySearch.apply(all, const PropertyFilter(requirePetsAllowed: true))), ['a']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(requireSmokingAllowed: true))), ['a']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(verifiedOnly: true))), ['a']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(with360Only: true))), ['a']);
  });

  test('amenities must all be present', () {
    final all = [
      _p('a', amenities: ['Wi-Fi', 'Parking']),
      _p('b', amenities: ['Wi-Fi']),
    ];
    expect(ids(PropertySearch.apply(all, const PropertyFilter(amenities: {'Wi-Fi'})))..sort(), ['a', 'b']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(amenities: {'Wi-Fi', 'Parking'}))), ['a']);
  });

  test('lease length must fall inside the listing range', () {
    final all = [_p('a', minLease: 6, maxLease: 12), _p('b', minLease: 12, maxLease: 24)];
    expect(ids(PropertySearch.apply(all, const PropertyFilter(leaseMonths: 6))), ['a']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(leaseMonths: 12)))..sort(), ['a', 'b']);
    expect(PropertySearch.apply(all, const PropertyFilter(leaseMonths: 36)), isEmpty);
  });

  test('move-in date filter', () {
    final all = [_p('a', available: DateTime(2027, 1, 1)), _p('b', available: DateTime(2027, 6, 1))];
    expect(ids(PropertySearch.apply(all, PropertyFilter(availableBy: DateTime(2027, 2, 1)))), ['a']);
  });

  test('sorting', () {
    final all = [
      _p('mid', price: 2000000, created: DateTime(2027, 1, 2)),
      _p('cheap', price: 1000000, created: DateTime(2027, 1, 3)),
      _p('pricey', price: 3000000, created: DateTime(2027, 1, 1)),
      _p('nodate', price: 2500000),
    ];
    expect(ids(PropertySearch.apply(all, const PropertyFilter(sort: SortOption.priceAsc))),
        ['cheap', 'mid', 'nodate', 'pricey']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(sort: SortOption.priceDesc))),
        ['pricey', 'nodate', 'mid', 'cheap']);
    expect(ids(PropertySearch.apply(all, const PropertyFilter(sort: SortOption.newest))),
        ['cheap', 'mid', 'pricey', 'nodate']);
  });

  test('activeCount counts advanced filters only', () {
    expect(const PropertyFilter().activeCount, 0);
    expect(const PropertyFilter(query: 'x', sort: SortOption.priceAsc).activeCount, 0);
    expect(
        const PropertyFilter(minPriceCentavos: 1, maxPriceCentavos: 2, verifiedOnly: true, types: {PropertyType.house})
            .activeCount,
        3);
  });

  test('withQuery / withSort keep other fields', () {
    const f = PropertyFilter(verifiedOnly: true, minBedrooms: 2);
    final g = f.withQuery('abc').withSort(SortOption.priceDesc);
    expect(g.query, 'abc');
    expect(g.sort, SortOption.priceDesc);
    expect(g.verifiedOnly, isTrue);
    expect(g.minBedrooms, 2);
  });
}
