import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/maintenance/domain/maintenance.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class MaintenanceRepository {
  Stream<List<MaintenanceRequest>> watchForTenant(String uid);
  Stream<List<MaintenanceRequest>> watchForLandlord(String uid);
  Stream<MaintenanceRequest?> watch(String id);
  Stream<List<MaintenanceUpdate>> watchUpdates(String id);

  /// Uploads photos then creates the request (id is generated client-side so
  /// photos can live under it).
  Future<String> create(MaintenanceRequest draft, List<Uint8List> photoBytes);
  Future<void> cancel(String id);
  Future<void> confirm(String id);
  Future<void> reopen(String id);

  Future<void> acknowledge(String id);
  Future<void> schedule(String id, DateTime at);
  Future<void> startWork(String id);
  Future<void> resolve(String id, {required String notes, int? costCentavos});

  Future<void> addUpdate(String id,
      {required String authorId,
      required String authorName,
      required String text});
}

class MaintenanceMapper {
  const MaintenanceMapper._();

  static MaintenanceRequest fromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    DateTime? ts(String k) => (d[k] as Timestamp?)?.toDate();
    return MaintenanceRequest(
      id: doc.id,
      leaseId: (d['leaseId'] as String?) ?? '',
      propertyId: (d['propertyId'] as String?) ?? '',
      propertyTitle: (d['propertyTitle'] as String?) ?? '',
      tenantId: (d['tenantId'] as String?) ?? '',
      tenantName: (d['tenantName'] as String?) ?? '',
      landlordId: (d['landlordId'] as String?) ?? '',
      category: MaintenanceCategory.parse(d['category'] as String?),
      priority: MaintenancePriority.parse(d['priority'] as String?),
      title: (d['title'] as String?) ?? '',
      description: (d['description'] as String?) ?? '',
      photos: ((d['photos'] as List?) ?? const [])
          .map((e) =>
              MaintenancePhoto.fromMap((e as Map).cast<String, dynamic>()))
          .toList(),
      status: MaintenanceStatus.parse(d['status'] as String?),
      scheduledAt: ts('scheduledAt'),
      resolutionNotes: (d['resolutionNotes'] as String?) ?? '',
      costCentavos: (d['costCentavos'] as num?)?.toInt(),
      createdAt: ts('createdAt'),
      updatedAt: ts('updatedAt'),
      resolvedAt: ts('resolvedAt'),
      videoUrl: d['videoUrl'] as String?,
    );
  }

  static MaintenanceUpdate updateFromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return MaintenanceUpdate(
      id: doc.id,
      authorId: (d['authorId'] as String?) ?? '',
      authorName: (d['authorName'] as String?) ?? '',
      text: (d['text'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class MaintenanceRepositoryImpl implements MaintenanceRepository {
  MaintenanceRepositoryImpl(this._db, this._storage);
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('maintenance_requests');

  Stream<List<MaintenanceRequest>> _list(String field, String uid) => _col
      .where(field, isEqualTo: uid)
      .orderBy('updatedAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(MaintenanceMapper.fromDoc).toList());

  @override
  Stream<List<MaintenanceRequest>> watchForTenant(String uid) =>
      _list('tenantId', uid);

  @override
  Stream<List<MaintenanceRequest>> watchForLandlord(String uid) =>
      _list('landlordId', uid);

  @override
  Stream<MaintenanceRequest?> watch(String id) => _col
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? MaintenanceMapper.fromDoc(s) : null);

  @override
  Stream<List<MaintenanceUpdate>> watchUpdates(String id) => _col
      .doc(id)
      .collection('updates')
      .orderBy('createdAt')
      .snapshots()
      .map((s) => s.docs.map(MaintenanceMapper.updateFromDoc).toList());

  Future<void> _update(String id, Map<String, dynamic> data) async {
    try {
      await _col
          .doc(id)
          .update({...data, 'updatedAt': FieldValue.serverTimestamp()});
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<String> create(
      MaintenanceRequest r, List<Uint8List> photoBytes) async {
    try {
      final ref = _col.doc();
      final photos = <MaintenancePhoto>[];
      for (var i = 0; i < photoBytes.length; i++) {
        final path = 'maintenance/${r.tenantId}/${ref.id}/$i.jpg';
        final file = _storage.ref(path);
        await file.putData(
            photoBytes[i], SettableMetadata(contentType: 'image/jpeg'));
        photos.add(
            MaintenancePhoto(path: path, url: await file.getDownloadURL()));
      }
      await ref.set({
        'leaseId': r.leaseId,
        'propertyId': r.propertyId,
        'propertyTitle': r.propertyTitle,
        'tenantId': r.tenantId,
        'tenantName': r.tenantName,
        'landlordId': r.landlordId,
        'category': r.category.key,
        'priority': r.priority.key,
        'title': r.title.trim(),
        'description': r.description.trim(),
        'photos': photos.map((p) => p.toMap()).toList(),
        'status': MaintenanceStatus.open.key,
        'resolutionNotes': '',
        if (r.videoUrl != null) 'videoUrl': r.videoUrl,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return ref.id;
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> cancel(String id) =>
      _update(id, {'status': MaintenanceStatus.cancelled.key});

  @override
  Future<void> confirm(String id) =>
      _update(id, {'status': MaintenanceStatus.closed.key});

  @override
  Future<void> reopen(String id) => _update(id, {
        'status': MaintenanceStatus.open.key,
        'resolvedAt': FieldValue.delete(),
      });

  @override
  Future<void> acknowledge(String id) =>
      _update(id, {'status': MaintenanceStatus.acknowledged.key});

  @override
  Future<void> schedule(String id, DateTime at) => _update(id, {
        'status': MaintenanceStatus.scheduled.key,
        'scheduledAt': Timestamp.fromDate(at),
      });

  @override
  Future<void> startWork(String id) =>
      _update(id, {'status': MaintenanceStatus.inProgress.key});

  @override
  Future<void> resolve(String id, {required String notes, int? costCentavos}) =>
      _update(id, {
        'status': MaintenanceStatus.resolved.key,
        'resolutionNotes': notes.trim(),
        if (costCentavos != null) 'costCentavos': costCentavos,
        'resolvedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> addUpdate(String id,
      {required String authorId,
      required String authorName,
      required String text}) async {
    final t = text.trim();
    if (t.isEmpty) throw const Failure('Write a message first.');
    if (t.length > MaintenanceRules.maxText) {
      throw const Failure('Message is too long.');
    }
    try {
      await _col.doc(id).collection('updates').add({
        'authorId': authorId,
        'authorName': authorName,
        'text': t,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final maintenanceRepositoryProvider = Provider<MaintenanceRepository>((ref) =>
    MaintenanceRepositoryImpl(
        ref.watch(firestoreProvider), ref.watch(firebaseStorageProvider)));

final myMaintenanceProvider =
    StreamProvider.autoDispose<List<MaintenanceRequest>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  final repo = ref.watch(maintenanceRepositoryProvider);
  return user.role.name == 'landlord'
      ? repo.watchForLandlord(user.uid)
      : repo.watchForTenant(user.uid);
});

final maintenanceProvider = StreamProvider.autoDispose
    .family<MaintenanceRequest?, String>(
        (ref, id) => ref.watch(maintenanceRepositoryProvider).watch(id));

final maintenanceUpdatesProvider = StreamProvider.autoDispose
    .family<List<MaintenanceUpdate>, String>(
        (ref, id) => ref.watch(maintenanceRepositoryProvider).watchUpdates(id));
