import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/applications/data/applications_repository.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/features/applications/presentation/applications_page.dart';
import 'package:balaynimo/features/leases/presentation/create_lease_page.dart';
import 'package:balaynimo/features/messaging/presentation/chat_page.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final _dateTime = DateFormat.yMMMd().add_jm();

class ApplicationDetailsPage extends ConsumerStatefulWidget {
  const ApplicationDetailsPage({super.key, required this.applicationId});
  final String applicationId;

  @override
  ConsumerState<ApplicationDetailsPage> createState() => _State();
}

class _State extends ConsumerState<ApplicationDetailsPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, {String? done}) async {
    final ok =
        await runGuarded(context, (b) => setState(() => _busy = b), action);
    if (ok && done != null && mounted) showMessage(context, done);
  }

  Future<String?> _askText(String title, {String hint = ''}) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
            controller: c,
            maxLines: 3,
            autofocus: true,
            decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  Future<DateTime?> _pickVisitTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 10, minute: 0));
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(applicationProvider(widget.applicationId));
    final me = ref.watch(currentUserProvider).valueOrNull;
    final repo = ref.read(applicationsRepositoryProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Application')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load this application.')),
        data: (a) {
          if (a == null || me == null) {
            return const Center(child: Text('Not found.'));
          }
          final isLandlord = me.uid == a.landlordId;
          final isTenant = me.uid == a.tenantId;
          final theme = Theme.of(context);
          return ListView(padding: const EdgeInsets.all(20), children: [
            Row(children: [
              Expanded(
                child: Text(a.propertyTitle,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ),
              ApplicationStatusChip(a.status),
            ]),
            const SizedBox(height: 4),
            TextButton(
              style: TextButton.styleFrom(
                  padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
              onPressed: () => context.push('/property/${a.propertyId}'),
              child: const Text('View listing'),
            ),
            const Divider(),
            _kv('Applicant',
                '${a.tenantName}${a.tenantVerified ? ' (verified)' : ''}'),
            _kv('Rent', '${Money.peso(a.rentCentavos)} / month'),
            _kv('Move-in', Dates.short(a.moveInDate)),
            _kv('Lease', '${a.leaseMonths} months'),
            _kv('Occupants', '${a.occupants}'),
            if (a.message.isNotEmpty) _kv('Message', a.message),
            if (a.status == ApplicationStatus.rejected &&
                a.rejectReason != null)
              _kv('Reason', a.rejectReason!),
            if (isLandlord) ...[
              const SizedBox(height: 12),
              _MatchSummary(a.match),
            ],
            const SizedBox(height: 16),
            _visitSection(a,
                isLandlord: isLandlord, isTenant: isTenant, repo: repo),
            const SizedBox(height: 16),
            if (isTenant || isLandlord)
              OutlinedButton.icon(
                onPressed: () => openChat(
                  context,
                  ref,
                  tenantId: a.tenantId,
                  tenantName: a.tenantName,
                  landlordId: a.landlordId,
                  landlordName: isLandlord
                      ? me.displayName
                      : (a.landlordName.isEmpty ? 'Landlord' : a.landlordName),
                  propertyId: a.propertyId,
                  propertyTitle: a.propertyTitle,
                ),
                icon: const Icon(Icons.send_outlined),
                label: Text(isLandlord
                    ? 'Message the applicant'
                    : 'Message the landlord'),
              ),
            const SizedBox(height: 16),
            if (isTenant) ..._tenantActions(a, repo),
            if (isLandlord) ..._landlordActions(a, repo, me),
          ]);
        },
      ),
    );
  }

    Widget _visitSection(RentalApplication a,
      {required bool isLandlord,
      required bool isTenant,
      required ApplicationsRepository repo}) {
    final theme = Theme.of(context);
    final uid = isLandlord ? a.landlordId : a.tenantId;
    final involved = isLandlord || isTenant;
    final canPropose = isLandlord &&
        a.visitStatus == VisitStatus.none &&
        ApplicationRules.landlordCanProposeVisit(a);
    final canReschedule = involved && ApplicationRules.canReschedule(a);
    final canRespond = involved && ApplicationRules.canRespond(a, uid);
    final canCancel = involved && ApplicationRules.canCancelVisit(a);
    final canComplete =
        isLandlord && ApplicationRules.landlordCanCompleteVisit(a);
    if (a.visitStatus == VisitStatus.none && !canPropose) {
      return const SizedBox.shrink();
    }

    Future<void> schedule() async {
      final at = await _pickVisitTime();
      if (at == null || !mounted) return;
      final err = ApplicationRules.validateVisit(at, DateTime.now());
      if (err != null) {
        showMessage(context, err, error: true);
        return;
      }
      await _run(() => repo.proposeVisit(a.id, at, by: uid),
          done: 'Visit time sent.');
    }

    Future<void> cancel() async {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cancel this visit?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep it')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Cancel visit')),
          ],
        ),
      );
      if (yes != true || !mounted) return;
      await _run(() => repo.cancelVisit(a.id, by: uid),
          done: 'Visit cancelled.');
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Property visit', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(a.visitAt == null
              ? 'No visit scheduled yet.'
              : '${_dateTime.format(a.visitAt!)} · ${a.visitStatus.label}'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (canPropose)
              OutlinedButton(
                onPressed: _busy ? null : schedule,
                child: const Text('Propose a visit'),
              ),
            if (canRespond) ...[
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _run(() => repo.respondToVisit(a.id, accept: true),
                        done: 'Visit confirmed.'),
                child: const Text('Confirm'),
              ),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () =>
                        _run(() => repo.respondToVisit(a.id, accept: false)),
                child: const Text('Decline'),
              ),
            ],
            if (canReschedule)
              OutlinedButton(
                onPressed: _busy ? null : schedule,
                child: const Text('Reschedule'),
              ),
            if (canCancel)
              TextButton(
                onPressed: _busy ? null : cancel,
                child: const Text('Cancel visit'),
              ),
            if (canComplete)
              OutlinedButton(
                onPressed:
                    _busy ? null : () => _run(() => repo.completeVisit(a.id)),
                child: const Text('Mark visit done'),
              ),
          ]),
        ]),
      ),
    );
  }

  List<Widget> _tenantActions(
          RentalApplication a, ApplicationsRepository repo) =>
      [
        if (ApplicationRules.tenantCanWithdraw(a.status))
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _run(() => repo.withdraw(a.id),
                    done: 'Application withdrawn.'),
            child: const Text('Withdraw application'),
          ),
        if (a.status == ApplicationStatus.leased)
          FilledButton(
            onPressed: () => context.push('/leases/${a.id}'),
            child: const Text('Open lease'),
          ),
        if (a.status == ApplicationStatus.approved)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child:
                  Text('Approved! The landlord will send you a lease to sign.'),
            ),
          ),
      ];

  List<Widget> _landlordActions(
      RentalApplication a, ApplicationsRepository repo, AppUser me) {
    const gap = SizedBox(height: 10);
    return [
      if (ApplicationRules.landlordCanMove(
          a.status, ApplicationStatus.underReview))
        OutlinedButton(
          onPressed: _busy
              ? null
              : () => _run(
                  () => repo.setStatus(a.id, ApplicationStatus.underReview)),
          child: const Text('Mark as under review'),
        ),
      if (ApplicationRules.landlordCanMove(
          a.status, ApplicationStatus.approved)) ...[
        gap,
        FilledButton(
          onPressed: _busy
              ? null
              : () => _run(
                  () => repo.setStatus(a.id, ApplicationStatus.approved),
                  done: 'Application approved.'),
          child: const Text('Approve'),
        ),
      ],
      if (ApplicationRules.landlordCanMove(
          a.status, ApplicationStatus.rejected)) ...[
        gap,
        OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  final reason = await _askText('Reason for rejecting');
                  if (reason == null) return;
                  await _run(() => repo.setStatus(
                      a.id, ApplicationStatus.rejected,
                      rejectReason: reason));
                },
          child: const Text('Reject'),
        ),
      ],
      if (a.status == ApplicationStatus.approved) ...[
        gap,
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => CreateLeasePage(application: a))),
          icon: const Icon(Icons.description_outlined),
          label: const Text('Create lease'),
        ),
      ],
      if (a.status == ApplicationStatus.leased) ...[
        gap,
        FilledButton(
          onPressed: () => context.push('/leases/${a.id}'),
          child: const Text('Open lease'),
        ),
      ],
    ];
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 100,
              child: Text(k, style: Theme.of(context).textTheme.bodySmall)),
          Expanded(child: Text(v)),
        ]),
      );
}

class _MatchSummary extends StatelessWidget {
  const _MatchSummary(this.m);
  final MatchSnapshot m;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Applicant fit', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: _stat(theme, '${m.compatibility}%', 'Compatibility')),
            Expanded(child: _stat(theme, '${m.suitability}', 'Suitability')),
          ]),
          for (final d in m.dealBreakers)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                Icon(Icons.warning_amber_rounded,
                    size: 18, color: theme.colorScheme.error),
                const SizedBox(width: 6),
                Expanded(
                    child: Text(d,
                        style: TextStyle(color: theme.colorScheme.error))),
              ]),
            ),
        ]),
      ),
    );
  }

  Widget _stat(ThemeData t, String v, String l) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(v,
              style: t.textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          Text(l, style: t.textTheme.bodySmall),
        ],
      );
}
