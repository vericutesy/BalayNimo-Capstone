import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/property/data/property_repository_impl.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/domain/repositories/property_repository.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final propertyRepositoryProvider = Provider<PropertyRepository>((ref) {
  return PropertyRepositoryImpl(
    ref.watch(firestoreProvider),
    ref.watch(firebaseStorageProvider),
  );
});

final myListingsProvider = StreamProvider.autoDispose<List<Property>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.watch(propertyRepositoryProvider).watchMyListings(user.uid);
});

final propertyProvider =
    StreamProvider.autoDispose.family<Property?, String>((ref, id) {
  return ref.watch(propertyRepositoryProvider).watchProperty(id);
});

final pendingListingsProvider =
    StreamProvider.autoDispose<List<Property>>((ref) {
  return ref.watch(propertyRepositoryProvider).watchPendingReview();
});

final activeListingsProvider =
    StreamProvider.autoDispose<List<Property>>((ref) {
  return ref.watch(propertyRepositoryProvider).watchActiveListings();
});
