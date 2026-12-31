import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/auth/domain/auth_repository.dart';
import 'package:balaynimo/shared/domain/app_user.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl(this._auth, this._db);
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  @override
  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth.signInWithEmailAndPassword(
          email: email.trim(), password: password);
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    required String phoneNumber,
    required UserRole role,
  }) async {
    if (role == UserRole.admin) {
      throw const Failure('Admin accounts cannot be self-registered.');
    }
    UserCredential? cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(
          email: email.trim(), password: password);
      final user = cred.user!;
      await user.updateDisplayName(displayName.trim());
      await _db.collection('users').doc(user.uid).set({
        'role': role.name,
        'email': email.trim().toLowerCase(),
        'displayName': displayName.trim(),
        'phoneNumber': phoneNumber,
        'verificationStatus': VerificationStatus.unverified.name,
        'accountStatus': AccountStatus.active.name,
        'address': {'city': '', 'barangay': ''},
        'emergencyContact': const EmergencyContact().toMap(),
        'fcmTokens': <String>[],
        'settings': {'predictiveMaintenanceEnabled': false},
        'termsAcceptedAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // Roll back the orphaned auth account so the email can be reused.
      try {
        await cred?.user?.delete();
      } catch (_) {}
      throw Failure.from(e);
    }
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
