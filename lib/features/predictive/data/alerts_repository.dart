import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/predictive/domain/maintenance_alert.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class AlertsRepository {
  Stream<List<MaintenanceAlert>> watchForLandlord(String uid);
  Future<void> setStatus(String id, AlertStatus status);
}

class AlertMapper {
  const AlertMapper._();

  static MaintenanceAlert fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final score = (d['riskScore'] as num?)?.toInt() ?? 0;
    return MaintenanceAlert(
      id: doc.id,
      propertyId: (d['propertyId'] as String?) ?? '',
      propertyTitle: (d['propertyTitle'] as String?) ?? '',
      category: (d['category'] as String?) ?? 'other',
      riskScore: score,
      level: d['level'] == null
          ? RiskLevel.forScore(score)
          : RiskLevel.parse(d['level'] as String?),
      reasons: ((d['reasons'] as List?) ?? const []).cast<String>(),
      suggestedAction: (d['suggestedAction'] as String?) ?? '',
      status: AlertStatus.parse(d['status'] as String?),
      predictedNext: (d['predictedNext'] as Timestamp?)?.toDate(),
      requestsLast12Months: (d['requestsLast12Months'] as num?)?.toInt() ?? 0,
      generatedAt: (d['generatedAt'] as Timestamp?)?.toDate(),
    );
  }
}

class AlertsRepositoryImpl implements AlertsRepository {
  AlertsRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  @override
  Stream<List<MaintenanceAlert>> watchForLandlord(String uid) => _db
      .collection('maintenance_alerts')
      .where('landlordId', isEqualTo: uid)
      .snapshots()
      .map((s) => AlertRules.sorted(s.docs.map(AlertMapper.fromDoc)));

  @override
  Future<void> setStatus(String id, AlertStatus status) async {
    try {
      await _db.collection('maintenance_alerts').doc(id).update({
        'status': status.key,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final alertsRepositoryProvider = Provider<AlertsRepository>(
    (ref) => AlertsRepositoryImpl(ref.watch(firestoreProvider)));

final myAlertsProvider =
    StreamProvider.autoDispose<List<MaintenanceAlert>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.watch(alertsRepositoryProvider).watchForLandlord(user.uid);
});
