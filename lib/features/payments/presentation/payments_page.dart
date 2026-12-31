import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/payments/data/payments_repository.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Rent schedule, move-in payments and receipts for one lease.
/// Tenants pay here (GCash / Maya through PayMongo checkout); landlords see
/// what has been collected and what is overdue.
class PaymentsPage extends ConsumerStatefulWidget {
  const PaymentsPage({super.key, required this.leaseId});
  final String leaseId;

  @override
  ConsumerState<PaymentsPage> createState() => _PaymentsPageState();
}

class _PaymentsPageState extends ConsumerState<PaymentsPage> {
  bool _busy = false;

  Future<void> _pay(PaymentType type, {String? period}) async {
    final me = ref.read(currentUserProvider).valueOrNull;
    if (me == null) return;
    final method = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('DEMO payment: no real money'),
        children: [
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'gcash'),
              child: const Text('Pay with GCash (demo)')),
          SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 'maya'),
              child: const Text('Pay with Maya (demo)')),
        ],
      ),
    );
    if (method == null || !mounted) return;
    final ok = await runGuarded(
        context,
        (b) => setState(() => _busy = b),
        () => FirebaseFirestore.instance.collection('payment_requests').add({
              'userId': me.uid,
              'leaseId': widget.leaseId,
              'type': type.key,
              'period': period,
              'method': method,
              'createdAt': Timestamp.now(),
            }));
    if (ok && mounted) {
      showMessage(context, 'Demo payment sent. It will show as paid shortly.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final leaseAsync = ref.watch(leaseProvider(widget.leaseId));
    final paysAsync = ref.watch(leasePaymentsProvider(widget.leaseId));
    return Scaffold(
      appBar: AppBar(title: const Text('Payments')),
      body: leaseAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load this lease.')),
        data: (lease) {
          if (lease == null || me == null) {
            return const Center(child: Text('Not found.'));
          }
          final isTenant = me.uid == lease.tenantId;
          final payments = paysAsync.valueOrNull ?? const <Payment>[];
          final active = lease.status == LeaseStatus.active ||
              lease.status == LeaseStatus.renewalRequested ||
              lease.status == LeaseStatus.terminationRequested;
          final schedule =
              PaymentRules.buildSchedule(lease, payments, DateTime.now());
          return ListView(padding: const EdgeInsets.all(16), children: [
            _Summary(lease: lease, payments: payments, schedule: schedule),
            const SizedBox(height: 16),
            if (!active)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(14),
                  child: Text(
                      'Payments open once both parties have signed the lease.'),
                ),
              ),
            _section(context, 'Move-in payments'),
            for (final t in const [PaymentType.deposit, PaymentType.advance])
              _MoveInTile(
                lease: lease,
                type: t,
                payment: payments
                    .where((p) => p.id == PaymentRules.paymentId(lease.id, t))
                    .firstOrNull,
                canPay: isTenant && active && !_busy,
                onPay: () => _pay(t),
              ),
            const SizedBox(height: 16),
            _section(context, 'Monthly rent'),
            for (final p in schedule)
              _PeriodTile(
                period: p,
                canPay: isTenant && active && !_busy && p.payable,
                onPay: () => _pay(PaymentType.rent, period: p.key),
              ),
          ]);
        },
      ),
    );
  }

  Widget _section(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );
}

class _Summary extends StatelessWidget {
  const _Summary(
      {required this.lease, required this.payments, required this.schedule});
  final Lease lease;
  final List<Payment> payments;
  final List<RentPeriod> schedule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overdue = PaymentRules.totalOutstanding(schedule);
    Widget stat(String v, String l, {Color? color}) => Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800, color: color)),
            Text(l, style: theme.textTheme.bodySmall),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(lease.propertyTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          Row(children: [
            stat(Money.peso(PaymentRules.totalPaid(payments)), 'Total paid'),
            stat(Money.peso(overdue), 'Overdue',
                color: overdue > 0 ? theme.colorScheme.error : null),
          ]),
        ]),
      ),
    );
  }
}

