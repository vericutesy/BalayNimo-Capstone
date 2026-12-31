import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/admin/presentation/admin_charts.dart';
import 'package:balaynimo/features/moderation/data/moderation_repository.dart';
import 'package:balaynimo/features/moderation/domain/moderation.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/features/property/presentation/property_details_page.dart';
import 'package:balaynimo/features/reviews/domain/review.dart';
import 'package:balaynimo/features/reviews/presentation/review_widgets.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

// ---------------------------------------------------------------- overview

class AdminOverviewTab extends ConsumerWidget {
  const AdminOverviewTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(systemStatsProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(systemStatsProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [
          Padding(
              padding: const EdgeInsets.all(24),
              child: SelectableText('Overview error: $e')),
        ]),
        data: (s) {
          final theme = Theme.of(context);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Card(
              color: s.needsAttention == 0
                  ? theme.colorScheme.secondaryContainer
                  : theme.colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  s.needsAttention == 0
                      ? 'Nothing is waiting for you.'
                      : '${s.needsAttention} item${s.needsAttention == 1 ? '' : 's'} waiting: '
                          '${s.pendingVerifications} verifications, ${s.pendingListings} listings, '
                          '${s.openReports} reports, ${s.openFlags} fraud flags, ${s.openAppeals} appeals.',
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 10, runSpacing: 10, children: [
              _Stat('Users', '${s.users}',
                  note: '${s.tenants} tenants, ${s.landlords} landlords'),
              _Stat('Suspended', '${s.suspendedUsers}'),
              _Stat('Active listings', '${s.activeListings}'),
              _Stat('Active leases', '${s.activeLeases}'),
              _Stat('Paid, last 30 days', Money.peso(s.paidLast30DaysCentavos)),
              const SizedBox(height: 12),
              AdminCharts(s),
            ]),
            const SizedBox(height: 12),
            Text('Counts are read live from Firestore. Pull down to refresh.',
                style: theme.textTheme.bodySmall),
          ]);
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.title, this.value, {this.note});
  final String title;
  final String value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, color) = switch (title) {
      'Users' => (Icons.people_outline, const Color(0xFF4F6BED)),
      'Suspended' => (Icons.block, const Color(0xFFE75AAE)),
      'Active listings' => (Icons.home_work_outlined, const Color(0xFF3AA6F2)),
      'Active leases' => (Icons.description_outlined, const Color(0xFF8B6CEF)),
      _ => (Icons.payments_outlined, const Color(0xFF2FB47C)),
    };
    final width = MediaQuery.sizeOf(context).width;
    return SizedBox(
      width: width > 900 ? 220 : 160,
      height: 170,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.15),
                child: Icon(icon, color: color)),
            const SizedBox(height: 10),
            Text(title, style: theme.textTheme.bodyMedium),
            Text(value,
                style: theme.textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
            if (note != null)
              Text(note!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- moderation

class AdminModerationTab extends ConsumerWidget {
  const AdminModerationTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(openReportsProvider);
    final flags = ref.watch(openFlagsProvider);
    final appeals = ref.watch(openAppealsProvider);
    final theme = Theme.of(context);

    Widget section<T>(
        String title, AsyncValue<List<T>> async, Widget Function(T) card) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 6),
          child: Text(
              '$title${async.valueOrNull == null ? '' : ' (${async.valueOrNull!.length})'}',
              style: theme.textTheme.titleMedium),
        ),
        async.when(
          loading: () => const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator())),
          error: (_, __) => const Text('Could not load.'),
          data: (items) => items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('Nothing open.'))
              : Column(children: [for (final i in items) card(i)]),
        ),
      ]);
    }

    return ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          section<FraudFlag>('Fraud flags', flags, (f) => _FlagCard(f)),
          section<Report>('Reports', reports, (r) => _ReportCard(r)),
          section<Review>('Review appeals', appeals, (r) => _AppealCard(r)),
        ]);
  }
}

Future<String?> _askNote(BuildContext context, String title) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        maxLines: 3,
        maxLength: ReportRules.maxResolution,
        autofocus: true,
        decoration:
            const InputDecoration(hintText: 'Note for the record (optional)'),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Confirm')),
      ],
    ),
  );
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard(this.r);
  final Report r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(currentUserProvider).valueOrNull;
    final theme = Theme.of(context);

    Future<void> act(bool dismiss) async {
      final note = await _askNote(
          context, dismiss ? 'Dismiss this report' : 'Mark as resolved');
      if (note == null || admin == null || !context.mounted) return;
      await runGuarded(
        context,
        (_) {},
        () => ref
            .read(moderationRepositoryProvider)
            .resolveReport(r, adminId: admin.uid, dismiss: dismiss, note: note),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Chip(
                label: Text(r.targetType.label),
                visualDensity: VisualDensity.compact),
            const SizedBox(width: 8),
            Expanded(
                child: Text(r.reason.label, style: theme.textTheme.titleSmall)),
          ]),
          Text(r.targetTitle.isEmpty ? r.targetId : r.targetTitle),
          Text(
              'Reported by ${r.reporterName}${r.createdAt == null ? '' : ' on ${Dates.short(r.createdAt!)}'}',
              style: theme.textTheme.bodySmall),
          if (r.details.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(r.details)
          ],
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (r.targetType == ReportTarget.property)
              TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) =>
                            PropertyDetailsPage(propertyId: r.targetId))),
                child: const Text('Open listing'),
              ),
            TextButton(
                onPressed: () => act(true), child: const Text('Dismiss')),
            FilledButton(
                onPressed: () => act(false), child: const Text('Resolve')),
          ]),
          if (r.targetType == ReportTarget.user)
            Text('To act on a user, suspend them from the Users tab.',
                style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}

