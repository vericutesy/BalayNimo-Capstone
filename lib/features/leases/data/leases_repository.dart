import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class LeasesRepository {
  Stream<List<Lease>> watchForTenant(String uid);
  Stream<List<Lease>> watchForLandlord(String uid);
  Stream<Lease?> watch(String id);

  /// Creates the lease for an approved application and marks it `leased`
  /// in one atomic batch.
  Future<void> createFromApplication(Lease lease);
  Future<void> sign(Lease lease, String uid);
  Future<void> requestRenewal(Lease lease, String uid,
      {required DateTime proposedEnd, String reason = ''});
  Future<void> requestTermination(Lease lease, String uid,
      {required String reason});
  Future<void> resolveRequest(Lease lease, {required bool accept});

  Stream<List<Inspection>> watchInspections(String leaseId);
  Future<void> addInspection(String leaseId, Inspection inspection);
  Future<void> acknowledgeInspection(
      String leaseId, String inspectionId, String uid);
}

class LeaseMapper {
  const LeaseMapper._();

  static Map<String, dynamic> toCreateMap(Lease l) => {
        'propertyId': l.propertyId,
        'propertyTitle': l.propertyTitle,
        'landlordId': l.landlordId,
        'landlordName': l.landlordName,
        'tenantId': l.tenantId,
        'tenantName': l.tenantName,
        'rentCentavos': l.rentCentavos,
        'depositCentavos': l.depositCentavos,
        'advanceCentavos': l.advanceCentavos,
        'startDate': Timestamp.fromDate(l.startDate),
        'endDate': Timestamp.fromDate(l.endDate),
        'paymentDueDay': l.paymentDueDay,
        'terms': l.terms,
        'status': LeaseStatus.pendingSignature.key,
        'landlordSignedAt': null,
        'tenantSignedAt': null,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  static Lease fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    DateTime? ts(String k) => (d[k] as Timestamp?)?.toDate();
    final r = (d['request'] as Map?)?.cast<String, dynamic>();
    return Lease(
      id: doc.id,
      propertyId: (d['propertyId'] as String?) ?? '',
      propertyTitle: (d['propertyTitle'] as String?) ?? '',
      landlordId: (d['landlordId'] as String?) ?? '',
      landlordName: (d['landlordName'] as String?) ?? '',
      tenantId: (d['tenantId'] as String?) ?? '',
      tenantName: (d['tenantName'] as String?) ?? '',
      rentCentavos: (d['rentCentavos'] as num?)?.toInt() ?? 0,
      depositCentavos: (d['depositCentavos'] as num?)?.toInt() ?? 0,
      advanceCentavos: (d['advanceCentavos'] as num?)?.toInt() ?? 0,
      startDate: ts('startDate') ?? DateTime.now(),
      endDate: ts('endDate') ?? DateTime.now(),
      paymentDueDay: (d['paymentDueDay'] as num?)?.toInt() ?? 1,
      terms: (d['terms'] as String?) ?? '',
      status: LeaseStatus.parse(d['status'] as String?),
      landlordSignedAt: ts('landlordSignedAt'),
      tenantSignedAt: ts('tenantSignedAt'),
      request: r == null
          ? null
          : LeaseRequest(
              kind: r['kind'] == 'renewal'
                  ? LeaseRequestKind.renewal
                  : LeaseRequestKind.termination,
              byUid: (r['by'] as String?) ?? '',
              reason: (r['reason'] as String?) ?? '',
              proposedEndDate: (r['proposedEndDate'] as Timestamp?)?.toDate(),
              at: (r['at'] as Timestamp?)?.toDate(),
            ),
      createdAt: ts('createdAt'),
    );
  }

