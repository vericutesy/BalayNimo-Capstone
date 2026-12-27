import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/maintenance/domain/maintenance.dart';
import 'package:balaynimo/features/predictive/data/alerts_repository.dart';
import 'package:balaynimo/features/predictive/domain/maintenance_alert.dart';
import 'package:balaynimo/features/profile/profile_repository.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// Landlord "Maintenance insights": opt-in switch and the list of predicted risks.
class InsightsPage extends ConsumerStatefulWidget {
  const InsightsPage({super.key});

  @override
  ConsumerState<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends ConsumerState<InsightsPage> {
  bool _busy = false;

  Future<void> _toggle(String uid, bool on) => runGuarded(
        context,
        (b) => setState(() => _busy = b),
        () => ref
            .read(profileRepositoryProvider)
            .setPredictiveMaintenance(uid, on),
      );

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final alerts = ref.watch(myAlertsProvider);
    if (me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final enabled = me.predictiveMaintenance;
    return Scaffold(
      appBar: AppBar(title: const Text('Maintenance insights')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: SwitchListTile(
            title: const Text('Predictive maintenance'),
            subtitle: const Text(
                'Uses your repair history to flag problems likely to come back, '
                'so you can fix them before tenants complain. Only your own '
                'requests are analysed.'),
            value: enabled,
            onChanged: _busy ? null : (v) => _toggle(me.uid, v),
          ),
        ),
        const SizedBox(height: 12),
        if (!enabled)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'Turn this on to see risk alerts. It takes a moment to analyse your history.',
                textAlign: TextAlign.center),
          )
        else
          alerts.when(
            loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator())),
            error: (_, __) => const Text('Could not load insights.'),
            data: (items) {
              if (items.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                      'No risks detected. Alerts appear once a property has repeated or rising repair needs.',
                      textAlign: TextAlign.center),
                );
              }
              return Column(children: [
                for (final a in items)
                  _AlertCard(
                    alert: a,
                    onStatus: (s) => runGuarded(
                        context,
                        (_) {},
                        () => ref
                            .read(alertsRepositoryProvider)
                            .setStatus(a.id, s)),
                  ),
              ]);
            },
          ),
        const SizedBox(height: 12),
        Text(
          'Scores are estimates from patterns (how often, how soon after a fix, how severe, '
          'how costly). They are guidance, not a diagnosis.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ]),
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert, required this.onStatus});
  final MaintenanceAlert alert;
  final ValueChanged<AlertStatus> onStatus;

  @override
  Widget build(BuildContext context) {
    final a = alert;
    final theme = Theme.of(context);
    final color = switch (a.level) {
      RiskLevel.high => Colors.red,
      RiskLevel.medium => Colors.orange,
      RiskLevel.low => Colors.grey,
    };
    final active = a.status == AlertStatus.active;
    final next = AlertRules.nextLabel(a, DateTime.now());
    final cat = MaintenanceCategory.parse(a.category);
    return Opacity(
      opacity: active ? 1 : 0.6,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('${cat.label} · ${a.propertyTitle}',
                    style: theme.textTheme.titleMedium),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: color, borderRadius: BorderRadius.circular(20)),
                child: Text('${a.level.label} · ${a.riskScore}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
              ),
            ]),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                  value: a.riskScore / 100, minHeight: 8, color: color),
            ),
            const SizedBox(height: 10),
            for (final r in a.reasons)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('• '),
                      Expanded(child: Text(r)),
                    ]),
              ),
            if (next != null)
              Text('Next report likely $next.',
                  style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(a.suggestedAction,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Row(children: [
              if (active) ...[
                OutlinedButton(
                    onPressed: () => onStatus(AlertStatus.dismissed),
                    child: const Text('Dismiss')),
                const SizedBox(width: 8),
                FilledButton(
                    onPressed: () => onStatus(AlertStatus.actioned),
                    child: const Text('Mark handled')),
              ] else ...[
                Text(a.status.label, style: theme.textTheme.bodySmall),
                const Spacer(),
                TextButton(
                    onPressed: () => onStatus(AlertStatus.active),
                    child: const Text('Reopen')),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}
