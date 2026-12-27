import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/analytics/domain/analytics.dart';
import 'package:balaynimo/features/applications/data/applications_repository.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/maintenance/data/maintenance_repository.dart';
import 'package:balaynimo/features/payments/data/payments_repository.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';

/// Combines the five landlord streams the app already listens to; nothing new is read from Firestore.
final analyticsProvider =
    Provider.autoDispose<AsyncValue<LandlordAnalytics>>((ref) {
  final leases = ref.watch(myLeasesProvider);
  final payments = ref.watch(myPaymentsProvider);
  final maintenance = ref.watch(myMaintenanceProvider);
  final applications = ref.watch(myApplicationsProvider);
  final properties = ref.watch(myListingsProvider);

  final all = <AsyncValue<Object?>>[
    leases,
    payments,
    maintenance,
    applications,
    properties
  ];
  for (final a in all) {
    if (a.hasError && !a.hasValue) {
      return AsyncValue.error(a.error!, a.stackTrace ?? StackTrace.current);
    }
  }
  if (all.any((a) => !a.hasValue)) return const AsyncValue.loading();

  return AsyncValue.data(LandlordAnalytics.compute(
    leases: leases.requireValue,
    payments: payments.requireValue,
    maintenance: maintenance.requireValue,
    applications: applications.requireValue,
    properties: properties.requireValue,
    now: DateTime.now(),
  ));
});

class AnalyticsPage extends ConsumerWidget {
  const AnalyticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(analyticsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Analytics')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load your analytics.')),
        data: (a) => _Dashboard(a),
      ),
    );
  }
}

class _Dashboard extends StatelessWidget {
  const _Dashboard(this.a);
  final LandlordAnalytics a;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = a.maintenance;
    final f = a.funnel;
    Widget h(String t) => Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 8),
          child: Text(t, style: theme.textTheme.titleMedium),
        );

    return ListView(padding: const EdgeInsets.all(16), children: [
      Wrap(spacing: 10, runSpacing: 10, children: [
        _Tile('Income this month', Money.peso(a.incomeThisMonthCentavos)),
        _Tile(
            'Last 12 months', Money.compactPeso(a.incomeLast12MonthsCentavos)),
        _Tile('Occupancy', AnalyticsRules.pctLabel(a.occupancyPct),
            note: '${a.occupiedCount} of ${a.listedCount} listings'),
        _Tile('Collection rate', AnalyticsRules.pctLabel(a.collectionRatePct),
            note: 'rent paid on time or covered'),
        _Tile('Overdue rent', Money.peso(a.overdueCentavos),
            note:
                '${a.overdueTenants} tenant${a.overdueTenants == 1 ? '' : 's'}',
            warn: a.overdueCentavos > 0),
        _Tile('Leases ending soon', '${a.expiringSoon}',
            note: 'within ${AnalyticsRules.expiringDays} days'),
      ]),
      h('Income by month'),
      BarChartCard(
        bars: [
          for (final x in a.monthlyIncome)
            BarDatum(label: _monthLetter(x.month), value: x.centavos / 100),
        ],
        format: (v) => Money.compactPeso((v * 100).round()),
      ),
      h('Repairs'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Row('Open requests', '${m.open}'),
            _Row('Past their target time', '${m.overdue}', warn: m.overdue > 0),
            _Row('Resolved', '${m.resolved}'),
            _Row('Average time to resolve',
                AnalyticsRules.hoursLabel(m.avgResolutionHours)),
            _Row('Fixed within target',
                AnalyticsRules.pctLabel(m.withinTargetPct)),
            _Row('Repair cost (12 months)',
                Money.peso(m.costLast12MonthsCentavos)),
            if (m.byCategory.isNotEmpty) ...[
              const Divider(height: 20),
              for (final e
                  in (m.byCategory.entries.toList()
                    ..sort((x, y) => y.value.compareTo(x.value))))
                _Row(e.key.label, '${e.value}'),
            ],
          ]),
        ),
      ),
      h('Listing funnel'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(children: [
            _FunnelBar('Views', f.views, f.views),
            _FunnelBar('Saved', f.saves, f.views),
            _FunnelBar('Inquiries', f.inquiries, f.views),
            _FunnelBar('Applications', f.applications, f.views),
            _FunnelBar('Approved', f.approved, f.views),
            _FunnelBar('Leased', f.leased, f.views),
            const SizedBox(height: 8),
            _Row('Views to applications',
                AnalyticsRules.pctLabel(f.viewToApplicationPct)),
            _Row('Applications to leases',
                AnalyticsRules.pctLabel(f.applicationToLeasePct)),
          ]),
        ),
      ),
      h('Listings'),
      if (a.properties.isEmpty) const Text('No published listings yet.'),
      for (final p in a.properties)
        Card(
          child: ListTile(
            title: Text(p.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
                '${p.views} views, ${p.favorites} saved, ${p.inquiries} inquiries, '
                '${p.applications} applications'),
            trailing:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(p.occupied ? 'Occupied' : p.status.label),
              if (p.conversionPct != null)
                Text('${p.conversionPct!.toStringAsFixed(1)}% convert',
                    style: theme.textTheme.bodySmall),
            ]),
          ),
        ),
      const SizedBox(height: 12),
      Text(
        'Figures are computed on your device from your own leases, payments, repairs and listings.',
        style: theme.textTheme.bodySmall,
      ),
    ]);
  }

  static String _monthLetter(int month) => const [
        'J',
        'F',
        'M',
        'A',
        'M',
        'J',
        'J',
        'A',
        'S',
        'O',
        'N',
        'D'
      ][month - 1];
}

