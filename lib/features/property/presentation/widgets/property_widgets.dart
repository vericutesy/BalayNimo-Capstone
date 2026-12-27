import 'package:flutter/material.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/utils/geo_utils.dart';
import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

class PropertyStatusChip extends StatelessWidget {
  const PropertyStatusChip(this.status, {super.key});
  final PropertyStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      PropertyStatus.active => Colors.green,
      PropertyStatus.pendingReview => Colors.orange,
      PropertyStatus.rejected => Colors.red,
      PropertyStatus.rented => Colors.blue,
      _ => Colors.grey,
    };
    return Chip(
      label: Text(status.label),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: color),
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600),
    );
  }
}

/// Airbnb-style listing card, reused by landlord lists and (later) tenant search.
class PropertyCard extends StatelessWidget {
  const PropertyCard({
    super.key,
    required this.property,
    required this.onTap,
    this.showStatus = false,
    this.distanceKm,
    this.matchPct,
  });
  final Property property;
  final VoidCallback onTap;
  final bool showStatus;

  /// Compatibility with the tenant's preferences (0..100); hidden when null.
  final int? matchPct;

  /// Distance from the tenant's search center, shown when known.
  final double? distanceKm;

  @override
  Widget build(BuildContext context) {
    final p = property;
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(fit: StackFit.expand, children: [
                if (p.coverImageUrl != null)
                  Image.network(
                    p.coverImageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const _NoPhoto(),
                  )
                else
                  const _NoPhoto(),
                if (p.isVerifiedListing)
                  const Positioned(
                    top: 10,
                    left: 10,
                    child: _Badge(icon: Icons.verified, text: 'Verified'),
                  ),
                if (p.hasPanorama)
                  const Positioned(
                    top: 10,
                    right: 10,
                    child: _Badge(icon: Icons.threed_rotation, text: '360°'),
                  ),
                if (matchPct != null)
                  Positioned(
                    bottom: 10,
                    left: 10,
                    child: MatchBadge(pct: matchPct!),
                  ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Expanded(
                      child: Text(
                          p.title.isEmpty ? 'Untitled listing' : p.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700)),
                    ),
                    if (showStatus) PropertyStatusChip(p.status),
                  ]),
                  const SizedBox(height: 2),
                  Text(
                    [
                      p.address.oneLine.isEmpty ? '—' : p.address.oneLine,
                      if (distanceKm != null)
                        GeoMath.formatDistance(distanceKm!),
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${Money.peso(p.priceCentavos)} / month · ${p.bedrooms} bd · ${p.bathrooms} ba',
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "87% match" pill, colored by [MatchResult.levelFor].
class MatchBadge extends StatelessWidget {
  const MatchBadge({super.key, required this.pct});
  final int pct;

  @override
  Widget build(BuildContext context) {
    final color = switch (MatchResult.levelFor(pct)) {
      MatchLevel.excellent => Colors.green.shade700,
      MatchLevel.good => Colors.teal.shade700,
      MatchLevel.fair => Colors.orange.shade800,
      MatchLevel.low => Colors.grey.shade700,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
      child: Text('$pct% match',
          style: const TextStyle(
              color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();
  @override
  Widget build(BuildContext context) => Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: const Icon(Icons.home_outlined, size: 48),
      );
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black.withAlpha(150),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 4),
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)),
        ]),
      );
}
