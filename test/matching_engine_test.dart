import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/search/domain/property_search.dart';

Property _p({
  String id = 'p',
  int price = 1000000,
  int occupants = 3,
  bool pets = true,
  bool smoking = false,
  int minLease = 6,
  int maxLease = 12,
  PropertyType type = PropertyType.apartment,
  List<String> amenities = const [],
  double lat = 14.4,
  double lng = 121.0,
  bool verified = false,
  bool landlordVerified = false,
}) =>
    Property(
      id: id,
      landlordId: 'l',
      landlordName: 'L',
      landlordVerified: landlordVerified,
      title: 't',
      description: 'd',
      type: type,
      status: PropertyStatus.active,
      verification:
          verified ? ListingVerification.verified : ListingVerification.unverified,
      priceCentavos: price,
      depositMonths: 1,
      advanceMonths: 1,
      bedrooms: 1,
      bathrooms: 1,
      floorAreaSqm: 20,
      maxOccupants: occupants,
      furnishing: Furnishing.semi,
      petsAllowed: pets,
      smokingAllowed: smoking,
      minLeaseMonths: minLease,
      maxLeaseMonths: maxLease,
      amenities: amenities,
      address: const PropertyAddress(),
      location: GeoLocation(lat: lat, lng: lng, geohash: 'wdw'),
      availableFrom: DateTime(2027, 1, 1),
    );

