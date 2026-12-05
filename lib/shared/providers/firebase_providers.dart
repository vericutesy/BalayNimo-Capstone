import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/shared/domain/app_user.dart';

final firebaseAuthProvider =
    Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);
final firestoreProvider =
    Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);
final firebaseStorageProvider =
    Provider<FirebaseStorage>((ref) => FirebaseStorage.instance);

/// Emits the signed-in user's profile document, or null when signed out.
/// Re-emits live when the document changes (e.g. admin approves verification).
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final auth = ref.watch(firebaseAuthProvider);
  final db = ref.watch(firestoreProvider);
  return auth.authStateChanges().asyncExpand((fbUser) {
    if (fbUser == null) return Stream<AppUser?>.value(null);
    return db.collection('users').doc(fbUser.uid).snapshots().map(
          (snap) => snap.exists ? AppUser.fromDoc(snap) : null,
        );
  });
});
