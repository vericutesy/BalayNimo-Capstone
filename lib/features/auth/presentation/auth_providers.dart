import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/auth/data/auth_repository_impl.dart';
import 'package:balaynimo/features/auth/domain/auth_repository.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    ref.watch(firebaseAuthProvider),
    ref.watch(firestoreProvider),
  );
});
