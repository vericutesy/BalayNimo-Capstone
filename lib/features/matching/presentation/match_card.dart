import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/shared/domain/app_user.dart';

/// Explains a tenant's match with a listing: compatibility, suitability and
/// a per-criterion breakdown so the score is never a black box.
class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.property, required this.tenant});
  final Property property;
  final AppUser tenant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefs = tenant.tenantPreferences;
    if (prefs.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.auto_awesome),
          title: const Text('See how well this home fits you'),
          subtitle: const Text('Set your preferences to get a match score.'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/preferences'),
        ),
      );
    }
    final r = MatchingEngine.match(
      prefs,
      property,
      trust: TrustSignals(
        listingVerified: property.isVerifiedListing,
        landlordVerified: property.landlordVerified,
        landlordTrustScore: property.landlordTrustScore,
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${r.compatibilityPct}% compatible',
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    Text(r.level.label, style: theme.textTheme.bodySmall),
                  ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${r.suitabilityScore}',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              Text('Suitability', style: theme.textTheme.bodySmall),
            ]),
          ]),
          const SizedBox(height: 12),
          for (final c in r.criteria)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                SizedBox(width: 78, child: Text(c.name)),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child:
                        LinearProgressIndicator(value: c.score, minHeight: 8),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: Text(c.note,
                      style: theme.textTheme.bodySmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                ),
              ]),
            ),
          if (r.dealBreakers.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final d in r.dealBreakers)
              Row(children: [
                Icon(Icons.warning_amber_rounded,
                    size: 18, color: theme.colorScheme.error),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(d,
                        style: TextStyle(color: theme.colorScheme.error))),
              ]),
          ],
          const SizedBox(height: 8),
          Text(
            'Suitability blends your fit (75%) with listing and landlord trust (25%).',
            style: theme.textTheme.bodySmall,
          ),
        ]),
      ),
    );
  }
}
