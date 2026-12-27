import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:balaynimo/features/property/domain/entities/property.dart';

/// Converts between [Property] and the `properties/{id}` Firestore schema.
class PropertyMapper {
  const PropertyMapper._();

  /// Fields written by the client on create/update. Server-controlled fields
  /// (status transitions by admin, verification, stats) are handled elsewhere.
  static Map<String, dynamic> toMap(Property p, {required bool isCreate}) {
    return {
      // Denormalized landlord fields are immutable after create (rules).
      if (isCreate) ...{
        'landlordId': p.landlordId,
        'landlordName': p.landlordName,
        'landlordVerified': p.landlordVerified,
      },
      'title': p.title.trim(),
      'description': p.description.trim(),
      'type': p.type.key,
      'status': p.status.key,
      'priceCentavos': p.priceCentavos,
      'depositMonths': p.depositMonths,
      'advanceMonths': p.advanceMonths,
      'bedrooms': p.bedrooms,
      'bathrooms': p.bathrooms,
      'floorAreaSqm': p.floorAreaSqm,
      'maxOccupants': p.maxOccupants,
      'furnishing': p.furnishing.key,
      'petsAllowed': p.petsAllowed,
      'smokingAllowed': p.smokingAllowed,
      'minLeaseMonths': p.minLeaseMonths,
      'maxLeaseMonths': p.maxLeaseMonths,
      'houseRules': p.houseRules,
      'amenities': p.amenities,
      'address': {
        'street': p.address.street.trim(),
        'barangay': p.address.barangay.trim(),
        'city': p.address.city.trim(),
        'province': p.address.province.trim(),
        'zip': p.address.zip.trim(),
      },
      'location': {
        'lat': p.location.lat,
        'lng': p.location.lng,
        'geohash': p.location.geohash,
      },
      'images': [
        for (var i = 0; i < p.images.length; i++)
          {
            'path': p.images[i].path,
            'url': p.images[i].url,
            'caption': p.images[i].caption,
            'order': i,
          }
      ],
      'coverImageUrl': p.coverImageUrl,
      'availableFrom': Timestamp.fromDate(p.availableFrom),
      'updatedAt': FieldValue.serverTimestamp(),
      if (isCreate) ...{
        'verificationStatus': ListingVerification.unverified.name,
        'hasPanorama': false,
        'panoramaSceneCount': 0,
        'stats': {
          'views': 0,
          'favorites': 0,
          'inquiries': 0,
          'applications': 0
        },
        'createdAt': FieldValue.serverTimestamp(),
      },
    };
  }

  static Property fromMap(String id, Map<String, dynamic> d) {
    final addr = (d['address'] as Map?)?.cast<String, dynamic>() ?? const {};
    final loc = (d['location'] as Map?)?.cast<String, dynamic>() ?? const {};
    final stats = (d['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
    final images = ((d['images'] as List?) ?? const [])
        .map((e) => (e as Map).cast<String, dynamic>())
        .map((m) => PropertyImage(
              path: (m['path'] as String?) ?? '',
              url: (m['url'] as String?) ?? '',
              caption: (m['caption'] as String?) ?? '',
              order: (m['order'] as num?)?.toInt() ?? 0,
            ))
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    DateTime? ts(Object? v) => v is Timestamp ? v.toDate() : null;

    return Property(
      id: id,
      landlordId: (d['landlordId'] as String?) ?? '',
      landlordName: (d['landlordName'] as String?) ?? '',
      landlordVerified: (d['landlordVerified'] as bool?) ?? false,
      landlordTrustScore: (d['landlordTrustScore'] as num?)?.toDouble(),
      title: (d['title'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      type: PropertyType.parse(d['type'] as String?),
      status: PropertyStatus.parse(d['status'] as String?),
      verification:
          ListingVerification.parse(d['verificationStatus'] as String?),
      rejectReason: d['verificationRejectReason'] as String?,
      priceCentavos: (d['priceCentavos'] as num?)?.toInt() ?? 0,
      depositMonths: (d['depositMonths'] as num?)?.toInt() ?? 0,
      advanceMonths: (d['advanceMonths'] as num?)?.toInt() ?? 0,
      bedrooms: (d['bedrooms'] as num?)?.toInt() ?? 0,
      bathrooms: (d['bathrooms'] as num?)?.toInt() ?? 0,
      floorAreaSqm: (d['floorAreaSqm'] as num?)?.toDouble() ?? 0,
      maxOccupants: (d['maxOccupants'] as num?)?.toInt() ?? 1,
      furnishing: Furnishing.parse(d['furnishing'] as String?),
      petsAllowed: (d['petsAllowed'] as bool?) ?? false,
      smokingAllowed: (d['smokingAllowed'] as bool?) ?? false,
      minLeaseMonths: (d['minLeaseMonths'] as num?)?.toInt() ?? 1,
      maxLeaseMonths: (d['maxLeaseMonths'] as num?)?.toInt() ?? 12,
      houseRules: ((d['houseRules'] as List?) ?? const []).cast<String>(),
      amenities: ((d['amenities'] as List?) ?? const []).cast<String>(),
      address: PropertyAddress(
        street: (addr['street'] as String?) ?? '',
        barangay: (addr['barangay'] as String?) ?? '',
        city: (addr['city'] as String?) ?? '',
        province: (addr['province'] as String?) ?? '',
        zip: (addr['zip'] as String?) ?? '',
      ),
      location: GeoLocation(
        lat: (loc['lat'] as num?)?.toDouble() ?? 0,
        lng: (loc['lng'] as num?)?.toDouble() ?? 0,
        geohash: (loc['geohash'] as String?) ?? '',
      ),
      images: images,
      hasPanorama: (d['hasPanorama'] as bool?) ?? false,
      panoramaSceneCount: (d['panoramaSceneCount'] as num?)?.toInt() ?? 0,
      stats: PropertyStats(
        views: (stats['views'] as num?)?.toInt() ?? 0,
        favorites: (stats['favorites'] as num?)?.toInt() ?? 0,
        inquiries: (stats['inquiries'] as num?)?.toInt() ?? 0,
        applications: (stats['applications'] as num?)?.toInt() ?? 0,
      ),
      availableFrom: ts(d['availableFrom']) ?? DateTime.now(),
      createdAt: ts(d['createdAt']),
      updatedAt: ts(d['updatedAt']),
    );
  }
}