class _MoveInTile extends StatelessWidget {
  const _MoveInTile({
    required this.lease,
    required this.type,
    required this.payment,
    required this.canPay,
    required this.onPay,
  });
  final Lease lease;
  final PaymentType type;
  final Payment? payment;
  final bool canPay;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final amount = type == PaymentType.deposit
        ? lease.depositCentavos
        : lease.advanceCentavos;
    if (amount <= 0) return const SizedBox.shrink();
    final paid = payment?.isPaid ?? false;
    return Card(
      child: ListTile(
        title: Text(type.label),
        subtitle:
            Text(paid ? 'Paid · ${payment!.methodLabel}' : Money.peso(amount)),
        trailing: paid
            ? TextButton(
                onPressed: () => showReceipt(context, payment!),
                child: const Text('Receipt'))
            : FilledButton(
                onPressed: canPay ? onPay : null,
                child: Text('Pay ${Money.peso(amount)}')),
      ),
    );
  }
}

class _PeriodTile extends StatelessWidget {
  const _PeriodTile(
      {required this.period, required this.canPay, required this.onPay});
  final RentPeriod period;
  final bool canPay;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    final p = period;
    final (label, color) = switch (p.status) {
      PeriodStatus.paid => ('Paid', Colors.green),
      PeriodStatus.covered => ('Covered by advance', Colors.teal),
      PeriodStatus.upcoming => ('Upcoming', Colors.grey),
      PeriodStatus.due => ('Due', Colors.orange),
      PeriodStatus.overdue => ('Overdue', Colors.red),
    };
    return Card(
      child: ListTile(
        title: Text(DateFormat.yMMMM().format(p.dueDate)),
        subtitle: Text.rich(TextSpan(children: [
          TextSpan(text: 'Due ${Dates.short(p.dueDate)} · '),
          TextSpan(
              text: label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          if (p.lateFeeCentavos > 0)
            TextSpan(
                text: ' · incl. ${Money.peso(p.lateFeeCentavos)} late fee'),
        ])),
        trailing: p.status == PeriodStatus.paid && p.payment != null
            ? TextButton(
                onPressed: () => showReceipt(context, p.payment!),
                child: const Text('Receipt'))
            : p.payable
                ? FilledButton(
                    onPressed: canPay ? onPay : null,
                    child: Text(Money.peso(p.amountDueCentavos)))
                : null,
      ),
    );
  }
}

/// Receipt for a paid payment (shown to both tenant and landlord).
Future<void> showReceipt(BuildContext context, Payment p) {
  final theme = Theme.of(context);
  final fmt = DateFormat.yMMMd().add_jm();
  Widget row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(
              width: 110, child: Text(k, style: theme.textTheme.bodySmall)),
          Expanded(child: Text(v)),
        ]),
      );
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Payment receipt',
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(p.receiptNo ?? 'Receipt number pending',
                  style: theme.textTheme.bodySmall),
              const Divider(height: 24),
              row('For', p.title),
              row('Property', p.propertyTitle),
              row('Paid by', p.tenantName),
              row('Paid to', p.landlordName),
              row('Method', p.methodLabel),
              if (p.paidAt != null) row('Date', fmt.format(p.paidAt!)),
              if (p.lateFeeCentavos > 0)
                row('Includes', '${Money.peso(p.lateFeeCentavos)} late fee'),
              const Divider(height: 24),
              Row(children: [
                const Expanded(child: Text('Total')),
                Text(Money.peso(p.amountCentavos),
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 8),
              Text(
                  'Demo payment. No real money was moved. Not an official receipt.',
                  style: theme.textTheme.bodySmall),
            ]),
      ),
    ),
  );
}

/// Chronological list of every payment the user made or received.
class PaymentHistoryPage extends ConsumerWidget {
  const PaymentHistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPaymentsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Payment history')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load payments.')),
        data: (all) {
          final items = all.where((p) => p.isPaid).toList()
            ..sort((a, b) =>
                (b.paidAt ?? DateTime(0)).compareTo(a.paidAt ?? DateTime(0)));
          if (items.isEmpty) {
            return const Center(child: Text('No payments yet.'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: items.length + 1,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              if (i == 0) {
                return Text(
                    'Total: ${Money.peso(PaymentRules.totalPaid(items))}',
                    style: Theme.of(context).textTheme.titleMedium);
              }
              final p = items[i - 1];
              return Card(
                child: ListTile(
                  title: Text(p.title),
                  subtitle: Text(
                      '${p.propertyTitle} · ${p.paidAt == null ? '' : Dates.short(p.paidAt!)} · ${p.methodLabel}'),
                  trailing: Text(Money.peso(p.amountCentavos),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  onTap: () => showReceipt(context, p),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
