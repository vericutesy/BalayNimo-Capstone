import 'package:balaynimo/features/property/domain/entities/property.dart';

/// Business rules for listings. Pure Dart so they are unit-testable.
/// The status-transition rules MUST stay in sync with `firestore.rules`.
class PropertyRules {
  const PropertyRules._();

  static const minImages = 3;
  static const maxImages = 20;
  static const maxTitleLength = 80;
  static const minDescriptionLength = 30;

  // Philippines bounding box (generous) used to catch swapped/garbage coordinates.
  static const _latMin = 4.5, _latMax = 21.5, _lngMin = 116.0, _lngMax = 127.0;

  static bool isValidPhCoordinate(double lat, double lng) =>
      lat >= _latMin && lat <= _latMax && lng >= _lngMin && lng <= _lngMax;

  /// Returns human-readable problems that block submitting a listing for
  /// review. An empty list means the listing is ready.
  static List<String> readinessIssues(Property p) {
    final issues = <String>[];
    if (p.title.trim().isEmpty) issues.add('Add a title.');
    if (p.title.trim().length > maxTitleLength) {
      issues.add('Title must be at most $maxTitleLength characters.');
    }
    if (p.description.trim().length < minDescriptionLength) {
      issues
          .add('Description needs at least $minDescriptionLength characters.');
    }
    if (p.priceCentavos <= 0) {
      issues.add('Monthly rent must be greater than zero.');
    }
    if (p.maxOccupants < 1) issues.add('Maximum occupants must be at least 1.');
    if (p.minLeaseMonths < 1) {
      issues.add('Minimum lease must be at least 1 month.');
    }
    if (p.minLeaseMonths > p.maxLeaseMonths) {
      issues.add('Minimum lease cannot exceed maximum lease.');
    }
    if (p.address.city.trim().isEmpty) {
      issues.add('Add the city or municipality.');
    }
    if (p.address.barangay.trim().isEmpty) issues.add('Add the barangay.');
    if (!isValidPhCoordinate(p.location.lat, p.location.lng)) {
      issues.add('Set a valid location inside the Philippines.');
    }
    if (p.images.length < minImages) {
      issues.add(
          'Upload at least $minImages photos (you have ${p.images.length}).');
    }
    if (p.images.length > maxImages) {
      issues.add('At most $maxImages photos are allowed.');
    }
    return issues;
  }

  /// Statuses from which a landlord may (re)submit for review.
  static const _submittable = {
    PropertyStatus.draft,
    PropertyStatus.rejected,
    PropertyStatus.active,
    PropertyStatus.inactive,
    PropertyStatus.rented,
    PropertyStatus.pendingReview,
  };

  /// Status-only changes a landlord can make without admin review.
  /// (Content edits always go back through review.)
  static bool landlordCanToggle(
    PropertyStatus from,
    PropertyStatus to, {
    required bool previouslyVerified,
  }) {
    if (from == PropertyStatus.active &&
        (to == PropertyStatus.inactive || to == PropertyStatus.rented)) {
      return true;
    }
    if ((from == PropertyStatus.inactive || from == PropertyStatus.rented) &&
        to == PropertyStatus.active) {
      return previouslyVerified;
    }
    return false;
  }

  static bool landlordCanSubmit(PropertyStatus from) =>
      _submittable.contains(from);

  /// Status a listing gets after the landlord saves content edits.
  static PropertyStatus statusAfterEdit(PropertyStatus current) =>
      (current == PropertyStatus.draft || current == PropertyStatus.rejected)
          ? current
          : PropertyStatus.pendingReview;

  /// Only active listings are visible to tenants.
  static bool isPubliclyVisible(Property p) =>
      p.status == PropertyStatus.active;
}
