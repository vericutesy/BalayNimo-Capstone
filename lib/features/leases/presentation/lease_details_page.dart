import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/leases/presentation/inspections_section.dart';
import 'package:balaynimo/features/leases/presentation/leases_page.dart';
import 'package:balaynimo/features/moderation/domain/moderation.dart';
import 'package:balaynimo/features/moderation/presentation/report_dialog.dart';
import 'package:balaynimo/features/reviews/presentation/review_widgets.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:balaynimo/features/leases/presentation/settlement_page.dart';

class LeaseDetailsPage extends ConsumerStatefulWidget {
  const LeaseDetailsPage({super.key, required this.leaseId});
  final String leaseId;

  @override
  ConsumerState<LeaseDetailsPage> createState() => _State();
}

class _State extends ConsumerState<LeaseDetailsPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    final ok =
        await runGuarded(context, (b) => setState(() => _busy = b), action);
    if (ok && done != null && mounted) showMessage(context, done);
  }

  Future<String?> _askReason(String title) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, maxLines: 3, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(leaseProvider(widget.leaseId));
    final me = ref.watch(currentUserProvider).valueOrNull;
    final repo = ref.read(leasesRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Lease')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load this lease.')),
        data: (l) {
          if (l == null || me == null) {
            return const Center(child: Text('Not found.'));
          }
          final now = DateTime.now();
          final status = LeaseRules.effectiveStatus(l, now);
          final theme = Theme.of(context);
          final due = status == LeaseStatus.active
              ? LeaseRules.nextDueDate(l, now)
              : null;
          return ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              Expanded(
                child: Text(l.propertyTitle,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              LeaseStatusChip(status),
            ]),
            const Divider(height: 28),
            _kv('Landlord', l.landlordName),
            _kv('Tenant', l.tenantName),
            _kv('Term',
                '${Dates.short(l.startDate)} to ${Dates.short(l.endDate)}'),
            if (status == LeaseStatus.active)
              _kv('Time left', '${LeaseRules.daysRemaining(l, now)} days'),
            _kv('Rent',
                '${Money.peso(l.rentCentavos)} / month, due day ${l.paymentDueDay}'),
            if (due != null) _kv('Next due', Dates.short(due)),
            _kv('Deposit', Money.peso(l.depositCentavos)),
            _kv('Advance', Money.peso(l.advanceCentavos)),
            _kv('Move-in cost', Money.peso(l.moveInCostCentavos)),
            const SizedBox(height: 12),
            Text('Terms', style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(l.terms.isEmpty ? 'No additional terms.' : l.terms),
            const SizedBox(height: 16),
            _signatures(l),
            const SizedBox(height: 16),
            if (l.fullySigned)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FilledButton.icon(
                  onPressed: () => context.push('/leases/${l.id}/payments'),
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Payments and receipts'),
                ),
              ),
            if (status == LeaseStatus.terminated ||
                status == LeaseStatus.expired)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => SettlementPage(lease: l))),
                  icon: const Icon(Icons.calculate_outlined),
                  label: const Text('Final settlement'),
                ),
              ),
            ..._actions(l, me.uid, repo, now),
            if (l.fullySigned) ...[
              const SizedBox(height: 16),
              LeaseReviewSection(lease: l, uid: me.uid, name: me.displayName),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => showReportDialog(context, ref,
                      type: ReportTarget.dispute,
                      targetId: l.id,
                      targetTitle: l.propertyTitle,
                      leaseId: l.id),
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text('Report a problem with this lease'),
                ),
              ),
            ],
            if (l.status.isLive ||
                l.status == LeaseStatus.terminated ||
                status == LeaseStatus.expired) ...[
              const SizedBox(height: 24),
              InspectionsSection(lease: l, uid: me.uid),
            ],
          ]);
        },
      ),
    );
  }

  Widget _signatures(Lease l) {
    Widget row(String who, DateTime? at) => Row(children: [
          Icon(at == null ? Icons.radio_button_unchecked : Icons.check_circle,
              size: 20, color: at == null ? null : Colors.green),
          const SizedBox(width: 8),
          Text(at == null
              ? '$who: not signed yet'
              : '$who signed ${Dates.short(at)}'),
        ]);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          row('Landlord', l.landlordSignedAt),
          const SizedBox(height: 6),
          row('Tenant', l.tenantSignedAt),
        ]),
      ),
    );
  }

  List<Widget> _actions(
      Lease l, String uid, LeasesRepository repo, DateTime now) {
    const gap = SizedBox(height: 10);
    final r = l.request;
    return [
      if (LeaseRules.canSign(l, uid))
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _run(() => repo.sign(l, uid), done: 'Signed.'),
          icon: const Icon(Icons.draw_outlined),
          label: const Text('Agree and sign'),
        ),
      if (r != null) ...[
        Card(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Text(r.kind == LeaseRequestKind.renewal
                ? 'Renewal requested until ${r.proposedEndDate == null ? '-' : Dates.short(r.proposedEndDate!)}.'
                    '${r.reason.isEmpty ? '' : '\n${r.reason}'}'
                : 'Early termination requested: ${r.reason}'),
          ),
        ),
        if (LeaseRules.canResolveRequest(l, uid)) ...[
          gap,
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _run(() => repo.resolveRequest(l, accept: false)),
                child: const Text('Decline'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() => repo.resolveRequest(l, accept: true),
                        done: 'Request accepted.'),
                child: const Text('Accept'),
              ),
            ),
          ]),
        ],
      ],
      if (LeaseRules.canRequestRenewal(l, uid, now)) ...[
        gap,
        OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  final months = await _pickRenewalMonths();
                  if (months == null) return;
                  await _run(
                    () => repo.requestRenewal(l, uid,
                        proposedEnd: LeaseRules.addMonths(l.endDate, months)),
                    done: 'Renewal requested.',
                  );
                },
          child: const Text('Request renewal'),
        ),
      ],
      if (LeaseRules.canRequestTermination(l, uid)) ...[
        gap,
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  final reason = await _askReason('Why end the lease early?');
                  if (reason == null) return;
                  await _run(
                      () => repo.requestTermination(l, uid, reason: reason),
                      done: 'Termination requested.');
                },
          child: const Text('Request early termination'),
        ),
      ],
    ];
  }

  Future<int?> _pickRenewalMonths() => showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Extend by'),
          children: [
            for (final m in const [3, 6, 12, 24])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, m),
                child: Text('$m months'),
              ),
          ],
        ),
      );

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 110,
              child: Text(k, style: Theme.of(context).textTheme.bodySmall)),
          Expanded(child: Text(v)),
        ]),
      );
}
