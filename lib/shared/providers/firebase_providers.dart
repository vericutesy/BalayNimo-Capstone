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

final _authStateProvider = StreamProvider<User?>(
    (ref) => ref.watch(firebaseAuthProvider).authStateChanges());

/// Emits the signed-in user's profile document, or null when signed out.
final currentUserProvider = StreamProvider<AppUser?>((ref) {
  final auth = ref.watch(_authStateProvider);
  final db = ref.watch(firestoreProvider);
  if (auth.isLoading) return const Stream.empty();
  final fbUser = auth.valueOrNull;
  if (fbUser == null) return Stream.value(null);
  return db.collection('users').doc(fbUser.uid).snapshots().map(
        (snap) => snap.exists ? AppUser.fromDoc(snap) : null,
      );
});
