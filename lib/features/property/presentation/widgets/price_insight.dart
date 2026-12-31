import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';

class PriceInsight extends ConsumerWidget {
  const PriceInsight({super.key, required this.property});
  final Property property;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(activeListingsProvider).valueOrNull;
    if (all == null) return const SizedBox.shrink();
    final city = property.address.city.trim().toLowerCase();
    final prices = [
      for (final p in all)
        if (p.id != property.id &&
            p.type == property.type &&
            p.bedrooms == property.bedrooms &&
            p.address.city.trim().toLowerCase() == city)
          p.priceCentavos
    ]..sort();
    if (prices.length < 2) {
      return const Text('Not enough similar listings to compare prices yet.');
    }
    final mid = prices.length ~/ 2;
    final median =
        prices.length.isOdd ? prices[mid] : (prices[mid - 1] + prices[mid]) ~/ 2;
    final diff = (property.priceCentavos - median) / median;
    final (label, icon, color) = diff < -0.1
        ? ('Below', Icons.trending_down, Colors.green)
        : diff > 0.1
            ? ('Above', Icons.trending_up, Colors.orange)
            : ('Around', Icons.trending_flat, Colors.blueGrey);
    return Row(children: [
      Icon(icon, color: color),
      const SizedBox(width: 8),
      Expanded(
        child: Text('$label the usual price. Median of ${prices.length} '
            'similar listings in ${property.address.city}: '
            '${Money.peso(median)}'),
      ),
    ]);
  }
}