import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class KycDocument {
  const KycDocument(
      {required this.docType, required this.url, this.idType, this.idInfo});
  final String docType;
  final String url;
  final String? idType;
  final Map<String, dynamic>? idInfo;
}

abstract class AdminRepository {
  Stream<List<AppUser>> watchPendingVerifications();
  Stream<List<AppUser>> watchUsers();
  Future<List<KycDocument>> loadDocuments(String uid);
  Future<void> reviewVerification({
    required String uid,
    required String adminUid,
    required bool approve,
    String? reason,
  });
  Future<void> setAccountStatus(String uid, AccountStatus status);
}

class AdminRepositoryImpl implements AdminRepository {
  AdminRepositoryImpl(this._db, FirebaseStorage watch);
  final FirebaseFirestore _db;

  @override
  Stream<List<AppUser>> watchPendingVerifications() => _db
      .collection('users')
      .where('verificationStatus', isEqualTo: VerificationStatus.pending.name)
      .orderBy('createdAt')
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromDoc).toList());

  @override
  Stream<List<AppUser>> watchUsers() => _db
      .collection('users')
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromDoc).toList());

  @override
  Future<List<KycDocument>> loadDocuments(String uid) async {
    try {
      final snap = await _db
          .collection('documents')
          .where('ownerId', isEqualTo: uid)
          .where('relatedType', isEqualTo: 'user')
          .get();
      return await Future.wait(snap.docs.map((d) async {
        final data = d.data();
        final url = await Supabase.instance.client.storage
            .from('verification-docs')
            .createSignedUrl(data['storagePath'] as String, 3600);
        return KycDocument(
          docType: data['docType'] as String,
          url: url,
          idType: data['idType'] as String?,
          idInfo: data['idInfo'] as Map<String, dynamic>?,
        );
      }));
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> reviewVerification({
    required String uid,
    required String adminUid,
    required bool approve,
    String? reason,
  }) async {
    try {
      final docs = await _db
          .collection('documents')
          .where('ownerId', isEqualTo: uid)
          .where('relatedType', isEqualTo: 'user')
          .get();
      final batch = _db.batch();
      final status = approve ? 'approved' : 'rejected';
      for (final d in docs.docs) {
        batch.update(d.reference, {
          'verification': {
            'status': status,
            'reviewedBy': adminUid,
            'reviewedAt': FieldValue.serverTimestamp(),
            if (!approve) 'reason': reason,
          },
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      batch.update(_db.collection('users').doc(uid), {
        'verificationReviewedAt': FieldValue.serverTimestamp(),
        'verificationStatus': (approve
                ? VerificationStatus.verified
                : VerificationStatus.rejected)
            .name,
        if (!approve) 'verificationRejectReason': reason,
        if (approve) 'verificationRejectReason': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('audit_logs').doc(), {
        'actorId': adminUid,
        'action': approve ? 'verification_approved' : 'verification_rejected',
        'target': 'users/$uid',
        if (!approve) 'reason': reason,
        'at': FieldValue.serverTimestamp(),
      });
            batch.set(_db.collection('notifications').doc(), {
        'userId': uid,
        'type': 'verification',
        'title': approve ? 'Verification approved' : 'Verification rejected',
        'body': approve
            ? 'Your identity has been verified.'
            : 'Reason: $reason. You may submit again.',
        'data': {'route': '/verification'},
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> setAccountStatus(String uid, AccountStatus status) async {
    try {
            final batch = _db.batch();
      batch.update(_db.collection('users').doc(uid), {
        'accountStatus': status.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('audit_logs').doc(), {
        'actorId': FirebaseAuth.instance.currentUser?.uid,
        'action': 'account_${status.name}',
        'target': 'users/$uid',
        'at': FieldValue.serverTimestamp(),
      });
      batch.set(_db.collection('notifications').doc(), {
        'userId': uid,
        'type': 'account',
        'title': 'Account update',
        'body': 'Your account is now ${status.name}.',
        'data': <String, String>{},
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepositoryImpl(
    ref.watch(firestoreProvider),
    ref.watch(firebaseStorageProvider),
  );
});

final pendingVerificationsProvider = StreamProvider.autoDispose<List<AppUser>>(
    (ref) => ref.watch(adminRepositoryProvider).watchPendingVerifications());

final allUsersProvider = StreamProvider.autoDispose<List<AppUser>>(
    (ref) => ref.watch(adminRepositoryProvider).watchUsers());
