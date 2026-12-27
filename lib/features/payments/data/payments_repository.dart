import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class PaymentsRepository {
  Stream<List<Payment>> watchForLease(String leaseId,
      {required String uid, required bool asLandlord});
  Stream<List<Payment>> watchForUser(String uid, {required bool asLandlord});

  /// Asks the server for a PayMongo (GCash / Maya, test mode) checkout link.
  Future<Uri> startCheckout({
    required String leaseId,
    required PaymentType type,
    String? period,
  });
}

class PaymentMapper {
  const PaymentMapper._();

  static Payment fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    DateTime? ts(String k) => (d[k] as Timestamp?)?.toDate();
    return Payment(
      id: doc.id,
      leaseId: (d['leaseId'] as String?) ?? '',
      propertyTitle: (d['propertyTitle'] as String?) ?? '',
      tenantId: (d['tenantId'] as String?) ?? '',
      tenantName: (d['tenantName'] as String?) ?? '',
      landlordId: (d['landlordId'] as String?) ?? '',
      landlordName: (d['landlordName'] as String?) ?? '',
      type: PaymentType.parse(d['type'] as String?),
      period: d['period'] as String?,
      amountCentavos: (d['amountCentavos'] as num?)?.toInt() ?? 0,
      lateFeeCentavos: (d['lateFeeCentavos'] as num?)?.toInt() ?? 0,
      status: PaymentStatus.parse(d['status'] as String?),
      method: d['method'] as String?,
      receiptNo: d['receiptNo'] as String?,
      paidAt: ts('paidAt'),
      createdAt: ts('createdAt'),
    );
  }
}

class PaymentsRepositoryImpl implements PaymentsRepository {
  PaymentsRepositoryImpl(this._db, this._functions);
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('payments');

  @override
  Stream<List<Payment>> watchForLease(String leaseId,
          {required String uid, required bool asLandlord}) =>
      _col
          .where('leaseId', isEqualTo: leaseId)
          .where(asLandlord ? 'landlordId' : 'tenantId', isEqualTo: uid)
          .snapshots()
          .map((s) => s.docs.map(PaymentMapper.fromDoc).toList());

  @override
  Stream<List<Payment>> watchForUser(String uid, {required bool asLandlord}) =>
      _col
          .where(asLandlord ? 'landlordId' : 'tenantId', isEqualTo: uid)
          .orderBy('createdAt', descending: true)
          .limit(200)
          .snapshots()
          .map((s) => s.docs.map(PaymentMapper.fromDoc).toList());

  @override
  Future<Uri> startCheckout({
    required String leaseId,
    required PaymentType type,
    String? period,
  }) async {
    try {
      final res = await _functions
          .httpsCallable('createCheckout')
          .call<Map<dynamic, dynamic>>({
        'leaseId': leaseId,
        'type': type.key,
        if (period != null) 'period': period,
      });
      final url = res.data['checkoutUrl'] as String?;
      final uri = url == null ? null : Uri.tryParse(url);
      if (uri == null || !uri.hasScheme) {
        throw const Failure('The payment link was invalid. Try again.');
      }
      return uri;
    } on FirebaseFunctionsException catch (e) {
      throw Failure(e.message ?? 'Could not start the payment.');
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final paymentsRepositoryProvider =
    Provider<PaymentsRepository>((ref) => PaymentsRepositoryImpl(
          ref.watch(firestoreProvider),
          FirebaseFunctions.instanceFor(region: 'asia-southeast1'),
        ));

/// Payments of one lease for the signed-in party.
final leasePaymentsProvider =
    StreamProvider.autoDispose.family<List<Payment>, String>((ref, leaseId) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.watch(paymentsRepositoryProvider).watchForLease(leaseId,
      uid: user.uid, asLandlord: user.role.name == 'landlord');
});

/// All payments the signed-in user made or received (history / reports).
final myPaymentsProvider = StreamProvider.autoDispose<List<Payment>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref
      .watch(paymentsRepositoryProvider)
      .watchForUser(user.uid, asLandlord: user.role.name == 'landlord');
});
