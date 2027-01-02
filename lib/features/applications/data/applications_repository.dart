import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class ApplicationsRepository {
  Stream<List<RentalApplication>> watchForTenant(String uid);
  Stream<List<RentalApplication>> watchForLandlord(String uid);
  Stream<RentalApplication?> watch(String id);

  /// Creates the application, or re-submits a withdrawn one.
  Future<void> apply(RentalApplication a);
  Future<void> withdraw(String id);
  Future<void> setStatus(String id, ApplicationStatus status,
      {String? rejectReason});
  Future<void> proposeVisit(String id, DateTime at, {required String by});
  Future<void> cancelVisit(String id, {required String by});
  Future<void> respondToVisit(String id, {required bool accept});
  Future<void> completeVisit(String id);
}

class ApplicationMapper {
  const ApplicationMapper._();

  static Map<String, dynamic> toCreateMap(RentalApplication a) => {
        'propertyId': a.propertyId,
        'propertyTitle': a.propertyTitle,
        'landlordId': a.landlordId,
        'landlordName': a.landlordName,
        'tenantId': a.tenantId,
        'tenantName': a.tenantName,
        'rentCentavos': a.rentCentavos,
        'moveInDate': Timestamp.fromDate(a.moveInDate),
        'leaseMonths': a.leaseMonths,
        'occupants': a.occupants,
        'message': a.message,
        'status': ApplicationStatus.submitted.key,
        'visitStatus': VisitStatus.none.key,
        'tenantVerified': a.tenantVerified,
        'match': a.match.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  /// Fields a tenant may rewrite when re-submitting a withdrawn application.
  static Map<String, dynamic> toReapplyMap(RentalApplication a) => {
        'moveInDate': Timestamp.fromDate(a.moveInDate),
        'leaseMonths': a.leaseMonths,
        'occupants': a.occupants,
        'message': a.message,
        'status': ApplicationStatus.submitted.key,
        'visitStatus': VisitStatus.none.key,
        'visitAt': null,
        'match': a.match.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

  static RentalApplication fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    DateTime? ts(String k) => (d[k] as Timestamp?)?.toDate();
    return RentalApplication(
      id: doc.id,
      propertyId: (d['propertyId'] as String?) ?? '',
      propertyTitle: (d['propertyTitle'] as String?) ?? '',
      landlordId: (d['landlordId'] as String?) ?? '',
      landlordName: (d['landlordName'] as String?) ?? '',
      tenantId: (d['tenantId'] as String?) ?? '',
      tenantName: (d['tenantName'] as String?) ?? '',
      rentCentavos: (d['rentCentavos'] as num?)?.toInt() ?? 0,
      moveInDate: ts('moveInDate') ?? DateTime.now(),
      leaseMonths: (d['leaseMonths'] as num?)?.toInt() ?? 12,
      occupants: (d['occupants'] as num?)?.toInt() ?? 1,
      message: (d['message'] as String?) ?? '',
      status: ApplicationStatus.parse(d['status'] as String?),
      rejectReason: d['rejectReason'] as String?,
      visitAt: ts('visitAt'),
      visitStatus: VisitStatus.parse(d['visitStatus'] as String?),
      visitBy: d['visitBy'] as String?,
      tenantVerified: (d['tenantVerified'] as bool?) ?? false,
      match:
          MatchSnapshot.fromMap((d['match'] as Map?)?.cast<String, dynamic>()),
      createdAt: ts('createdAt'),
      updatedAt: ts('updatedAt'),
    );
  }
}

class ApplicationsRepositoryImpl implements ApplicationsRepository {
  ApplicationsRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('applications');

  Stream<List<RentalApplication>> _list(String field, String uid) => _col
      .where(field, isEqualTo: uid)
      .orderBy('updatedAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(ApplicationMapper.fromDoc).toList());

  @override
  Stream<List<RentalApplication>> watchForTenant(String uid) =>
      _list('tenantId', uid);

  @override
  Stream<List<RentalApplication>> watchForLandlord(String uid) =>
      _list('landlordId', uid);

  @override
  Stream<RentalApplication?> watch(String id) => _col
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? ApplicationMapper.fromDoc(s) : null);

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
  Future<void> apply(RentalApplication a) async {
    try {
      final ref = _col.doc(a.id);
      final existing = await ref.get();
      if (existing.exists) {
        final status =
            ApplicationStatus.parse(existing.data()?['status'] as String?);
        if (!ApplicationRules.tenantCanReapply(status)) {
          throw const Failure('You already applied for this home.');
        }
        await ref.update(ApplicationMapper.toReapplyMap(a));
      } else {
        await ref.set(ApplicationMapper.toCreateMap(a));
      }
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> withdraw(String id) =>
      _update(id, {'status': ApplicationStatus.withdrawn.key});

  @override
  Future<void> setStatus(String id, ApplicationStatus status,
          {String? rejectReason}) =>
      _update(id, {
        'status': status.key,
        if (rejectReason != null) 'rejectReason': rejectReason,
      });

  @override
  Future<void> proposeVisit(String id, DateTime at, {required String by}) =>
      _update(id, {
        'visitAt': Timestamp.fromDate(at),
        'visitStatus': VisitStatus.proposed.key,
        'visitBy': by,
      });

  @override
  Future<void> cancelVisit(String id, {required String by}) => _update(id, {
        'visitStatus': VisitStatus.cancelled.key,
        'visitBy': by,
      });

  @override
  Future<void> respondToVisit(String id, {required bool accept}) =>
      _update(id, {
        'visitStatus':
            (accept ? VisitStatus.confirmed : VisitStatus.declined).key,
      });

  @override
  Future<void> completeVisit(String id) =>
      _update(id, {'visitStatus': VisitStatus.completed.key});
}

final applicationsRepositoryProvider = Provider<ApplicationsRepository>(
    (ref) => ApplicationsRepositoryImpl(ref.watch(firestoreProvider)));

final myApplicationsProvider =
    StreamProvider.autoDispose<List<RentalApplication>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  final repo = ref.watch(applicationsRepositoryProvider);
  return user.role.name == 'landlord'
      ? repo.watchForLandlord(user.uid)
      : repo.watchForTenant(user.uid);
});

final applicationProvider = StreamProvider.autoDispose
    .family<RentalApplication?, String>(
        (ref, id) => ref.watch(applicationsRepositoryProvider).watch(id));