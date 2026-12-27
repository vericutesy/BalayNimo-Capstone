import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';

/// Move-in / move-out condition checklists. Either party records one and the
/// other acknowledges it, giving both sides a shared record for deposits.
class InspectionsSection extends ConsumerWidget {
  const InspectionsSection({super.key, required this.lease, required this.uid});
  final Lease lease;
  final String uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(inspectionsProvider(lease.id));
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: Text('Inspections', style: theme.textTheme.titleMedium)),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => _NewInspectionPage(lease: lease, uid: uid))),
          icon: const Icon(Icons.add),
          label: const Text('New'),
        ),
      ]),
      async.when(
        loading: () => const Padding(
            padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
        error: (_, __) => const Text('Could not load inspections.'),
        data: (items) => items.isEmpty
            ? const Text('No inspections recorded yet.')
            : Column(children: [
                for (final i in items)
                  Card(
                    child: ExpansionTile(
                      title: Text('${i.type.label} inspection'),
                      subtitle: Text([
                        if (i.createdAt != null) Dates.short(i.createdAt!),
                        if (i.damagedCount > 0) '${i.damagedCount} damaged',
                        i.acknowledgedBy == null
                            ? 'Not acknowledged'
                            : 'Acknowledged',
                      ].join(' · ')),
                      children: [
                        for (final it in i.items)
                          ListTile(
                            dense: true,
                            title: Text(it.area),
                            subtitle: it.notes.isEmpty ? null : Text(it.notes),
                            trailing: Text(it.condition.label,
                                style: TextStyle(
                                    color: it.condition == ItemCondition.damaged
                                        ? theme.colorScheme.error
                                        : null)),
                          ),
                        if (i.notes.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(i.notes)),
                          ),
                        if (i.acknowledgedBy == null && i.createdBy != uid)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: FilledButton(
                              onPressed: () => runGuarded(
                                context,
                                (_) {},
                                () => ref
                                    .read(leasesRepositoryProvider)
                                    .acknowledgeInspection(lease.id, i.id, uid),
                              ),
                              child: const Text('Acknowledge'),
                            ),
                          ),
                      ],
                    ),
                  ),
              ]),
      ),
    ]);
  }
}

class _NewInspectionPage extends ConsumerStatefulWidget {
  const _NewInspectionPage({required this.lease, required this.uid});
  final Lease lease;
  final String uid;

  @override
  ConsumerState<_NewInspectionPage> createState() => _NewInspectionPageState();
}

class _NewInspectionPageState extends ConsumerState<_NewInspectionPage> {
  InspectionType _type = InspectionType.moveIn;
  final _notes = TextEditingController();
  final Map<String, ItemCondition> _cond = {
    for (final a in Inspection.defaultAreas) a: ItemCondition.good,
  };
  final Map<String, TextEditingController> _itemNotes = {
    for (final a in Inspection.defaultAreas) a: TextEditingController(),
  };
  bool _busy = false;

  @override
  void dispose() {
    _notes.dispose();
    for (final c in _itemNotes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final insp = Inspection(
      id: '',
      type: _type,
      createdBy: widget.uid,
      notes: _notes.text.trim(),
      items: [
        for (final a in Inspection.defaultAreas)
          InspectionItem(
              area: a, condition: _cond[a]!, notes: _itemNotes[a]!.text.trim()),
      ],
    );
    final ok = await runGuarded(
      context,
      (b) => setState(() => _busy = b),
      () => ref
          .read(leasesRepositoryProvider)
          .addInspection(widget.lease.id, insp),
    );
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New inspection')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        SegmentedButton<InspectionType>(
          segments: [
            for (final t in InspectionType.values)
              ButtonSegment(value: t, label: Text(t.label)),
          ],
          selected: {_type},
          onSelectionChanged: (s) => setState(() => _type = s.first),
        ),
        const SizedBox(height: 16),
        for (final a in Inspection.defaultAreas) ...[
          Text(a, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          SegmentedButton<ItemCondition>(
            segments: [
              for (final c in ItemCondition.values)
                ButtonSegment(value: c, label: Text(c.label)),
            ],
            selected: {_cond[a]!},
            onSelectionChanged: (s) => setState(() => _cond[a] = s.first),
          ),
          TextField(
            controller: _itemNotes[a],
            decoration: const InputDecoration(hintText: 'Notes (optional)'),
          ),
          const SizedBox(height: 14),
        ],
        TextField(
          controller: _notes,
          maxLines: 3,
          decoration: const InputDecoration(
              labelText: 'Overall notes', alignLabelWithHint: true),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Save inspection'),
        ),
      ]),
    );
  }
}
