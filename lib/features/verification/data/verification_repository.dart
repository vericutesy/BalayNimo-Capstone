import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, FileOptions;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

enum KycDocType {
  governmentId('government_id'),
  governmentIdBack('government_id_back'),
  selfie('selfie'),
  ownershipProof('business_permit');

  const KycDocType(this.key);
  final String key;
}

/// Document types required per role.
List<KycDocType> requiredDocsFor(UserRole role) => [
      KycDocType.governmentId,
      KycDocType.governmentIdBack,
      KycDocType.selfie,
      if (role == UserRole.landlord) KycDocType.ownershipProof,
    ];

abstract class VerificationRepository {
  /// Uploads each document (JPEG bytes) and moves the user to `pending`.
  Future<void> submit({
    required String uid,
    required String idType,
    required Map<String, String> idInfo,
    required Map<KycDocType, Uint8List> files,
  });
}

class VerificationRepositoryImpl implements VerificationRepository {
  VerificationRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  @override
  Future<void> submit({
    required String uid,
    required String idType,
    required Map<String, String> idInfo,
    required Map<KycDocType, Uint8List> files,
  }) async {
    try {
      final batch = _db.batch();
      for (final entry in files.entries) {
        final path = 'kyc/$uid/${entry.key.key}.jpg';
        await Supabase.instance.client.storage
            .from('verification-docs')
            .uploadBinary(path, entry.value,
                fileOptions:
                    const FileOptions(contentType: 'image/jpeg', upsert: true));
        batch.set(_db.collection('documents').doc('${uid}_${entry.key.key}'), {
          'ownerId': uid,
          'relatedType': 'user',
          'relatedId': uid,
          'docType': entry.key.key,
          if (entry.key == KycDocType.governmentId ||
              entry.key == KycDocType.governmentIdBack)
            'idType': idType,
          if (entry.key == KycDocType.governmentId) 'idInfo': idInfo,
          'storageBucket': 'verification-docs',
          'storagePath': path,
          'mimeType': 'image/jpeg',
          'sizeBytes': entry.value.length,
          'verification': {'status': 'pending'},
          'visibleTo': [uid],
          'consentAt': FieldValue.serverTimestamp(),
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      batch.update(_db.collection('users').doc(uid), {
        'verificationStatus': VerificationStatus.pending.name,
        'verificationRejectReason': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final verificationRepositoryProvider = Provider<VerificationRepository>((ref) {
  return VerificationRepositoryImpl(ref.watch(firestoreProvider));
});
