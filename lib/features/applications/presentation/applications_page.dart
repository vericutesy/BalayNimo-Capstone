import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/applications/data/applications_repository.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

Color applicationStatusColor(ApplicationStatus s) => switch (s) {
      ApplicationStatus.approved || ApplicationStatus.leased => Colors.green,
      ApplicationStatus.rejected => Colors.red,
      ApplicationStatus.underReview => Colors.blue,
      ApplicationStatus.withdrawn => Colors.grey,
      ApplicationStatus.submitted => Colors.orange,
    };

class ApplicationStatusChip extends StatelessWidget {
  const ApplicationStatusChip(this.status, {super.key});
  final ApplicationStatus status;

  @override
  Widget build(BuildContext context) {
    final c = applicationStatusColor(status);
    return Chip(
      label: Text(status.label),
      visualDensity: VisualDensity.compact,
      side: BorderSide(color: c),
      labelStyle: TextStyle(color: c, fontWeight: FontWeight.w600),
    );
  }
}

/// Tenant: applications I sent. Landlord: applications I received.
class ApplicationsPage extends ConsumerStatefulWidget {
  const ApplicationsPage({super.key});

  @override
  ConsumerState<ApplicationsPage> createState() => _ApplicationsPageState();
}

class _ApplicationsPageState extends ConsumerState<ApplicationsPage> {
  bool _openOnly = false;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final async = ref.watch(myApplicationsProvider);
    final isLandlord = me?.role == UserRole.landlord;
    return Scaffold(
      appBar: AppBar(
        title: Text(isLandlord ? 'Applications received' : 'My applications'),
        actions: [
          IconButton(
            tooltip: _openOnly ? 'Show all' : 'Show open only',
            icon:
                Icon(_openOnly ? Icons.filter_alt : Icons.filter_alt_outlined),
            onPressed: () => setState(() => _openOnly = !_openOnly),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load applications.')),
        data: (all) {
          final items =
              _openOnly ? all.where((a) => a.status.isOpen).toList() : all;
          if (items.isEmpty) {
            return Center(
              child: Text(isLandlord
                  ? 'No applications yet.'
                  : 'You have not applied to any home yet.'),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, i) {
              final a = items[i];
              return Card(
                child: ListTile(
                  title: Text(isLandlord ? a.tenantName : a.propertyTitle,
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text([
                    if (isLandlord) a.propertyTitle,
                    'Move-in ${Dates.short(a.moveInDate)}',
                    if (isLandlord) '${a.match.suitability}% suitability',
                  ].join(' · ')),
                  trailing: ApplicationStatusChip(a.status),
                  onTap: () => context.push('/applications/${a.id}'),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