void main() {
  test('empty preferences give a neutral 50 and no criteria', () {
    final r = MatchingEngine.match(const TenantPreferences(), _p());
    expect(r.compatibilityPct, 50);
    expect(r.criteria, isEmpty);
    expect(const TenantPreferences().isEmpty, isTrue);
  });

  test('perfect fit scores 100', () {
    const prefs = TenantPreferences(
      budgetMaxCentavos: 1200000,
      occupants: 2,
      hasPets: true,
      preferredLeaseMonths: 12,
      propertyTypes: {PropertyType.apartment},
    );
    final r = MatchingEngine.match(prefs, _p());
    expect(r.compatibilityPct, 100);
    expect(r.level, MatchLevel.excellent);
    expect(r.dealBreakers, isEmpty);
  });

  group('budget', () {
    const prefs = TenantPreferences(budgetMaxCentavos: 1000000);
    test('within budget is full score', () {
      expect(MatchingEngine.match(prefs, _p(price: 900000)).compatibilityPct, 100);
    });
    test('slightly over decays linearly', () {
      // 15% over, overrun window is 30% => 0.5
      expect(MatchingEngine.match(prefs, _p(price: 1150000)).compatibilityPct, 50);
    });
    test('far over budget is a deal-breaker capped at 40', () {
      final r = MatchingEngine.match(prefs, _p(price: 1500000));
      expect(r.compatibilityPct, 0);
      expect(r.dealBreakers, contains('Rent is far above your budget'));
    });
  });

  group('location', () {
    const home = PreferredLocation(label: 'Work', lat: 14.4, lng: 121.0, radiusKm: 5);
    const prefs = TenantPreferences(preferredLocations: [home]);
    test('inside radius scores 1', () {
      expect(MatchingEngine.match(prefs, _p()).compatibilityPct, 100);
    });
    test('far away scores 0', () {
      expect(MatchingEngine.match(prefs, _p(lat: 15.5)).compatibilityPct, 0);
    });
    test('best of several places wins', () {
      const two = TenantPreferences(preferredLocations: [
        PreferredLocation(label: 'Far', lat: 20, lng: 125),
        home,
      ]);
      expect(MatchingEngine.match(two, _p()).compatibilityPct, 100);
    });
  });

  group('deal-breakers cap compatibility', () {
    test('pets not allowed caps at 50', () {
      const prefs = TenantPreferences(
          hasPets: true, budgetMaxCentavos: 2000000, occupants: 1);
      final r = MatchingEngine.match(prefs, _p(pets: false));
      expect(r.compatibilityPct, lessThanOrEqualTo(MatchingEngine.capPets));
      expect(r.dealBreakers, contains('Pets are not allowed'));
    });
    test('smoking not allowed caps at 50', () {
      const prefs = TenantPreferences(smoker: true, budgetMaxCentavos: 2000000);
      final r = MatchingEngine.match(prefs, _p(smoking: false));
      expect(r.compatibilityPct, lessThanOrEqualTo(MatchingEngine.capSmoking));
      expect(r.dealBreakers, contains('Smoking is not allowed'));
    });
    test('too many occupants caps at 40', () {
      const prefs = TenantPreferences(occupants: 5, budgetMaxCentavos: 2000000);
      final r = MatchingEngine.match(prefs, _p(occupants: 3));
      expect(r.compatibilityPct, lessThanOrEqualTo(MatchingEngine.capOccupants));
    });
    test('non-smoker and no pets are not penalised', () {
      const prefs = TenantPreferences(budgetMaxCentavos: 2000000);
      final r = MatchingEngine.match(prefs, _p(pets: false, smoking: false));
      expect(r.compatibilityPct, 100);
    });
  });

  test('lease outside range loses points, inside is perfect', () {
    const inside = TenantPreferences(preferredLeaseMonths: 9);
    const outside = TenantPreferences(preferredLeaseMonths: 24);
    expect(MatchingEngine.match(inside, _p()).compatibilityPct, 100);
    expect(MatchingEngine.match(outside, _p()).compatibilityPct, lessThan(100));
  });

  test('lifestyle averages type and amenities', () {
    const prefs = TenantPreferences(
      propertyTypes: {PropertyType.apartment},
      wantedAmenities: {'WiFi', 'Parking'},
    );
    final r = MatchingEngine.match(prefs, _p(amenities: const ['WiFi']));
    // (1 + 0.5) / 2 = 0.75
    expect(r.compatibilityPct, 75);
  });

  group('suitability blends trust', () {
    const prefs = TenantPreferences(budgetMaxCentavos: 2000000);
    test('unverified default trust is 40', () {
      final r = MatchingEngine.match(prefs, _p());
      expect(r.trustScore, 40);
      expect(r.suitabilityScore, (100 * 0.75 + 40 * 0.25).round());
    });
    test('verified listing and landlord raise suitability', () {
      final r = MatchingEngine.match(prefs, _p(),
          trust: const TrustSignals(listingVerified: true, landlordVerified: true));
      expect(r.trustScore, 100);
      expect(r.suitabilityScore, 100);
    });
    test('landlord trust score is averaged in', () {
      final r = MatchingEngine.match(prefs, _p(),
          trust: const TrustSignals(
              listingVerified: true, landlordVerified: true, landlordTrustScore: 70));
      expect(r.trustScore, 90);
    });
  });

  test('applicant view uses tenant-side trust', () {
    const prefs = TenantPreferences(budgetMaxCentavos: 2000000);
    final r = MatchingEngine.matchApplicant(prefs, _p(),
        trust: const TrustSignals(tenantVerified: true, tenantTrustScore: 80));
    expect(r.trustScore, 90);
    expect(r.suitabilityScore, (100 * 0.75 + 90 * 0.25).round());
  });

  test('preferences round-trip through toMap/fromMap', () {
    const prefs = TenantPreferences(
      budgetMinCentavos: 500000,
      budgetMaxCentavos: 1500000,
      occupants: 2,
      hasPets: true,
      smoker: false,
      preferredLeaseMonths: 12,
      preferredLocations: [PreferredLocation(label: 'School', lat: 14.5, lng: 121.1, radiusKm: 3)],
      propertyTypes: {PropertyType.condo, PropertyType.studio},
      wantedAmenities: {'WiFi'},
    );
    final back = TenantPreferences.fromMap(prefs.toMap());
    expect(back.budgetMaxCentavos, 1500000);
    expect(back.occupants, 2);
    expect(back.hasPets, isTrue);
    expect(back.preferredLocations.single.label, 'School');
    expect(back.preferredLocations.single.radiusKm, 3);
    expect(back.propertyTypes, {PropertyType.condo, PropertyType.studio});
    expect(TenantPreferences.fromMap(null).isEmpty, isTrue);
  });

  test('bestMatch sort orders by suitability and falls back to newest', () {
    const prefs = TenantPreferences(budgetMaxCentavos: 1000000);
    final cheap = _p(id: 'cheap', price: 900000);
    final pricey = _p(id: 'pricey', price: 1200000);
    final out = PropertySearch.apply(
      [pricey, cheap],
      const PropertyFilter(sort: SortOption.bestMatch),
      prefs: prefs,
    );
    expect(out.map((e) => e.id), ['cheap', 'pricey']);

    final noPrefs = PropertySearch.apply(
      [pricey, cheap],
      const PropertyFilter(sort: SortOption.bestMatch),
    );
    expect(noPrefs.length, 2);
  });
}
