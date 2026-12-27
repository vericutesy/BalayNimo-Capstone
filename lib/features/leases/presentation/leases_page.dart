import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

Color leaseStatusColor(LeaseStatus s) => switch (s) {
      LeaseStatus.active => Colors.green,
      LeaseStatus.pendingSignature => Colors.orange,
      LeaseStatus.renewalRequested ||
      LeaseStatus.terminationRequested =>
        Colors.blue,
      LeaseStatus.terminated || LeaseStatus.expired => Colors.grey,
    };

class LeaseStatusChip extends StatelessWidget {
  const LeaseStatusChip(this.status, {super.key});
  final LeaseStatus status;

  @override
  Widget build(BuildContext context) {
    final c = leaseStatusColor(status);
    return Chip(
      label: Text(status.label),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: c),
      labelStyle: TextStyle(color: c, fontWeight: FontWeight.w600),
    );
  }
}

class LeasesPage extends ConsumerWidget {
  const LeasesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final async = ref.watch(myLeasesProvider);
    final isLandlord = me?.role == UserRole.landlord;
    return Scaffold(
      appBar: AppBar(title: Text(isLandlord ? 'Leases' : 'My lease')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load leases.')),
        data: (items) {
          if (items.isEmpty) return const Center(child: Text('No leases yet.'));
          final now = DateTime.now();
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final l = items[i];
              return Card(
                child: ListTile(
                  title: Text(l.propertyTitle,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                      '${isLandlord ? l.tenantName : l.landlordName} · ${Money.peso(l.rentCentavos)} / month'),
                  trailing: LeaseStatusChip(LeaseRules.effectiveStatus(l, now)),
                  onTap: () => context.push('/leases/${l.id}'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