class _Tile extends StatelessWidget {
  const _Tile(this.title, this.value, {this.note, this.warn = false});
  final String title;
  final String value;
  final String? note;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final width = (MediaQuery.of(context).size.width - 42) / 2;
    return SizedBox(
      width: width,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(value,
                style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: warn ? theme.colorScheme.error : null)),
            if (note != null) Text(note!, style: theme.textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.k, this.v, {this.warn = false});
  final String k;
  final String v;
  final bool warn;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k)),
          Text(v,
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: warn ? Theme.of(context).colorScheme.error : null)),
        ]),
      );
}

class _FunnelBar extends StatelessWidget {
  const _FunnelBar(this.label, this.value, this.max);
  final String label;
  final int value;
  final int max;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 90, child: Text(label)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                  value: max == 0 ? 0 : value / max, minHeight: 10),
            ),
          ),
          SizedBox(width: 44, child: Text('$value', textAlign: TextAlign.end)),
        ]),
      );
}

class BarDatum {
  const BarDatum({required this.label, required this.value});
  final String label;
  final double value;
}

/// A dependency-free bar chart (keeps the build light; swap for fl_chart if richer charts are wanted).
class BarChartCard extends StatelessWidget {
  const BarChartCard(
      {super.key, required this.bars, required this.format, this.height = 150});
  final List<BarDatum> bars;
  final String Function(double) format;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxV = bars.fold<double>(0, (a, b) => b.value > a ? b.value : a);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
        child: maxV == 0
            ? SizedBox(
                height: height,
                child: const Center(child: Text('No payments received yet.')),
              )
            : Column(children: [
                SizedBox(
                  height: height,
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final b in bars)
                          Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: Tooltip(
                                message: format(b.value),
                                child: Column(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      Text(b.value == 0 ? '' : format(b.value),
                                          style: const TextStyle(fontSize: 8),
                                          maxLines: 1,
                                          overflow: TextOverflow.clip),
                                      const SizedBox(height: 2),
                                      Container(
                                        height:
                                            (height - 24) * (b.value / maxV),
                                        decoration: BoxDecoration(
                                          color: theme.colorScheme.primary,
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                  top: Radius.circular(4)),
                                        ),
                                      ),
                                    ]),
                              ),
                            ),
                          ),
                      ]),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  for (final b in bars)
                    Expanded(
                        child: Text(b.label,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall)),
                ]),
              ]),
      ),
    );
  }
}
