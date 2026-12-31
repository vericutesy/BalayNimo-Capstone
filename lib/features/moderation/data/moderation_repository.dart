import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/moderation/domain/moderation.dart';
import 'package:balaynimo/features/payments/data/payments_repository.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/features/reviews/data/reviews_repository.dart';
import 'package:balaynimo/features/reviews/domain/review.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class ModerationRepository {
  // ----- any signed-in user -----
  Future<void> submitReport({
    required String reporterId,
    required String reporterName,
    required ReportTarget type,
    required String targetId,
    required String targetTitle,
    required ReportReason reason,
    String details = '',
    String? leaseId,
  });

  // ----- admin -----
  Stream<List<Report>> watchOpenReports();
  Future<void> resolveReport(Report r,
      {required String adminId, required bool dismiss, String note = ''});

  Stream<List<FraudFlag>> watchOpenFlags();
  Future<void> resolveFlag(FraudFlag f,
      {required String adminId, required bool confirmed});

  Stream<List<Review>> watchOpenAppeals();
  Future<void> resolveAppeal(Review r,
      {required String adminId, required bool uphold});

  Stream<List<Payment>> watchRecentPayments({int limit = 100});
  Future<SystemStats> loadStats();
}

class ModerationMapper {
  const ModerationMapper._();

