import 'package:balaynimo/features/property/domain/entities/property.dart';

class Favorite {
  const Favorite({
    required this.propertyId,
    required this.title,
    required this.priceCentavos,
    this.coverUrl,
    this.city = '',
    this.createdAt,
  });
  final String propertyId;
  final String title;
  final int priceCentavos;
  final String? coverUrl;
  final String city;
  final DateTime? createdAt;
}

abstract class FavoritesRepository {
  /// Deterministic id so toggling is idempotent: `{uid}_{propertyId}`.
  static String docId(String uid, String propertyId) => '${uid}_$propertyId';

  Stream<List<Favorite>> watchFavorites(String uid);

  /// Adds the property to favorites, or removes it when [isFavorite] is true.
  Future<void> toggle(String uid, Property property,
      {required bool isFavorite});

  Future<void> remove(String uid, String propertyId);
}
