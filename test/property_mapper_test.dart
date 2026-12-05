import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/property/data/property_mapper.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

void main() {
  test('fromMap parses a full listing document', () {
    final p = PropertyMapper.fromMap('abc', {
      'landlordId': 'l1',
      'landlordName': 'Lan Lord',
      'landlordVerified': true,
      'title': 'Nice place',
      'description': 'desc',
      'type': 'boarding_house',
      'status': 'pending_review',
      'verificationStatus': 'verified',
      'priceCentavos': 1250000,
      'maxOccupants': 4,
      'furnishing': 'full',
      'petsAllowed': true,
      'amenities': ['Wi-Fi'],
      'address': {'city': 'Muntinlupa', 'barangay': 'Poblacion'},
      'location': {'lat': 14.4, 'lng': 121.0, 'geohash': 'wdw4'},
      'images': [
        {'path': 'b', 'url': 'ub', 'order': 1},
        {'path': 'a', 'url': 'ua', 'order': 0},
      ],
      'stats': {'views': 5},
      'availableFrom': Timestamp.fromDate(DateTime(2027, 2, 1)),
    });
    expect(p.id, 'abc');
    expect(p.type, PropertyType.boardingHouse);
    expect(p.status, PropertyStatus.pendingReview);
    expect(p.verification, ListingVerification.verified);
    expect(p.priceCentavos, 1250000);
    expect(p.furnishing, Furnishing.full);
    expect(p.images.map((i) => i.path), ['a', 'b']); // sorted by order
    expect(p.coverImageUrl, 'ua');
    expect(p.stats.views, 5);
    expect(p.address.oneLine, 'Poblacion, Muntinlupa');
    expect(p.availableFrom, DateTime(2027, 2, 1));
  });

  test('fromMap tolerates missing fields', () {
    final p = PropertyMapper.fromMap('x', {});
    expect(p.status, PropertyStatus.draft);
    expect(p.images, isEmpty);
    expect(p.coverImageUrl, isNull);
    expect(p.maxOccupants, 1);
  });
}