  static Inspection inspectionFromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Inspection(
      id: doc.id,
      type: InspectionType.parse(d['type'] as String?),
      items: ((d['items'] as List?) ?? const [])
          .map(
              (e) => InspectionItem.fromMap((e as Map).cast<String, dynamic>()))
          .toList(),
      createdBy: (d['createdBy'] as String?) ?? '',
      notes: (d['notes'] as String?) ?? '',
      acknowledgedBy: d['acknowledgedBy'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class LeasesRepositoryImpl implements LeasesRepository {
  LeasesRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('leases');

  Stream<List<Lease>> _list(String field, String uid) => _col
      .where(field, isEqualTo: uid)
      .orderBy('updatedAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(LeaseMapper.fromDoc).toList());

  @override
  Stream<List<Lease>> watchForTenant(String uid) => _list('tenantId', uid);

  @override
  Stream<List<Lease>> watchForLandlord(String uid) => _list('landlordId', uid);

  @override
  Stream<Lease?> watch(String id) => _col
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? LeaseMapper.fromDoc(s) : null);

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
  Future<void> createFromApplication(Lease lease) async {
    final err = LeaseRules.validateTerms(
      rentCentavos: lease.rentCentavos,
      depositCentavos: lease.depositCentavos,
      advanceCentavos: lease.advanceCentavos,
      start: lease.startDate,
      end: lease.endDate,
      dueDay: lease.paymentDueDay,
    );
    if (err != null) throw Failure(err);
    try {
      final batch = _db.batch();
      batch.set(_col.doc(lease.id), LeaseMapper.toCreateMap(lease));
      batch.update(_db.collection('applications').doc(lease.id), {
        'status': ApplicationStatus.leased.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> sign(Lease lease, String uid) {
    if (!LeaseRules.canSign(lease, uid)) {
      throw const Failure('This lease cannot be signed right now.');
    }
    final isLandlord = uid == lease.landlordId;
    final landlordSigned = isLandlord || lease.landlordSignedAt != null;
    final tenantSigned = !isLandlord || lease.tenantSignedAt != null;
    return _update(lease.id, {
      isLandlord ? 'landlordSignedAt' : 'tenantSignedAt':
          FieldValue.serverTimestamp(),
      'status': LeaseRules.statusAfterSign(
              landlordSigned: landlordSigned, tenantSigned: tenantSigned)
          .key,
    });
  }

  @override
  Future<void> requestRenewal(Lease lease, String uid,
      {required DateTime proposedEnd, String reason = ''}) {
    if (!LeaseRules.canRequestRenewal(lease, uid, DateTime.now())) {
      throw const Failure(
          'Renewal can be requested in the last 60 days of an active lease.');
    }
    if (!proposedEnd.isAfter(lease.endDate)) {
      throw const Failure('The new end date must be after the current one.');
    }
    return _update(lease.id, {
      'status': LeaseStatus.renewalRequested.key,
      'request': {
        'kind': 'renewal',
        'by': uid,
        'reason': reason,
        'proposedEndDate': Timestamp.fromDate(proposedEnd),
        'at': Timestamp.now(),
      },
    });
  }

  @override
  Future<void> requestTermination(Lease lease, String uid,
      {required String reason}) {
    if (!LeaseRules.canRequestTermination(lease, uid)) {
      throw const Failure('This lease cannot be terminated right now.');
    }
    if (reason.trim().isEmpty) throw const Failure('Please give a reason.');
    return _update(lease.id, {
      'status': LeaseStatus.terminationRequested.key,
      'request': {
        'kind': 'termination',
        'by': uid,
        'reason': reason.trim(),
        'at': Timestamp.now(),
      },
    });
  }

  @override
  Future<void> resolveRequest(Lease lease, {required bool accept}) {
    final r = lease.request;
    if (r == null) throw const Failure('There is no request to answer.');
    if (r.kind == LeaseRequestKind.renewal) {
      return _update(lease.id, {
        'status': LeaseStatus.active.key,
        if (accept && r.proposedEndDate != null)
          'endDate': Timestamp.fromDate(r.proposedEndDate!),
        'request': FieldValue.delete(),
      });
    }
    return accept
        ? _update(lease.id, {'status': LeaseStatus.terminated.key})
        : _update(lease.id, {
            'status': LeaseStatus.active.key,
            'request': FieldValue.delete(),
          });
  }

  CollectionReference<Map<String, dynamic>> _insp(String leaseId) =>
      _col.doc(leaseId).collection('inspections');

  @override
  Stream<List<Inspection>> watchInspections(String leaseId) => _insp(leaseId)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map(LeaseMapper.inspectionFromDoc).toList());

  @override
  Future<void> addInspection(String leaseId, Inspection i) async {
    if (i.items.isEmpty) throw const Failure('Add at least one area.');
    try {
      await _insp(leaseId).add({
        'type': i.type.key,
        'items': i.items.map((e) => e.toMap()).toList(),
        'notes': i.notes,
        'createdBy': i.createdBy,
        'acknowledgedBy': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> acknowledgeInspection(
      String leaseId, String inspectionId, String uid) async {
    try {
      await _insp(leaseId).doc(inspectionId).update({'acknowledgedBy': uid});
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final leasesRepositoryProvider = Provider<LeasesRepository>(
    (ref) => LeasesRepositoryImpl(ref.watch(firestoreProvider)));

final myLeasesProvider = StreamProvider.autoDispose<List<Lease>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  final repo = ref.watch(leasesRepositoryProvider);
  return user.role.name == 'landlord'
      ? repo.watchForLandlord(user.uid)
      : repo.watchForTenant(user.uid);
});

final leaseProvider = StreamProvider.autoDispose.family<Lease?, String>(
    (ref, id) => ref.watch(leasesRepositoryProvider).watch(id));

final inspectionsProvider = StreamProvider.autoDispose
    .family<List<Inspection>, String>(
        (ref, id) => ref.watch(leasesRepositoryProvider).watchInspections(id));
