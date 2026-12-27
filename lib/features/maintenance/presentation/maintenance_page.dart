import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/maintenance/data/maintenance_repository.dart';
import 'package:balaynimo/features/maintenance/domain/maintenance.dart';
import 'package:balaynimo/features/maintenance/presentation/new_request_page.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

Color maintenanceStatusColor(MaintenanceStatus s) => switch (s) {
      MaintenanceStatus.open => Colors.orange,
      MaintenanceStatus.acknowledged ||
      MaintenanceStatus.scheduled =>
        Colors.blue,
      MaintenanceStatus.inProgress => Colors.indigo,
      MaintenanceStatus.resolved || MaintenanceStatus.closed => Colors.green,
      MaintenanceStatus.cancelled => Colors.grey,
    };

Color priorityColor(MaintenancePriority p) => switch (p) {
      MaintenancePriority.urgent => Colors.red,
      MaintenancePriority.high => Colors.deepOrange,
      MaintenancePriority.medium => Colors.amber.shade800,
      MaintenancePriority.low => Colors.grey,
    };

class MaintenanceStatusChip extends StatelessWidget {
  const MaintenanceStatusChip(this.status, {super.key});
  final MaintenanceStatus status;

  @override
  Widget build(BuildContext context) {
    final c = maintenanceStatusColor(status);
    return Chip(
      label: Text(status.label),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: c),
      labelStyle: TextStyle(color: c, fontWeight: FontWeight.w600),
    );
  }
}

/// Tenant: my requests (+ report an issue). Landlord: requests on my properties.
class MaintenancePage extends ConsumerStatefulWidget {
  const MaintenancePage({super.key});

  @override
  ConsumerState<MaintenancePage> createState() => _MaintenancePageState();
}

enum _Filter { active, resolved, all }

class _MaintenancePageState extends ConsumerState<MaintenancePage> {
  _Filter _filter = _Filter.active;

  bool _matches(MaintenanceRequest r) => switch (_filter) {
        _Filter.active => r.status.isActive,
        _Filter.resolved => !r.status.isActive,
        _Filter.all => true,
      };

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final async = ref.watch(myMaintenanceProvider);
    final isLandlord = me?.role == UserRole.landlord;
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(
          title: Text(isLandlord ? 'Maintenance requests' : 'Maintenance')),
      floatingActionButton: isLandlord
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) => const NewRequestPage())),
              icon: const Icon(Icons.add),
              label: const Text('Report an issue'),
            ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SegmentedButton<_Filter>(
            segments: const [
              ButtonSegment(value: _Filter.active, label: Text('Active')),
              ButtonSegment(value: _Filter.resolved, label: Text('Done')),
              ButtonSegment(value: _Filter.all, label: Text('All')),
            ],
            selected: {_filter},
            onSelectionChanged: (s) => setState(() => _filter = s.first),
          ),
        ),
        Expanded(
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) =>
                const Center(child: Text('Could not load requests.')),
            data: (all) {
              final items = all.where(_matches).toList();
              if (items.isEmpty) {
                return const Center(child: Text('Nothing here.'));
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final r = items[i];
                  final overdue = MaintenanceRules.isOverdue(r, now);
                  return Card(
                    child: ListTile(
                      isThreeLine: true,
                      title: Text(r.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text.rich(TextSpan(children: [
                        TextSpan(
                            text: '${r.category.label} · ${r.propertyTitle}\n'),
                        TextSpan(
                          text: r.priority.label,
                          style: TextStyle(
                              color: priorityColor(r.priority),
                              fontWeight: FontWeight.w700),
                        ),
                        if (overdue)
                          const TextSpan(
                              text: ' · past target',
                              style: TextStyle(color: Colors.red)),
                        if (r.createdAt != null)
                          TextSpan(text: ' · ${Dates.short(r.createdAt!)}'),
                      ])),
                      trailing: MaintenanceStatusChip(r.status),
                      onTap: () => context.push('/maintenance/${r.id}'),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
