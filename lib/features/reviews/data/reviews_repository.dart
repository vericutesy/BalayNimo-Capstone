import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/reviews/domain/review.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class ReviewsRepository {
  /// One side's review of a lease (document id is `leaseId_reviewerId`).
  Stream<Review?> watchOne(String leaseId, String reviewerId);

  /// Visible reviews written about a landlord (public).
  Stream<List<Review>> watchForLandlord(String landlordId);

  /// Every review written about me (including hidden / appealed ones).
  Stream<List<Review>> watchAboutMe(String uid);

  Future<void> submit(
    Lease lease, {
    required String reviewerId,
    required String reviewerName,
    required int rating,
    required String comment,
  });

  Future<void> appeal(Review review, {required String reason});
}

class ReviewMapper {
  const ReviewMapper._();

  static Review fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final a = (d['appeal'] as Map?)?.cast<String, dynamic>();
    return Review(
      id: doc.id,
      leaseId: (d['leaseId'] as String?) ?? '',
      propertyId: (d['propertyId'] as String?) ?? '',
      propertyTitle: (d['propertyTitle'] as String?) ?? '',
      reviewerId: (d['reviewerId'] as String?) ?? '',
      reviewerName: (d['reviewerName'] as String?) ?? '',
      revieweeId: (d['revieweeId'] as String?) ?? '',
      revieweeRole: ReviewTarget.parse(d['revieweeRole'] as String?),
      rating: (d['rating'] as num?)?.toInt() ?? 0,
      comment: (d['comment'] as String?) ?? '',
      hidden: d['hidden'] == true,
      appeal: a == null
          ? null
          : ReviewAppeal(
              status: AppealStatus.parse(a['status'] as String?),
              reason: (a['reason'] as String?) ?? '',
              at: (a['at'] as Timestamp?)?.toDate(),
            ),
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  static Map<String, dynamic> toCreateMap(
    Lease lease, {
    required String reviewerId,
    required String reviewerName,
    required int rating,
    required String comment,
  }) =>
      {
        'leaseId': lease.id,
        'propertyId': lease.propertyId,
        'propertyTitle': lease.propertyTitle,
        'reviewerId': reviewerId,
        'reviewerName': reviewerName,
        'revieweeId': ReviewRules.revieweeFor(lease, reviewerId),
        'revieweeRole': ReviewRules.targetFor(lease, reviewerId).key,
        'rating': rating,
        'comment': comment.trim(),
        'hidden': false,
        'appeal': null,
        'createdAt': FieldValue.serverTimestamp(),
      };
}

class ReviewsRepositoryImpl implements ReviewsRepository {
  ReviewsRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('reviews');

  @override
  Stream<Review?> watchOne(String leaseId, String reviewerId) => _col
      .doc(ReviewRules.idFor(leaseId, reviewerId))
      .snapshots()
      .map((s) => s.exists ? ReviewMapper.fromDoc(s) : null);

  @override
  Stream<List<Review>> watchForLandlord(String landlordId) => _col
      // These three filters let the security rules prove the query only returns public reviews.
      .where('revieweeId', isEqualTo: landlordId)
      .where('revieweeRole', isEqualTo: ReviewTarget.landlord.key)
      .where('hidden', isEqualTo: false)
      .snapshots()
      .map((s) => ReviewRules.sorted(s.docs.map(ReviewMapper.fromDoc)));

  @override
  Stream<List<Review>> watchAboutMe(String uid) => _col
      .where('revieweeId', isEqualTo: uid)
      .snapshots()
      .map((s) => ReviewRules.sorted(s.docs.map(ReviewMapper.fromDoc)));

  @override
  Future<void> submit(
    Lease lease, {
    required String reviewerId,
    required String reviewerName,
    required int rating,
    required String comment,
  }) async {
    try {
      // create() semantics via the rules: the deterministic id allows one review per person per lease.
      await _col
          .doc(ReviewRules.idFor(lease.id, reviewerId))
          .set(ReviewMapper.toCreateMap(
            lease,
            reviewerId: reviewerId,
            reviewerName: reviewerName,
            rating: rating,
            comment: comment,
          ));
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> appeal(Review review, {required String reason}) async {
    try {
      await _col.doc(review.id).update({
        'appeal': {
          'status': AppealStatus.open.key,
          'reason': reason.trim(),
          'at': FieldValue.serverTimestamp(),
        },
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final reviewsRepositoryProvider = Provider<ReviewsRepository>(
    (ref) => ReviewsRepositoryImpl(ref.watch(firestoreProvider)));

/// A person's review of a lease (null if none yet).
final leaseReviewProvider = StreamProvider.autoDispose
    .family<Review?, ({String leaseId, String reviewerId})>((ref, k) {
  return ref.watch(reviewsRepositoryProvider).watchOne(k.leaseId, k.reviewerId);
});

final landlordReviewsProvider =
    StreamProvider.autoDispose.family<List<Review>, String>((ref, landlordId) {
  return ref.watch(reviewsRepositoryProvider).watchForLandlord(landlordId);
});

final reviewsAboutMeProvider = StreamProvider.autoDispose<List<Review>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.watch(reviewsRepositoryProvider).watchAboutMe(user.uid);
});
