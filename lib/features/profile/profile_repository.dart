import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class ProfileRepository {
  Future<void> updateProfile({
    required String uid,
    required String displayName,
    required String phoneNumber,
    required String city,
    required String barangay,
    required EmergencyContact emergencyContact,
  });
}

class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  @override
  Future<void> updateProfile({
    required String uid,
    required String displayName,
    required String phoneNumber,
    required String city,
    required String barangay,
    required EmergencyContact emergencyContact,
  }) async {
    try {
      await _db.collection('users').doc(uid).update({
        'displayName': displayName.trim(),
        'phoneNumber': phoneNumber,
        'address': {'city': city.trim(), 'barangay': barangay.trim()},
        'emergencyContact': emergencyContact.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>(
    (ref) => ProfileRepositoryImpl(ref.watch(firestoreProvider)));
