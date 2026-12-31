import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/glass.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/payments/data/payments_repository.dart';
import 'package:balaynimo/features/payments/presentation/payments_page.dart';

class DocumentsPage extends ConsumerWidget {
  const DocumentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final leases = ref.watch(myLeasesProvider);
    final payments = ref.watch(myPaymentsProvider);
    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(t, style: Theme.of(context).textTheme.titleMedium),
        );
    Widget note(String t) => GlassCard(child: ListTile(title: Text(t)));

    return Scaffold(
      appBar: AppBar(title: const Text('Document Center')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        title('Lease agreements'),
        ...leases.when(
          loading: () => [const LinearProgressIndicator()],
          error: (_, __) => [note('Could not load leases.')],
          data: (items) => items.isEmpty
              ? [note('No lease agreements yet.')]
              : [
                  for (final l in items)
                    GlassCard(
                      child: ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(l.propertyTitle),
                        subtitle: Text(
                            '${Dates.short(l.startDate)} to ${Dates.short(l.endDate)} · '
                            '${LeaseRules.effectiveStatus(l, DateTime.now()).label}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/leases/${l.id}'),
                      ),
                    ),
                ],
        ),
        title('Payment receipts'),
        ...payments.when(
          loading: () => [const LinearProgressIndicator()],
          error: (_, __) => [note('Could not load receipts.')],
          data: (all) {
            final paid = all.where((p) => p.isPaid).toList();
            return paid.isEmpty
                ? [note('No receipts yet.')]
                : [
                    for (final p in paid)
                      GlassCard(
                        child: ListTile(
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: Text(p.title),
                          subtitle: Text(
                              '${p.propertyTitle} · ${Money.peso(p.amountCentavos)}'),
                          onTap: () => showReceipt(context, p),
                        ),
                      ),
                  ];
          },
        ),
        title('Identity'),
        GlassCard(
          child: ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('ID verification'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/verification'),
          ),
        ),
      ]),
    );
  }
}