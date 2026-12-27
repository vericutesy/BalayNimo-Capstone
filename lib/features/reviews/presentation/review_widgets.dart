import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/reviews/data/reviews_repository.dart';
import 'package:balaynimo/features/reviews/domain/review.dart';

class StarRow extends StatelessWidget {
  const StarRow(this.rating, {super.key, this.size = 18});
  final double rating;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            rating >= i
                ? Icons.star
                : rating >= i - 0.5
                    ? Icons.star_half
                    : Icons.star_border,
            size: size,
            color: Colors.amber.shade700,
          ),
      ]);
}

class ReviewTile extends StatelessWidget {
  const ReviewTile(this.review, {super.key, this.trailing});
  final Review review;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = review.appeal;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            StarRow(review.rating.toDouble()),
            const Spacer(),
            if (review.createdAt != null)
              Text(Dates.short(review.createdAt!),
                  style: theme.textTheme.bodySmall),
          ]),
          const SizedBox(height: 4),
          Text('${review.reviewerName} on ${review.propertyTitle}',
              style: theme.textTheme.bodySmall),
          if (review.comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(review.comment),
          ],
          if (review.hidden) ...[
            const SizedBox(height: 8),
            Text('Hidden after a successful appeal.',
                style: TextStyle(color: theme.colorScheme.error)),
          ] else if (a != null) ...[
            const SizedBox(height: 8),
            Chip(
                label: Text(a.status.label),
                visualDensity: VisualDensity.compact),
          ],
          if (trailing != null) ...[const SizedBox(height: 4), trailing!],
        ]),
      ),
    );
  }
}

/// Lets the user rate the other party once a lease qualifies, and shows what they wrote.
class LeaseReviewSection extends ConsumerWidget {
  const LeaseReviewSection(
      {super.key, required this.lease, required this.uid, required this.name});
  final Lease lease;
  final String uid;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine =
        ref.watch(leaseReviewProvider((leaseId: lease.id, reviewerId: uid)));
    final aboutMe =
        ref.watch(reviewsAboutMeProvider).valueOrNull ?? const <Review>[];
    final received = aboutMe.where((r) => r.leaseId == lease.id).toList();
    final other = uid == lease.tenantId ? 'landlord' : 'tenant';
    final theme = Theme.of(context);

    return mine.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (review) {
        final can = ReviewRules.canReview(lease, uid, DateTime.now(),
            alreadyReviewed: review != null);
        if (review == null && !can && received.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Reviews', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (can)
            FilledButton.icon(
              onPressed: () => _write(context, ref),
              icon: const Icon(Icons.star_outline),
              label: Text('Rate your $other'),
            ),
          if (review != null) ...[
            Text('Your review', style: theme.textTheme.labelLarge),
            ReviewTile(review),
          ],
          for (final r in received) ...[
            Text('About you', style: theme.textTheme.labelLarge),
            ReviewTile(
              r,
              trailing: ReviewRules.canAppeal(r, uid)
                  ? TextButton(
                      onPressed: () => appealReview(context, ref, r),
                      child: const Text('Appeal this review'),
                    )
                  : null,
            ),
          ],
        ]);
      },
    );
  }

  Future<void> _write(BuildContext context, WidgetRef ref) async {
    final result = await showDialog<({int rating, String comment})>(
      context: context,
      builder: (_) => _RatingDialog(
          title: 'Rate your ${uid == lease.tenantId ? 'landlord' : 'tenant'}'),
    );
    if (result == null || !context.mounted) return;
    await runGuarded(
      context,
      (_) {},
      () => ref.read(reviewsRepositoryProvider).submit(
            lease,
            reviewerId: uid,
            reviewerName: name,
            rating: result.rating,
            comment: result.comment,
          ),
    );
  }
}

Future<void> appealReview(BuildContext context, WidgetRef ref, Review r) async {
  final c = TextEditingController();
  final reason = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Appeal this review'),
      content: TextField(
        controller: c,
        maxLines: 4,
        maxLength: ReviewRules.maxAppealLength,
        autofocus: true,
        decoration: const InputDecoration(
            hintText: 'Tell the admin what is inaccurate or unfair.'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (ReviewRules.validateAppeal(c.text) == null) {
              Navigator.pop(ctx, c.text.trim());
            }
          },
          child: const Text('Submit'),
        ),
      ],
    ),
  );
  if (reason == null || !context.mounted) return;
  final ok = await runGuarded(context, (_) {},
      () => ref.read(reviewsRepositoryProvider).appeal(r, reason: reason));
  if (ok && context.mounted) showMessage(context, 'Appeal sent to the admin.');
}

class _RatingDialog extends StatefulWidget {
  const _RatingDialog({required this.title});
  final String title;

  @override
  State<_RatingDialog> createState() => _RatingDialogState();
}

class _RatingDialogState extends State<_RatingDialog> {
  int _rating = 0;
  final _comment = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                onPressed: () => setState(() => _rating = i),
                icon: Icon(_rating >= i ? Icons.star : Icons.star_border,
                    color: Colors.amber.shade700, size: 32),
              ),
          ]),
          TextField(
            controller: _comment,
            maxLines: 4,
            maxLength: ReviewRules.maxCommentLength,
            decoration: const InputDecoration(
                hintText: 'Share your experience (optional)'),
          ),
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final e =
                  ReviewRules.validateRating(_rating == 0 ? null : _rating) ??
                      ReviewRules.validateComment(_comment.text);
              if (e != null) {
                setState(() => _error = e);
                return;
              }
              Navigator.pop(
                  context, (rating: _rating, comment: _comment.text.trim()));
            },
            child: const Text('Submit'),
          ),
        ],
      );
}

/// Compact rating summary of a landlord for listing pages; tap for all reviews.
class LandlordRatingCard extends ConsumerWidget {
  const LandlordRatingCard(
      {super.key, required this.landlordId, required this.landlordName});
  final String landlordId;
  final String landlordName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(landlordReviewsProvider(landlordId));
    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (reviews) {
        final s = ReviewRules.summarize(reviews);
        return Card(
          child: ListTile(
            leading: const Icon(Icons.star_rate_rounded),
            title: Text(s.count == 0
                ? '$landlordName has no reviews yet'
                : '${s.average.toStringAsFixed(1)} / 5 from ${s.count} review${s.count == 1 ? '' : 's'}'),
            subtitle: s.count == 0 ? null : StarRow(s.average),
            trailing: s.count == 0 ? null : const Icon(Icons.chevron_right),
            onTap: s.count == 0
                ? null
                : () => context.push(
                    '/landlord-reviews/$landlordId?name=${Uri.encodeComponent(landlordName)}'),
          ),
        );
      },
    );
  }
}

class LandlordReviewsPage extends ConsumerWidget {
  const LandlordReviewsPage(
      {super.key, required this.landlordId, this.name = 'Landlord'});
  final String landlordId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(landlordReviewsProvider(landlordId));
    return Scaffold(
      appBar: AppBar(title: Text('Reviews for $name')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load reviews.')),
        data: (reviews) =>
            ListView(padding: const EdgeInsets.all(16), children: [
          for (final r in reviews) ReviewTile(r),
          if (reviews.isEmpty) const Center(child: Text('No reviews yet.')),
        ]),
      ),
    );
  }
}
