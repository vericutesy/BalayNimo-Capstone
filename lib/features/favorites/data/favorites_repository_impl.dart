import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/favorites/domain/favorites_repository.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

class FavoritesRepositoryImpl implements FavoritesRepository {
  FavoritesRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('favorites');

  @override
  Stream<List<Favorite>> watchFavorites(String uid) => _col
      .where('userId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) {
            final m = d.data();
            final snap =
                (m['propertySnapshot'] as Map?)?.cast<String, dynamic>() ??
                    const {};
            return Favorite(
              propertyId: (m['propertyId'] as String?) ?? '',
              title: (snap['title'] as String?) ?? '',
              priceCentavos: (snap['priceCentavos'] as num?)?.toInt() ?? 0,
              coverUrl: snap['cover'] as String?,
              city: (snap['city'] as String?) ?? '',
              createdAt: (m['createdAt'] as Timestamp?)?.toDate(),
            );
          }).toList());

  @override
  Future<void> toggle(String uid, Property property,
      {required bool isFavorite}) async {
    if (isFavorite) return remove(uid, property.id);
    try {
      await _col.doc(FavoritesRepository.docId(uid, property.id)).set({
        'userId': uid,
        'propertyId': property.id,
        'propertySnapshot': {
          'title': property.title,
          'priceCentavos': property.priceCentavos,
          'cover': property.coverImageUrl,
          'city': property.address.city,
        },
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> remove(String uid, String propertyId) async {
    try {
      await _col.doc(FavoritesRepository.docId(uid, propertyId)).delete();
    } catch (e) {
      throw Failure.from(e);
    }
  }
}
