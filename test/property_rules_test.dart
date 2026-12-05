import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/domain/property_rules.dart';

Property _property({
  String title = 'Bright 2BR apartment near school',
  String description = 'A well-kept two bedroom apartment with great natural light.',
  int price = 1500000,
  int maxOccupants = 3,
  int minLease = 6,
  int maxLease = 12,
  int images = 3,
  double lat = 14.4081,
  double lng = 121.0415,
  String city = 'Muntinlupa',
  String barangay = 'Poblacion',
  PropertyStatus status = PropertyStatus.draft,
}) =>
    Property(
      id: 'p1',
      landlordId: 'l1',
      landlordName: 'Landlord',
      landlordVerified: true,
      title: title,
      description: description,
      type: PropertyType.apartment,
      status: status,
      priceCentavos: price,
      depositMonths: 1,
      advanceMonths: 1,
      bedrooms: 2,
      bathrooms: 1,
      floorAreaSqm: 40,
      maxOccupants: maxOccupants,
      furnishing: Furnishing.semi,
      petsAllowed: false,
      smokingAllowed: false,
      minLeaseMonths: minLease,
      maxLeaseMonths: maxLease,
      address: PropertyAddress(city: city, barangay: barangay),
      location: GeoLocation(lat: lat, lng: lng, geohash: 'wdw'),
      availableFrom: DateTime(2027, 1, 1),
      images: List.generate(images, (i) => PropertyImage(path: '$i', url: 'u$i', order: i)),
    );

void main() {
  group('readinessIssues', () {
    test('valid listing has no issues', () {
      expect(PropertyRules.readinessIssues(_property()), isEmpty);
    });
    test('flags too few photos', () {
      final issues = PropertyRules.readinessIssues(_property(images: 2));
      expect(issues.single, contains('at least 3 photos'));
    });
    test('flags bad price, occupants, lease range and location', () {
      final issues = PropertyRules.readinessIssues(_property(
          price: 0, maxOccupants: 0, minLease: 12, maxLease: 6, lat: 0, lng: 0));
      expect(issues.length, 4);
    });
    test('flags short description and missing address', () {
      final issues = PropertyRules.readinessIssues(
          _property(description: 'short', city: '', barangay: ''));
      expect(issues.length, 3);
    });
    test('rejects overlong title', () {
      expect(
          PropertyRules.readinessIssues(_property(title: 'x' * 81)), isNotEmpty);
    });
  });

  group('status rules', () {
    test('toggle between active and inactive/rented without review', () {
      expect(
          PropertyRules.landlordCanToggle(PropertyStatus.active, PropertyStatus.inactive,
              previouslyVerified: true),
          isTrue);
      expect(
          PropertyRules.landlordCanToggle(PropertyStatus.active, PropertyStatus.rented,
              previouslyVerified: true),
          isTrue);
    });
    test('reactivation needs prior verification', () {
      expect(
          PropertyRules.landlordCanToggle(PropertyStatus.inactive, PropertyStatus.active,
              previouslyVerified: false),
          isFalse);
      expect(
          PropertyRules.landlordCanToggle(PropertyStatus.inactive, PropertyStatus.active,
              previouslyVerified: true),
          isTrue);
    });
    test('landlord can never publish directly', () {
      for (final from in [PropertyStatus.draft, PropertyStatus.pendingReview, PropertyStatus.rejected]) {
        expect(
            PropertyRules.landlordCanToggle(from, PropertyStatus.active, previouslyVerified: true),
            isFalse,
            reason: from.name);
      }
    });
    test('edits send reviewed listings back to review; drafts stay drafts', () {
      expect(PropertyRules.statusAfterEdit(PropertyStatus.draft), PropertyStatus.draft);
      expect(PropertyRules.statusAfterEdit(PropertyStatus.rejected), PropertyStatus.rejected);
      expect(PropertyRules.statusAfterEdit(PropertyStatus.active), PropertyStatus.pendingReview);
      expect(PropertyRules.statusAfterEdit(PropertyStatus.inactive), PropertyStatus.pendingReview);
    });
    test('only active listings are public', () {
      expect(PropertyRules.isPubliclyVisible(_property(status: PropertyStatus.active)), isTrue);
      expect(PropertyRules.isPubliclyVisible(_property(status: PropertyStatus.pendingReview)), isFalse);
    });
  });

  test('coordinate bounds', () {
    expect(PropertyRules.isValidPhCoordinate(14.4, 121.0), isTrue);
    expect(PropertyRules.isValidPhCoordinate(121.0, 14.4), isFalse); // swapped
    expect(PropertyRules.isValidPhCoordinate(0, 0), isFalse);
  });
}
