import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/payments/data/payments_repository.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final settlementProvider = StreamProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, leaseId) => FirebaseFirestore
        .instance
        .collection('settlements')
        .doc(leaseId)
        .snapshots()
        .map((d) => d.data()));

int _cents(String text) =>
    ((double.tryParse(text.replaceAll(',', '').trim()) ?? 0) * 100).round();

class SettlementPage extends ConsumerStatefulWidget {
  const SettlementPage({super.key, required this.lease});
  final Lease lease;

  @override
  ConsumerState<SettlementPage> createState() => _SettlementPageState();
}

class _SettlementPageState extends ConsumerState<SettlementPage> {
  final _deposit = TextEditingController();
  final _unpaid = TextEditingController();
  final _late = TextEditingController();
  final _damages = TextEditingController(text: '0');
  final _note = TextEditingController();
  bool _filled = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_deposit, _unpaid, _late, _damages, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _prefill(List<Payment> payments) {
    if (_filled) return;
    _filled = true;
    final now = DateTime.now();
    final owed = PaymentRules.buildSchedule(widget.lease, payments, now).where(
        (p) =>
            (p.status == PeriodStatus.due ||
                p.status == PeriodStatus.overdue) &&
            !p.dueDate.isAfter(now));
    String pesos(int c) => (c / 100).toStringAsFixed(2);
    _deposit.text = pesos(widget.lease.depositCentavos);
    _unpaid.text = pesos(owed.fold(0, (a, p) => a + p.rentCentavos));
    _late.text = pesos(owed.fold(0, (a, p) => a + p.lateFeeCentavos));
  }

  int get _refund =>
      _cents(_deposit.text) -
      _cents(_unpaid.text) -
      _cents(_late.text) -
      _cents(_damages.text);

  Future<void> _save() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Save settlement?'),
        content: const Text('It cannot be changed after saving.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await FirebaseFirestore.instance
          .collection('settlements')
          .doc(widget.lease.id)
          .set({
        'landlordId': widget.lease.landlordId,
        'tenantId': widget.lease.tenantId,
        'deposit': _cents(_deposit.text),
        'unpaid': _cents(_unpaid.text),
        'lateFees': _cents(_late.text),
        'damages': _cents(_damages.text),
        'refund': _refund,
        'note': _note.text.trim(),
        'createdAt': Timestamp.now(),
      });
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Could not save the settlement.', error: true);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _row(String label, int cents) => ListTile(
        dense: true,
        title: Text(label),
        trailing: Text(Money.peso(cents)),
      );

  Widget _result(int refund) => ListTile(
        title: Text(refund < 0 ? 'Tenant still owes' : 'Refund to tenant',
            style: const TextStyle(fontWeight: FontWeight.w800)),
        trailing: Text(Money.peso(refund.abs()),
            style: const TextStyle(fontWeight: FontWeight.w800)),
      );

  Widget _field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: '$label (₱)'),
          onChanged: (_) => setState(() {}),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final saved = ref.watch(settlementProvider(widget.lease.id));
    final payments = ref.watch(leasePaymentsProvider(widget.lease.id));
    return Scaffold(
      appBar: AppBar(title: const Text('Final settlement')),
      body: saved.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load the settlement.')),
        data: (s) {
          if (s != null) {
            return ListView(padding: const EdgeInsets.all(20), children: [
              _row('Deposit', s['deposit'] as int),
              _row('Unpaid rent', -(s['unpaid'] as int)),
              _row('Late fees', -(s['lateFees'] as int)),
              _row('Repair damages', -(s['damages'] as int)),
              const Divider(),
              _result(s['refund'] as int),
              if ((s['note'] as String).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Note: ${s['note']}'),
                ),
            ]);
          }
          if (me?.uid != widget.lease.landlordId) {
            return const Center(
                child: Text('Your landlord has not recorded it yet.'));
          }
          if (payments.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }
          _prefill(payments.valueOrNull ?? const []);
          return ListView(padding: const EdgeInsets.all(20), children: [
            const Text('Check every amount before saving.'),
            const SizedBox(height: 16),
            _field(_deposit, 'Deposit held'),
            _field(_unpaid, 'Unpaid rent'),
            _field(_late, 'Late fees'),
            _field(_damages, 'Repair damages'),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            _result(_refund),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: const Text('Save settlement'),
            ),
          ]);
        },
      ),
    );
  }
}