import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/reviews/data/reviews_repository.dart';
import 'package:balaynimo/features/reviews/domain/review.dart';
import 'package:balaynimo/features/reviews/presentation/review_widgets.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// "My reputation": the trust score with its components, plus reviews about me.
class MyReputationPage extends ConsumerWidget {
  const MyReputationPage({super.key});

  static const _labels = {
    'rating': 'Reviews',
    'payments': 'On-time payments',
    'maintenance': 'Repair response',
    'verification': 'Verified identity',
    'experience': 'Experience',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final reviews = ref.watch(reviewsAboutMeProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('My reputation')),
      body: me == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              _ScoreCard(me),
              const SizedBox(height: 20),
              Text('Reviews about you', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              reviews.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, __) => const Text('Could not load reviews.'),
                data: (list) => list.isEmpty
                    ? const Text(
                        'No reviews yet. They appear after a lease ends or has run for 30 days.')
                    : Column(children: [
                        for (final r in list)
                          ReviewTile(
                            r,
                            trailing: ReviewRules.canAppeal(r, me.uid)
                                ? TextButton(
                                    onPressed: () =>
                                        appealReview(context, ref, r),
                                    child: const Text('Appeal this review'),
                                  )
                                : null,
                          ),
                      ]),
              ),
            ]),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard(this.me);
  final AppUser me;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final score = me.trustScore;
    final parts = me.trustBreakdown.entries
        .where((e) => MyReputationPage._labels.containsKey(e.key));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(score == null ? '--' : '${score.round()}',
                style: theme.textTheme.displaySmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(score == null
                  ? 'Your trust score is calculated overnight once you have activity.'
                  : TrustLevel.forScore(score).label),
            ),
          ]),
          if (parts.isNotEmpty) ...[
            const Divider(height: 24),
            for (final e in parts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  SizedBox(
                      width: 130,
                      child: Text(MyReputationPage._labels[e.key]!)),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                          value: (e.value.toDouble() / 100).clamp(0, 1),
                          minHeight: 8),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('${e.value.round()}'),
                ]),
              ),
          ],
          const SizedBox(height: 8),
          Text(
            'Built from reviews, verification and your track record. New accounts start near the middle, never at zero.',
            style: theme.textTheme.bodySmall,
          ),
        ]),
      ),
    );
  }
}