  static Report reportFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return Report(
      id: doc.id,
      reporterId: (d['reporterId'] as String?) ?? '',
      reporterName: (d['reporterName'] as String?) ?? '',
      targetType: ReportTarget.parse(d['targetType'] as String?),
      targetId: (d['targetId'] as String?) ?? '',
      targetTitle: (d['targetTitle'] as String?) ?? '',
      reason: ReportReason.parse(d['reason'] as String?),
      details: (d['details'] as String?) ?? '',
      status: ReportStatus.parse(d['status'] as String?),
      resolution: (d['resolution'] as String?) ?? '',
      leaseId: d['leaseId'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  static FraudFlag flagFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return FraudFlag(
      id: doc.id,
      targetType: ReportTarget.parse(d['targetType'] as String?),
      targetId: (d['targetId'] as String?) ?? '',
      title: (d['title'] as String?) ?? '',
      score: (d['score'] as num?)?.toInt() ?? 0,
      status: FlagStatus.parse(d['status'] as String?),
      signals: [
        for (final s in (d['signals'] as List?) ?? const [])
          FlagSignal(
            code: ((s as Map)['code'] as String?) ?? '',
            points: (s['points'] as num?)?.toInt() ?? 0,
            detail: (s['detail'] as String?) ?? '',
          ),
      ],
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  static Map<String, dynamic> auditEntry(
          String adminId, String action, String target) =>
      {
        'actorId': adminId,
        'action': action,
        'target': target,
        'at': FieldValue.serverTimestamp(),
      };
}

class ModerationRepositoryImpl implements ModerationRepository {
  ModerationRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  @override
  Future<void> submitReport({
    required String reporterId,
    required String reporterName,
    required ReportTarget type,
    required String targetId,
    required String targetTitle,
    required ReportReason reason,
    String details = '',
    String? leaseId,
  }) async {
    try {
      await _db
          .collection('reports')
          .doc(ReportRules.idFor(reporterId, type, targetId))
          .set({
        'reporterId': reporterId,
        'reporterName': reporterName,
        'targetType': type.key,
        'targetId': targetId,
        'targetTitle': targetTitle,
        'reason': reason.key,
        'details': details.trim(),
        'status': ReportStatus.open.key,
        if (leaseId != null) 'leaseId': leaseId,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Stream<List<Report>> watchOpenReports() => _db
      .collection('reports')
      .where('status', isEqualTo: ReportStatus.open.key)
      .limit(100)
      .snapshots()
      .map(
          (s) => ReportRules.queue(s.docs.map(ModerationMapper.reportFromDoc)));

  @override
  Future<void> resolveReport(Report r,
      {required String adminId,
      required bool dismiss,
      String note = ''}) async {
    try {
      final batch = _db.batch();
      batch.update(_db.collection('reports').doc(r.id), {
        'status':
            (dismiss ? ReportStatus.dismissed : ReportStatus.resolved).key,
        'resolution': note.trim(),
        'resolvedBy': adminId,
        'resolvedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(
        _db.collection('audit_logs').doc(),
        ModerationMapper.auditEntry(
            adminId,
            dismiss ? 'report_dismissed' : 'report_resolved',
            'reports/${r.id}'),
      );
      batch.set(_db.collection('notifications').doc(), {
        'userId': r.reporterId,
        'type': 'report',
        'title': dismiss ? 'Report dismissed' : 'Report resolved',
        'body': 'Your report about "${r.targetTitle}" has been reviewed.',
        'data': <String, String>{},
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Stream<List<FraudFlag>> watchOpenFlags() => _db
      .collection('fraud_flags')
      .where('status', isEqualTo: FlagStatus.open.key)
      .limit(100)
      .snapshots()
      .map((s) => FlagRules.queue(s.docs.map(ModerationMapper.flagFromDoc)));

  @override
  Future<void> resolveFlag(FraudFlag f,
      {required String adminId, required bool confirmed}) async {
    try {
      final batch = _db.batch();
      batch.update(_db.collection('fraud_flags').doc(f.id), {
        'status': (confirmed ? FlagStatus.confirmed : FlagStatus.cleared).key,
        'resolvedBy': adminId,
        'resolvedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(
        _db.collection('audit_logs').doc(),
        ModerationMapper.auditEntry(
            adminId,
            confirmed ? 'flag_confirmed' : 'flag_cleared',
            'fraud_flags/${f.id}'),
      );
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Stream<List<Review>> watchOpenAppeals() => _db
      .collection('reviews')
      .where('appeal.status', isEqualTo: AppealStatus.open.key)
      .limit(100)
      .snapshots()
      .map((s) => ReviewRules.sorted(s.docs.map(ReviewMapper.fromDoc)));

  @override
  Future<void> resolveAppeal(Review r,
      {required String adminId, required bool uphold}) async {
    try {
      final batch = _db.batch();
      // Upholding hides the review so it no longer counts towards the trust score.
      batch.update(_db.collection('reviews').doc(r.id), {
        'hidden': uphold,
        'appeal.status':
            (uphold ? AppealStatus.upheld : AppealStatus.dismissed).key,
        'appeal.resolvedBy': adminId,
        'appeal.resolvedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(
        _db.collection('audit_logs').doc(),
        ModerationMapper.auditEntry(adminId,
            uphold ? 'appeal_upheld' : 'appeal_dismissed', 'reviews/${r.id}'),
      );
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Stream<List<Payment>> watchRecentPayments({int limit = 100}) => _db
      .collection('payments')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(PaymentMapper.fromDoc).toList());

  @override
  Future<SystemStats> loadStats() async {
    try {
      Future<int> count(Query<Map<String, dynamic>> q) async =>
          (await q.count().get()).count ?? 0;
      final users = _db.collection('users');
      final props = _db.collection('properties');
      final cutoff =
          Timestamp.fromDate(DateTime.now().subtract(const Duration(days: 30)));
      final paid = _db
          .collection('payments')
          .where('status', isEqualTo: 'paid')
          .where('paidAt', isGreaterThanOrEqualTo: cutoff)
          .aggregate(sum('amountCentavos'));

      final results = await Future.wait<Object?>([
        count(users.where('role', isEqualTo: 'tenant')),
        count(users.where('role', isEqualTo: 'landlord')),
        count(users.where('verificationStatus', isEqualTo: 'pending')),
        count(users.where('accountStatus', isEqualTo: 'suspended')),
        count(props.where('status', isEqualTo: 'active')),
        count(props.where('status', isEqualTo: 'pending_review')),
        count(_db.collection('leases').where('status', isEqualTo: 'active')),
        count(_db.collection('reports').where('status', isEqualTo: 'open')),
        count(_db.collection('fraud_flags').where('status', isEqualTo: 'open')),
        count(_db
            .collection('reviews')
            .where('appeal.status', isEqualTo: 'open')),
        paid.get(),
      ]);
      final sumSnap = results[10]! as AggregateQuerySnapshot;
      return SystemStats(
        tenants: results[0]! as int,
        landlords: results[1]! as int,
        pendingVerifications: results[2]! as int,
        suspendedUsers: results[3]! as int,
        activeListings: results[4]! as int,
        pendingListings: results[5]! as int,
        activeLeases: results[6]! as int,
        openReports: results[7]! as int,
        openFlags: results[8]! as int,
        openAppeals: results[9]! as int,
        paidLast30DaysCentavos: (sumSnap.getSum('amountCentavos') ?? 0).round(),
      );
        } catch (e) {
      debugPrint('STATS ERROR: $e');
      rethrow;
    }
  }
}

final moderationRepositoryProvider = Provider<ModerationRepository>(
    (ref) => ModerationRepositoryImpl(ref.watch(firestoreProvider)));

final openReportsProvider = StreamProvider.autoDispose<List<Report>>(
    (ref) => ref.watch(moderationRepositoryProvider).watchOpenReports());

final openFlagsProvider = StreamProvider.autoDispose<List<FraudFlag>>(
    (ref) => ref.watch(moderationRepositoryProvider).watchOpenFlags());

final openAppealsProvider = StreamProvider.autoDispose<List<Review>>(
    (ref) => ref.watch(moderationRepositoryProvider).watchOpenAppeals());

final recentPaymentsProvider = StreamProvider.autoDispose<List<Payment>>(
    (ref) => ref.watch(moderationRepositoryProvider).watchRecentPayments());

final systemStatsProvider = FutureProvider.autoDispose<SystemStats>(
    (ref) => ref.watch(moderationRepositoryProvider).loadStats());
