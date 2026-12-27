/// Pure-Dart entities for the property module (no Firebase imports).
library;

enum PropertyType {
  apartment('apartment', 'Apartment'),
  house('house', 'House'),
  condo('condo', 'Condominium'),
  studio('studio', 'Studio'),
  room('room', 'Room'),
  boardingHouse('boarding_house', 'Boarding house'),
  townhouse('townhouse', 'Townhouse');

  const PropertyType(this.key, this.label);
  final String key;
  final String label;

  static PropertyType parse(String? v) => PropertyType.values
      .firstWhere((e) => e.key == v, orElse: () => PropertyType.apartment);
}

enum PropertyStatus {
  draft('draft', 'Draft'),
  pendingReview('pending_review', 'Pending review'),
  active('active', 'Active'),
  rented('rented', 'Rented'),
  inactive('inactive', 'Inactive'),
  rejected('rejected', 'Rejected'),
  removed('removed', 'Removed');

  const PropertyStatus(this.key, this.label);
  final String key;
  final String label;

  static PropertyStatus parse(String? v) => PropertyStatus.values
      .firstWhere((e) => e.key == v, orElse: () => PropertyStatus.draft);
}

/// Mirrors `verificationStatus` of a listing ("Verified Property Badge").
enum ListingVerification {
  unverified,
  pending,
  verified,
  rejected;

  static ListingVerification parse(String? v) =>
      ListingVerification.values.firstWhere((e) => e.name == v,
          orElse: () => ListingVerification.unverified);
}

enum Furnishing {
  unfurnished('unfurnished', 'Unfurnished'),
  semi('semi', 'Semi-furnished'),
  full('full', 'Fully furnished');

  const Furnishing(this.key, this.label);
  final String key;
  final String label;

  static Furnishing parse(String? v) => Furnishing.values
      .firstWhere((e) => e.key == v, orElse: () => Furnishing.unfurnished);
}

class PropertyImage {
  const PropertyImage({
    required this.path,
    required this.url,
    this.caption = '',
    this.order = 0,
  });
  final String path;
  final String url;
  final String caption;
  final int order;

  PropertyImage copyWith({int? order}) => PropertyImage(
        path: path,
        url: url,
        caption: caption,
        order: order ?? this.order,
      );
}

class PropertyAddress {
  const PropertyAddress({
    this.street = '',
    this.barangay = '',
    this.city = '',
    this.province = '',
    this.zip = '',
  });
  final String street;
  final String barangay;
  final String city;
  final String province;
  final String zip;

  String get oneLine => [street, barangay, city, province]
      .where((s) => s.trim().isNotEmpty)
      .join(', ');
}

class GeoLocation {
  const GeoLocation(
      {required this.lat, required this.lng, required this.geohash});
  final double lat;
  final double lng;
  final String geohash;
}

class PropertyStats {
  const PropertyStats({
    this.views = 0,
    this.favorites = 0,
    this.inquiries = 0,
    this.applications = 0,
  });
  final int views;
  final int favorites;
  final int inquiries;
  final int applications;
}

class Property {
  const Property({
    required this.id,
    required this.landlordId,
    required this.landlordName,
    required this.landlordVerified,
    required this.title,
    required this.description,
    required this.type,
    required this.priceCentavos,
    required this.depositMonths,
    required this.advanceMonths,
    required this.bedrooms,
    required this.bathrooms,
    required this.floorAreaSqm,
    required this.maxOccupants,
    required this.furnishing,
    required this.petsAllowed,
    required this.smokingAllowed,
    required this.minLeaseMonths,
    required this.maxLeaseMonths,
    required this.address,
    required this.location,
    required this.availableFrom,
    this.landlordTrustScore,
    this.status = PropertyStatus.draft,
    this.verification = ListingVerification.unverified,
    this.rejectReason,
    this.houseRules = const [],
    this.amenities = const [],
    this.images = const [],
    this.hasPanorama = false,
    this.panoramaSceneCount = 0,
    this.stats = const PropertyStats(),
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String landlordId;
  final String landlordName;
  final bool landlordVerified;

  /// Denormalised copy of the landlord's trust score (0..100), written only by
  /// Cloud Functions; null until the landlord has been scored.
  final double? landlordTrustScore;
  final String title;
  final String description;
  final PropertyType type;
  final PropertyStatus status;
  final ListingVerification verification;
  final String? rejectReason;
  final int priceCentavos;
  final int depositMonths;
  final int advanceMonths;
  final int bedrooms;
  final int bathrooms;
  final double floorAreaSqm;
  final int maxOccupants;
  final Furnishing furnishing;
  final bool petsAllowed;
  final bool smokingAllowed;
  final int minLeaseMonths;
  final int maxLeaseMonths;
  final List<String> houseRules;
  final List<String> amenities;
  final PropertyAddress address;
  final GeoLocation location;
  final List<PropertyImage> images;
  final bool hasPanorama;
  final int panoramaSceneCount;
  final PropertyStats stats;
  final DateTime availableFrom;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String? get coverImageUrl => images.isEmpty ? null : images.first.url;
  bool get isVerifiedListing =>
      verification == ListingVerification.verified &&
      status == PropertyStatus.active;

  Property copyWith({
    PropertyStatus? status,
    ListingVerification? verification,
    List<PropertyImage>? images,
  }) =>
      Property(
        id: id,
        landlordId: landlordId,
        landlordName: landlordName,
        landlordVerified: landlordVerified,
        landlordTrustScore: landlordTrustScore,
        title: title,
        description: description,
        type: type,
        priceCentavos: priceCentavos,
        depositMonths: depositMonths,
        advanceMonths: advanceMonths,
        bedrooms: bedrooms,
        bathrooms: bathrooms,
        floorAreaSqm: floorAreaSqm,
        maxOccupants: maxOccupants,
        furnishing: furnishing,
        petsAllowed: petsAllowed,
        smokingAllowed: smokingAllowed,
        minLeaseMonths: minLeaseMonths,
        maxLeaseMonths: maxLeaseMonths,
        address: address,
        location: location,
        availableFrom: availableFrom,
        status: status ?? this.status,
        verification: verification ?? this.verification,
        rejectReason: rejectReason,
        houseRules: houseRules,
        amenities: amenities,
        images: images ?? this.images,
        hasPanorama: hasPanorama,
        panoramaSceneCount: panoramaSceneCount,
        stats: stats,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}
