import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/reviews/domain/review.dart';

Lease _lease({
  LeaseStatus status = LeaseStatus.active,
  DateTime? start,
  DateTime? end,
}) =>
    Lease(
      id: 'T_p',
      propertyId: 'p',
      propertyTitle: 'Sunny Condo',
      landlordId: 'L',
      landlordName: 'Lan',
      tenantId: 'T',
      tenantName: 'Tess',
      rentCentavos: 1000000,
      depositCentavos: 2000000,
      advanceCentavos: 1000000,
      startDate: start ?? DateTime(2027, 1, 1),
      endDate: end ?? DateTime(2027, 12, 31),
      status: status,
    );

Review _r(int rating,
        {bool hidden = false, ReviewAppeal? appeal, DateTime? at, String reviewee = 'L'}) =>
    Review(
      id: 'r$rating',
      leaseId: 'T_p',
      propertyId: 'p',
      propertyTitle: 'Sunny Condo',
      reviewerId: 'T',
      reviewerName: 'Tess',
      revieweeId: reviewee,
      revieweeRole: ReviewTarget.landlord,
      rating: rating,
      hidden: hidden,
      appeal: appeal,
      createdAt: at,
    );

void main() {
  group('canReview', () {
    final now = DateTime(2027, 3, 1);

    test('not before the lease has run 30 days', () {
      final l = _lease(start: DateTime(2027, 2, 15));
      expect(ReviewRules.canReview(l, 'T', now, alreadyReviewed: false), isFalse);
    });

    test('after 30 days on a live lease', () {
      final l = _lease(start: DateTime(2027, 1, 20));
      expect(ReviewRules.canReview(l, 'T', now, alreadyReviewed: false), isTrue);
      expect(ReviewRules.canReview(l, 'L', now, alreadyReviewed: false), isTrue);
    });

    test('exactly 30 days is allowed', () {
      final l = _lease(start: DateTime(2027, 1, 30)); // +30d = Mar 1
      expect(ReviewRules.canReview(l, 'T', now, alreadyReviewed: false), isTrue);
    });

    test('ended leases can always be reviewed', () {
      for (final s in [LeaseStatus.terminated, LeaseStatus.expired]) {
        final l = _lease(status: s, start: DateTime(2027, 2, 28));
        expect(ReviewRules.canReview(l, 'T', now, alreadyReviewed: false), isTrue);
      }
    });

    test('a short lease that reached its end date can be reviewed', () {
      final l = _lease(start: DateTime(2027, 2, 20), end: DateTime(2027, 2, 28));
      expect(ReviewRules.canReview(l, 'T', now, alreadyReviewed: false), isTrue);
    });

    test('unsigned leases, outsiders and repeat reviews are refused', () {
      final old = DateTime(2026, 1, 1);
      expect(
          ReviewRules.canReview(_lease(status: LeaseStatus.pendingSignature, start: old), 'T', now,
              alreadyReviewed: false),
          isFalse);
      expect(ReviewRules.canReview(_lease(start: old), 'X', now, alreadyReviewed: false), isFalse);
      expect(ReviewRules.canReview(_lease(start: old), 'T', now, alreadyReviewed: true), isFalse);
    });
  });

  group('who is reviewed', () {
    test('tenant reviews the landlord and vice versa', () {
      final l = _lease();
      expect(ReviewRules.revieweeFor(l, 'T'), 'L');
      expect(ReviewRules.targetFor(l, 'T'), ReviewTarget.landlord);
      expect(ReviewRules.revieweeFor(l, 'L'), 'T');
      expect(ReviewRules.targetFor(l, 'L'), ReviewTarget.tenant);
    });

    test('review id is lease_reviewer', () {
      expect(ReviewRules.idFor('T_p', 'T'), 'T_p_T');
    });
  });

  group('validation', () {
    test('rating', () {
      expect(ReviewRules.validateRating(null), isNotNull);
      expect(ReviewRules.validateRating(0), isNotNull);
      expect(ReviewRules.validateRating(6), isNotNull);
      for (final n in [1, 2, 3, 4, 5]) {
        expect(ReviewRules.validateRating(n), isNull);
      }
    });

    test('comment length', () {
      expect(ReviewRules.validateComment(''), isNull);
      expect(ReviewRules.validateComment('x' * 1000), isNull);
      expect(ReviewRules.validateComment('x' * 1001), isNotNull);
    });

    test('appeal text', () {
      expect(ReviewRules.validateAppeal('too short'), isNotNull);
      expect(ReviewRules.validateAppeal('This is inaccurate.'), isNull);
      expect(ReviewRules.validateAppeal('x' * 501), isNotNull);
    });
  });

  group('appeals', () {
    test('only the reviewee, once, and not when already hidden', () {
      expect(ReviewRules.canAppeal(_r(1), 'L'), isTrue);
      expect(ReviewRules.canAppeal(_r(1), 'T'), isFalse);
      expect(ReviewRules.canAppeal(_r(1, hidden: true), 'L'), isFalse);
      const a = ReviewAppeal(status: AppealStatus.open, reason: 'unfair review');
      expect(ReviewRules.canAppeal(_r(1, appeal: a), 'L'), isFalse);
    });

    test('appeal status parsing', () {
      expect(AppealStatus.parse('upheld'), AppealStatus.upheld);
      expect(AppealStatus.parse('dismissed'), AppealStatus.dismissed);
      expect(AppealStatus.parse('???'), AppealStatus.open);
    });
  });

  group('summaries', () {
    test('average and distribution ignore hidden reviews', () {
      final s = ReviewRules.summarize([_r(5), _r(4), _r(1, hidden: true), _r(5)]);
      expect(s.count, 3);
      expect(s.average, closeTo(14 / 3, 1e-9));
      expect(s.distribution, [0, 0, 0, 1, 2]);
    });

    test('empty summary', () {
      final s = ReviewRules.summarize(const []);
      expect(s.count, 0);
      expect(s.average, 0);
    });

    test('out-of-range ratings are skipped, not counted', () {
      final s = ReviewRules.summarize([_r(9), _r(0), _r(3)]);
      expect(s.count, 1);
      expect(s.average, 3);
    });

    test('newest first, pending timestamps on top', () {
      final list = ReviewRules.sorted([
        _r(1, at: DateTime(2027, 1, 1)),
        _r(2),
        _r(3, at: DateTime(2027, 2, 1)),
      ]);
      expect(list.map((e) => e.rating), [2, 3, 1]);
    });
  });

  group('trust level', () {
    test('thresholds', () {
      expect(TrustLevel.forScore(40), TrustLevel.building);
      expect(TrustLevel.forScore(64.9), TrustLevel.building);
      expect(TrustLevel.forScore(65), TrustLevel.good);
      expect(TrustLevel.forScore(84.9), TrustLevel.good);
      expect(TrustLevel.forScore(85), TrustLevel.excellent);
    });
  });
}