class _FlagCard extends ConsumerWidget {
  const _FlagCard(this.f);
  final FraudFlag f;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(currentUserProvider).valueOrNull;
    final theme = Theme.of(context);

    Future<void> act(bool confirmed) async {
      if (admin == null) return;
      await runGuarded(
        context,
        (_) {},
        () => ref
            .read(moderationRepositoryProvider)
            .resolveFlag(f, adminId: admin.uid, confirmed: confirmed),
      );
    }

    return Card(
      color: f.isHigh ? theme.colorScheme.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(f.isHigh ? Icons.report : Icons.warning_amber_rounded),
            const SizedBox(width: 8),
            Expanded(child: Text(f.title, style: theme.textTheme.titleSmall)),
            Text('Risk ${f.score}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          for (final s in f.signals)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text('+${s.points}  ${s.detail}'),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            if (f.targetType == ReportTarget.property)
              TextButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) =>
                            PropertyDetailsPage(propertyId: f.targetId))),
                child: const Text('Open listing'),
              ),
            TextButton(onPressed: () => act(false), child: const Text('Clear')),
            FilledButton(
                onPressed: () => act(true), child: const Text('Confirm fraud')),
          ]),
          Text(
              'Flags are hints from simple rules, not verdicts. Reject or deactivate a confirmed listing from its page.',
              style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}

class _AppealCard extends ConsumerWidget {
  const _AppealCard(this.r);
  final Review r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admin = ref.watch(currentUserProvider).valueOrNull;

    Future<void> act(bool uphold) async {
      if (admin == null) return;
      await runGuarded(
        context,
        (_) {},
        () => ref
            .read(moderationRepositoryProvider)
            .resolveAppeal(r, adminId: admin.uid, uphold: uphold),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          StarRow(r.rating.toDouble()),
          Text(
              '${r.reviewerName} about the ${r.revieweeRole.key} on ${r.propertyTitle}',
              style: Theme.of(context).textTheme.bodySmall),
          if (r.comment.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 6), child: Text(r.comment)),
          const Divider(height: 20),
          Text('Appeal: ${r.appeal?.reason ?? ''}'),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            TextButton(
                onPressed: () => act(false), child: const Text('Keep review')),
            FilledButton(
                onPressed: () => act(true), child: const Text('Hide review')),
          ]),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------ transactions

final _paymentFilterProvider = StateProvider.autoDispose<TransactionFilter>(
    (ref) => TransactionFilter.all);

class AdminPaymentsTab extends ConsumerWidget {
  const AdminPaymentsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recentPaymentsProvider);
    final filter = ref.watch(_paymentFilterProvider);
    final theme = Theme.of(context);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => const Center(child: Text('Could not load payments.')),
      data: (all) {
        final now = DateTime.now();
        final s = TransactionRules.summarize(all, now);
        final shown = TransactionRules.newestFirst(
            all.where((p) => TransactionRules.matches(p, filter, now)));
        return ListView(padding: const EdgeInsets.all(16), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Latest ${s.count} transactions',
                        style: theme.textTheme.titleSmall),
                    const SizedBox(height: 6),
                    Text(
                        'Paid ${Money.peso(s.paidCentavos)} (${s.paidCount}), late fees ${Money.peso(s.lateFeeCentavos)}'),
                    Text(
                        '${s.pendingCount} pending, ${s.stuckCount} stuck over 24 h, ${s.failedCount} failed',
                        style: TextStyle(
                            color: s.stuckCount > 0
                                ? theme.colorScheme.error
                                : null)),
                    for (final e in s.byMethod.entries)
                      Text('${e.key}: ${Money.peso(e.value)}'),
                  ]),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final f in TransactionFilter.values)
              ChoiceChip(
                label: Text(f.name),
                selected: filter == f,
                onSelected: (_) =>
                    ref.read(_paymentFilterProvider.notifier).state = f,
              ),
          ]),
          const SizedBox(height: 8),
          if (shown.isEmpty)
            const Padding(
                padding: EdgeInsets.all(16), child: Text('Nothing here.')),
          for (final p in shown)
            _PaymentTile(p, stuck: TransactionRules.isStuck(p, now)),
          const SizedBox(height: 8),
          Text(
              'Read-only. Payments are written by the payment provider webhook, never by the app.',
              style: theme.textTheme.bodySmall),
        ]);
      },
    );
  }
}

class _PaymentTile extends StatelessWidget {
  const _PaymentTile(this.p, {required this.stuck});
  final Payment p;
  final bool stuck;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        title: Text('${p.title} - ${Money.peso(p.amountCentavos)}'),
        subtitle: Text(
            '${p.tenantName} to ${p.landlordName}\n${p.propertyTitle}'
            '${p.createdAt == null ? '' : ' - ${Dates.short(p.createdAt!)}'}'
            '${p.receiptNo == null ? '' : '\nReceipt ${p.receiptNo}'}'),
        isThreeLine: true,
        trailing:
            Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(stuck ? 'Stuck' : p.status.label,
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: stuck || p.status == PaymentStatus.failed
                      ? theme.colorScheme.error
                      : null)),
          if (p.isPaid) Text(p.methodLabel, style: theme.textTheme.bodySmall),
        ]),
      ),
    );
  }
}
