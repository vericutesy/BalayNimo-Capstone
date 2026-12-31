import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/property/data/property_mapper.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/domain/property_rules.dart';
import 'package:balaynimo/features/property/domain/repositories/property_repository.dart';

class PropertyRepositoryImpl implements PropertyRepository {
  PropertyRepositoryImpl(this._db, this._storage);
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('properties');

  @override
  String newId() => _col.doc().id;

  Future<List<PropertyImage>> _upload(
      String propertyId, List<Uint8List> files, int startOrder) async {
    final out = <PropertyImage>[];
    final stamp = DateTime.now().microsecondsSinceEpoch;
    for (var i = 0; i < files.length; i++) {
      final path = 'properties/$propertyId/images/${stamp}_$i.jpg';
      final ref = _storage.ref(path);
      await ref.putData(files[i], SettableMetadata(contentType: 'image/jpeg'));
      out.add(PropertyImage(
        path: path,
        url: await ref.getDownloadURL(),
        order: startOrder + i,
      ));
    }
    return out;
  }

  Future<void> _deleteFiles(Iterable<PropertyImage> images) async {
    for (final img in images) {
      try {
        await _storage.ref(img.path).delete();
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found') rethrow;
      }
    }
  }

  @override
  Future<void> create(Property property, List<Uint8List> images) async {
    try {
      // Document first (rules for Storage check the owner via this doc).
      await _col.doc(property.id).set(PropertyMapper.toMap(
          property.copyWith(images: const []),
          isCreate: true));
      if (images.isNotEmpty) {
        final uploaded = await _upload(property.id, images, 0);
        await _col.doc(property.id).update(PropertyMapper.toMap(
              property.copyWith(images: uploaded),
              isCreate: false,
            ));
      }
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> update(
    Property property, {
    List<Uint8List> newImages = const [],
    List<PropertyImage> removed = const [],
  }) async {
    try {
      final removedPaths = removed.map((r) => r.path).toSet();
      final kept =
          property.images.where((i) => !removedPaths.contains(i.path)).toList();
      final added = await _upload(property.id, newImages, kept.length);
      final status = PropertyRules.statusAfterEdit(property.status);
      await _col.doc(property.id).update(PropertyMapper.toMap(
            property.copyWith(status: status, images: [...kept, ...added]),
            isCreate: false,
          ));
      await _deleteFiles(removed);
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> submitForReview(String propertyId) async {
    try {
      await _col.doc(propertyId).update({
        'status': PropertyStatus.pendingReview.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> setStatus(String propertyId, PropertyStatus status) async {
    try {
      await _col.doc(propertyId).update({
        'status': status.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> deleteDraft(Property property) async {
    try {
      if (property.status != PropertyStatus.draft) {
        throw const Failure('Only drafts can be deleted.');
      }
      await _deleteFiles(property.images);
      await _col.doc(property.id).delete();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Stream<List<Property>> watchMyListings(String landlordId) => _col
      .where('landlordId', isEqualTo: landlordId)
      .orderBy('updatedAt', descending: true)
      .snapshots()
      .map((s) =>
          s.docs.map((d) => PropertyMapper.fromMap(d.id, d.data())).toList());

  @override
  Stream<Property?> watchProperty(String propertyId) =>
      _col.doc(propertyId).snapshots().map(
            (d) => d.exists ? PropertyMapper.fromMap(d.id, d.data()!) : null,
          );

  @override
  Stream<List<Property>> watchActiveListings({int limit = 200}) => _col
      .where('status', isEqualTo: PropertyStatus.active.key)
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) =>
          s.docs.map((d) => PropertyMapper.fromMap(d.id, d.data())).toList());

  @override
  Stream<List<Property>> watchPendingReview() => _col
      .where('status', isEqualTo: PropertyStatus.pendingReview.key)
      .orderBy('updatedAt')
      .snapshots()
      .map((s) =>
          s.docs.map((d) => PropertyMapper.fromMap(d.id, d.data())).toList());

  @override
  Future<void> review({
    required String propertyId,
    required String adminUid,
    required bool approve,
    String? reason,
  }) async {
    try {
      final batch = _db.batch();
      batch.update(_col.doc(propertyId), {
        'status':
            (approve ? PropertyStatus.active : PropertyStatus.rejected).key,
        'verificationStatus': (approve
                ? ListingVerification.verified
                : ListingVerification.rejected)
            .name,
        if (approve) 'verificationRejectReason': FieldValue.delete(),
        if (!approve) 'verificationRejectReason': reason,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('audit_logs').doc(), {
        'actorId': adminUid,
        'action': approve ? 'listing_approved' : 'listing_rejected',
        'target': 'properties/$propertyId',
        'at': FieldValue.serverTimestamp(),
      });
      final listing = await _col.doc(propertyId).get();
      final landlordId = listing.data()?['landlordId'] as String?;
      if (landlordId != null) {
        batch.set(_db.collection('notifications').doc(), {
          'userId': landlordId,
          'type': 'listing',
          'title': approve ? 'Listing approved' : 'Listing rejected',
          'body': approve ? 'Your listing is now live.' : 'Reason: $reason',
          'data': {'route': '/listings'},
          'read': false,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }
}
