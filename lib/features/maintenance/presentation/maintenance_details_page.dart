import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/maintenance/data/maintenance_repository.dart';
import 'package:balaynimo/features/maintenance/domain/maintenance.dart';
import 'package:balaynimo/features/maintenance/presentation/maintenance_page.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:url_launcher/url_launcher.dart';

final _stamp = DateFormat.yMMMd().add_jm();

class MaintenanceDetailsPage extends ConsumerStatefulWidget {
  const MaintenanceDetailsPage({super.key, required this.requestId});
  final String requestId;

  @override
  ConsumerState<MaintenanceDetailsPage> createState() => _State();
}

class _State extends ConsumerState<MaintenanceDetailsPage> {
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    final ok =
        await runGuarded(context, (b) => setState(() => _busy = b), action);
    if (ok && done != null && mounted) showMessage(context, done);
  }

  Future<void> _schedule(MaintenanceRepository repo, String id) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
    if (t == null) return;
    final at = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    await _run(() => repo.schedule(id, at), done: 'Visit scheduled.');
  }

  Future<void> _resolve(MaintenanceRepository repo, String id) async {
    final notes = TextEditingController();
    final cost = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mark as resolved'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: notes,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'What was done?'),
          ),
          TextField(
            controller: cost,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
                labelText: 'Repair cost in PHP (optional)'),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Resolve')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(
      () => repo.resolve(id,
          notes: notes.text, costCentavos: Money.parsePesos(cost.text)),
      done: 'Marked as resolved.',
    );
  }

  Future<void> _send(MaintenanceRepository repo, String id) async {
    final me = ref.read(currentUserProvider).valueOrNull;
    if (me == null) return;
    final text = _comment.text;
    final ok = await runGuarded(
      context,
      (b) => setState(() => _busy = b),
      () => repo.addUpdate(id,
          authorId: me.uid, authorName: me.displayName, text: text),
    );
    if (ok) _comment.clear();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(maintenanceProvider(widget.requestId));
    final updates = ref.watch(maintenanceUpdatesProvider(widget.requestId));
    final me = ref.watch(currentUserProvider).valueOrNull;
    final repo = ref.read(maintenanceRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Maintenance request')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load this request.')),
        data: (r) {
          if (r == null || me == null) {
            return const Center(child: Text('Not found.'));
          }
          final isLandlord = me.uid == r.landlordId;
          final isTenant = me.uid == r.tenantId;
          final theme = Theme.of(context);
          final thread = updates.valueOrNull ?? const <MaintenanceUpdate>[];
          return ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              Expanded(
                child: Text(r.title,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              MaintenanceStatusChip(r.status),
            ]),
            const SizedBox(height: 4),
            Text('${r.category.label} · ${r.propertyTitle}'),
            Text(
              '${r.priority.label} priority · target ${r.priority.slaHours >= 48 ? '${r.priority.slaHours ~/ 24} days' : '${r.priority.slaHours} hours'}',
              style: TextStyle(
                  color: priorityColor(r.priority),
                  fontWeight: FontWeight.w600),
            ),
            if (isLandlord) Text('Reported by ${r.tenantName}'),
            const SizedBox(height: 12),
            Text(r.description),
            if (r.photos.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 110,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: r.photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => GestureDetector(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog(
                        child: InteractiveViewer(
                            child: Image.network(r.photos[i].url)),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(r.photos[i].url,
                          width: 110, height: 110, fit: BoxFit.cover),
                    ),
                  ),
                ),
              ),
            ],
            if (r.videoUrl != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse(r.videoUrl!),
                    mode: LaunchMode.externalApplication),
                icon: const Icon(Icons.play_circle_outline),
                label: const Text('Watch video'),
              ),
            ],
            if (r.scheduledAt != null) ...[
              const SizedBox(height: 12),
              Row(children: [
                const Icon(Icons.event, size: 20),
                const SizedBox(width: 8),
                Text('Visit: ${_stamp.format(r.scheduledAt!)}'),
              ]),
            ],
            if (r.resolutionNotes.isNotEmpty || r.costCentavos != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Resolution', style: theme.textTheme.titleSmall),
                        if (r.resolutionNotes.isNotEmpty)
                          Text(r.resolutionNotes),
                        if (r.costCentavos != null)
                          Text('Cost: ${Money.peso(r.costCentavos!)}'),
                      ]),
                ),
              ),
            ],
            const SizedBox(height: 16),
            ..._actions(r, repo, isLandlord: isLandlord, isTenant: isTenant),
            const Divider(height: 32),
            Text('Updates', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (thread.isEmpty) const Text('No messages yet.'),
            for (final u in thread)
              Align(
                alignment: u.authorId == me.uid
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.all(10),
                  constraints: const BoxConstraints(maxWidth: 280),
                  decoration: BoxDecoration(
                    color: u.authorId == me.uid
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(u.authorName, style: theme.textTheme.labelSmall),
                        Text(u.text),
                        if (u.createdAt != null)
                          Text(_stamp.format(u.createdAt!),
                              style: theme.textTheme.labelSmall),
                      ]),
                ),
              ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _comment,
                  decoration: const InputDecoration(hintText: 'Add a message'),
                  maxLength: MaintenanceRules.maxText,
                  buildCounter: (_,
                          {required currentLength,
                          required isFocused,
                          maxLength}) =>
                      null,
                ),
              ),
              IconButton.filled(
                onPressed: _busy ? null : () => _send(repo, r.id),
                icon: const Icon(Icons.send),
              ),
            ]),
          ]);
        },
      ),
    );
  }

  List<Widget> _actions(MaintenanceRequest r, MaintenanceRepository repo,
      {required bool isLandlord, required bool isTenant}) {
    const gap = SizedBox(height: 10);
    final s = r.status;
    return [
      if (isLandlord) ...[
        if (MaintenanceRules.landlordCanMove(s, MaintenanceStatus.acknowledged))
          OutlinedButton(
            onPressed: _busy ? null : () => _run(() => repo.acknowledge(r.id)),
            child: const Text('Acknowledge'),
          ),
        if (MaintenanceRules.landlordCanMove(
            s, MaintenanceStatus.scheduled)) ...[
          gap,
          OutlinedButton(
            onPressed: _busy ? null : () => _schedule(repo, r.id),
            child: Text(s == MaintenanceStatus.scheduled
                ? 'Reschedule visit'
                : 'Schedule a visit'),
          ),
        ],
        if (MaintenanceRules.landlordCanMove(
            s, MaintenanceStatus.inProgress)) ...[
          gap,
          OutlinedButton(
            onPressed: _busy ? null : () => _run(() => repo.startWork(r.id)),
            child: const Text('Start work'),
          ),
        ],
        if (MaintenanceRules.landlordCanMove(
            s, MaintenanceStatus.resolved)) ...[
          gap,
          FilledButton(
            onPressed: _busy ? null : () => _resolve(repo, r.id),
            child: const Text('Mark as resolved'),
          ),
        ],
      ],
      if (isTenant) ...[
        if (MaintenanceRules.tenantCanConfirm(s))
          FilledButton(
            onPressed: _busy
                ? null
                : () => _run(() => repo.confirm(r.id),
                    done: 'Thanks for confirming.'),
            child: const Text('Confirm it is fixed'),
          ),
        if (MaintenanceRules.tenantCanReopen(s)) ...[
          gap,
          OutlinedButton(
            onPressed: _busy ? null : () => _run(() => repo.reopen(r.id)),
            child: const Text('Not fixed, reopen'),
          ),
        ],
        if (MaintenanceRules.tenantCanCancel(s))
          TextButton(
            onPressed: _busy ? null : () => _run(() => repo.cancel(r.id)),
            child: const Text('Cancel request'),
          ),
      ],
    ];
  }
}
