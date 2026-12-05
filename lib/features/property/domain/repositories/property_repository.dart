import 'dart:typed_data';

import 'package:balaynimo/features/property/domain/entities/property.dart';

abstract class PropertyRepository {
  /// New document id (so images can be uploaded under it before first save).
  String newId();

  /// Creates a draft and uploads [images] (JPEG bytes).
  Future<void> create(Property property, List<Uint8List> images);

  /// Saves content edits. Listings that are not draft/rejected go back to
  /// `pending_review`. [removed] images are deleted from Storage.
  Future<void> update(
    Property property, {
    List<Uint8List> newImages = const [],
    List<PropertyImage> removed = const [],
  });

  Future<void> submitForReview(String propertyId);

  /// Active <-> inactive / rented toggles that need no review.
  Future<void> setStatus(String propertyId, PropertyStatus status);

  /// Deletes a draft and its images.
  Future<void> deleteDraft(Property property);

  Stream<List<Property>> watchMyListings(String landlordId);
  Stream<Property?> watchProperty(String propertyId);

  /// Active listings for tenant discovery (newest first, capped by [limit]).
  /// Filtering happens client-side; Phase 5 adds geohash-based narrowing.
  Stream<List<Property>> watchActiveListings({int limit = 200});

  // Admin
  Stream<List<Property>> watchPendingReview();
  Future<void> review({
    required String propertyId,
    required String adminUid,
    required bool approve,
    String? reason,
  });
}

