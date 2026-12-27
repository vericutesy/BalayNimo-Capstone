import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/moderation/data/moderation_repository.dart';
import 'package:balaynimo/features/moderation/domain/moderation.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// Lets any signed-in user report a listing, a person, a review or a lease problem to the admins.
Future<void> showReportDialog(
  BuildContext context,
  WidgetRef ref, {
  required ReportTarget type,
  required String targetId,
  required String targetTitle,
  String? leaseId,
}) async {
  final me = ref.read(currentUserProvider).valueOrNull;
  if (me == null) return;
  final result = await showDialog<({ReportReason reason, String details})>(
    context: context,
    builder: (_) => _ReportDialog(
      title: type == ReportTarget.dispute
          ? 'Report a problem with this lease'
          : 'Report ${type.label.toLowerCase()}',
      reporterId: me.uid,
      type: type,
      targetId: targetId,
    ),
  );
  if (result == null || !context.mounted) return;
  final ok = await runGuarded(
    context,
    (_) {},
    () => ref.read(moderationRepositoryProvider).submitReport(
          reporterId: me.uid,
          reporterName: me.displayName,
          type: type,
          targetId: targetId,
          targetTitle: targetTitle,
          reason: result.reason,
          details: result.details,
          leaseId: leaseId,
        ),
  );
  if (ok && context.mounted) {
    showMessage(context, 'Thanks. An admin will look into it.');
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({
    required this.title,
    required this.reporterId,
    required this.type,
    required this.targetId,
  });
  final String title;
  final String reporterId;
  final ReportTarget type;
  final String targetId;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  ReportReason? _reason;
  final _details = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RadioGroup<ReportReason>(
                  groupValue: _reason,
                  onChanged: (v) => setState(() => _reason = v),
                  child: Column(children: [
                    for (final r in ReportReason.values)
                      RadioListTile<ReportReason>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(r.label),
                        value: r,
                      ),
                  ]),
                ),
                TextField(
                  controller: _details,
                  maxLines: 3,
                  maxLength: ReportRules.maxDetails,
                  decoration: const InputDecoration(
                      hintText:
                          'What happened? (optional unless "Something else")'),
                ),
                if (_error != null)
                  Text(_error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                const SizedBox(height: 4),
                Text(
                    'You can report each item once. Reports are private to the admins.',
                    style: Theme.of(context).textTheme.bodySmall),
              ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final e = ReportRules.validate(
                reporterId: widget.reporterId,
                type: widget.type,
                targetId: widget.targetId,
                reason: _reason,
                details: _details.text,
              );
              if (e != null) {
                setState(() => _error = e);
                return;
              }
              Navigator.pop(
                  context, (reason: _reason!, details: _details.text.trim()));
            },
            child: const Text('Send report'),
          ),
        ],
      );
}
