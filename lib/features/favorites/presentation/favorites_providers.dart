import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/favorites/data/favorites_repository_impl.dart';
import 'package:balaynimo/features/favorites/domain/favorites_repository.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final favoritesRepositoryProvider = Provider<FavoritesRepository>(
    (ref) => FavoritesRepositoryImpl(ref.watch(firestoreProvider)));

final favoritesProvider = StreamProvider.autoDispose<List<Favorite>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.watch(favoritesRepositoryProvider).watchFavorites(user.uid);
});

/// Property ids the current user has favorited (for heart icons).
final favoriteIdsProvider = Provider.autoDispose<Set<String>>((ref) {
  final list = ref.watch(favoritesProvider).valueOrNull ?? const [];
  return {for (final f in list) f.propertyId};
});
