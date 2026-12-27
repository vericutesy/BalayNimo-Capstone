import 'package:flutter/material.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

/// "What do I need to pay to move in?" estimate shown on listings.
class MoveInCostCard extends StatelessWidget {
  const MoveInCostCard({super.key, required this.property});
  final Property property;

  @override
  Widget build(BuildContext context) {
    final p = property;
    final deposit = p.priceCentavos * p.depositMonths;
    final advance = p.priceCentavos * p.advanceMonths;
    final total = PaymentRules.moveInCost(
      rentCentavos: p.priceCentavos,
      depositMonths: p.depositMonths,
      advanceMonths: p.advanceMonths,
    );
    final theme = Theme.of(context);
    Widget row(String k, String v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Expanded(child: Text(k)),
            Text(v,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Move-in cost estimate', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          row('Security deposit (${p.depositMonths} mo)', Money.peso(deposit)),
          row('Advance rent (${p.advanceMonths} mo)', Money.peso(advance)),
          const Divider(),
          row('Due before move-in', Money.peso(total), bold: true),
          const SizedBox(height: 4),
          Text(
              'Then ${Money.peso(p.priceCentavos)} every month. Utilities are not included.',
              style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}
