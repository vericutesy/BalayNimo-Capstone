/// Pure-Dart review entities and rules (no Firebase imports).
/// Mirrored by the `reviews` block in firestore.rules.
library;

import 'package:balaynimo/features/leases/domain/lease.dart';

enum ReviewTarget {
  landlord('landlord'),
  tenant('tenant');

  const ReviewTarget(this.key);
  final String key;

  static ReviewTarget parse(String? v) =>
      v == 'tenant' ? ReviewTarget.tenant : ReviewTarget.landlord;
}

enum AppealStatus {
  open('open', 'Under review'),
  upheld('upheld', 'Appeal upheld'),
  dismissed('dismissed', 'Appeal dismissed');

  const AppealStatus(this.key, this.label);
  final String key;
  final String label;

  static AppealStatus parse(String? v) => AppealStatus.values
      .firstWhere((e) => e.key == v, orElse: () => AppealStatus.open);
}

class ReviewAppeal {
  const ReviewAppeal({required this.status, required this.reason, this.at});
  final AppealStatus status;
  final String reason;
  final DateTime? at;
}

class Review {
  const Review({
    required this.id,
    required this.leaseId,
    required this.propertyId,
    required this.propertyTitle,
    required this.reviewerId,
    required this.reviewerName,
    required this.revieweeId,
    required this.revieweeRole,
    required this.rating,
    this.comment = '',
    this.hidden = false,
    this.appeal,
    this.createdAt,
  });

  final String id;
  final String leaseId;
  final String propertyId;
  final String propertyTitle;
  final String reviewerId;
  final String reviewerName;
  final String revieweeId;

  /// Role of the person being reviewed.
  final ReviewTarget revieweeRole;

  /// 1..5 stars.
  final int rating;
  final String comment;

  /// Set by an admin after an upheld appeal; hidden reviews do not count.
  final bool hidden;
  final ReviewAppeal? appeal;
  final DateTime? createdAt;
}

class ReviewSummary {
  const ReviewSummary(
      {required this.count, required this.average, required this.distribution});
  final int count;

  /// Plain average of visible reviews; 0 when there are none.
  final double average;

  /// Index 0 = one star ... index 4 = five stars.
  final List<int> distribution;
}

class ReviewRules {
  const ReviewRules._();

  static const minRating = 1;
  static const maxRating = 5;
  static const maxCommentLength = 1000;
  static const minAppealLength = 10;
  static const maxAppealLength = 500;

  /// A live lease must be at least this old before either side can review it.
  static const liveLeaseMinDays = 30;

  static String idFor(String leaseId, String reviewerId) =>
      '${leaseId}_$reviewerId';

  static ReviewTarget targetFor(Lease lease, String uid) =>
      uid == lease.tenantId ? ReviewTarget.landlord : ReviewTarget.tenant;

  static String revieweeFor(Lease lease, String uid) =>
      uid == lease.tenantId ? lease.landlordId : lease.tenantId;

  /// Either side of a signed lease may review once it ended, or once it has run
  /// for [liveLeaseMinDays]. One review per person per lease.
  static bool canReview(Lease lease, String uid, DateTime now,
      {required bool alreadyReviewed}) {
    if (alreadyReviewed) return false;
    if (uid != lease.tenantId && uid != lease.landlordId) return false;
    final s = lease.status;
    if (s == LeaseStatus.terminated || s == LeaseStatus.expired) return true;
    if (!s.isLive) return false;
    if (!lease.endDate.isAfter(now)) return true; // ran its full term
    return !now
        .isBefore(lease.startDate.add(const Duration(days: liveLeaseMinDays)));
  }

  static String? validateRating(int? rating) {
    if (rating == null || rating < minRating || rating > maxRating) {
      return 'Choose a rating from 1 to 5 stars.';
    }
    return null;
  }

  static String? validateComment(String text) =>
      text.trim().length > maxCommentLength
          ? 'Keep it under $maxCommentLength characters.'
          : null;

  static String? validateAppeal(String text) {
    final t = text.trim();
    if (t.length < minAppealLength) {
      return 'Explain the problem in at least $minAppealLength characters.';
    }
    if (t.length > maxAppealLength) {
      return 'Keep it under $maxAppealLength characters.';
    }
    return null;
  }

  /// The reviewee may appeal once, unless the review is already hidden.
  static bool canAppeal(Review r, String uid) =>
      r.revieweeId == uid && r.appeal == null && !r.hidden;

  static List<Review> visible(Iterable<Review> reviews) =>
      reviews.where((r) => !r.hidden).toList();

  static ReviewSummary summarize(Iterable<Review> reviews) {
    final dist = List<int>.filled(5, 0);
    var sum = 0;
    var n = 0;
    for (final r in visible(reviews)) {
      if (r.rating < minRating || r.rating > maxRating) continue;
      dist[r.rating - 1]++;
      sum += r.rating;
      n++;
    }
    return ReviewSummary(
        count: n, average: n == 0 ? 0 : sum / n, distribution: dist);
  }

  /// Newest first; reviews without a timestamp yet (just written) on top.
  static List<Review> sorted(Iterable<Review> reviews) {
    final list = reviews.toList();
    list.sort((a, b) {
      final x = a.createdAt, y = b.createdAt;
      if (x == null && y == null) return 0;
      if (x == null) return -1;
      if (y == null) return 1;
      return y.compareTo(x);
    });
    return list;
  }
}

/// How a 0..100 trust score is presented to people.
enum TrustLevel {
  building('Building trust'),
  good('Trusted'),
  excellent('Highly trusted');

  const TrustLevel(this.label);
  final String label;

  static TrustLevel forScore(double score) => score >= 85
      ? excellent
      : score >= 65
          ? good
          : building;
}
