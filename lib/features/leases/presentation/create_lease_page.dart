import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

const kDefaultLeaseTerms = '''
1. The tenant shall pay the monthly rent on or before the due day.
2. The security deposit is held for the duration of the lease and refunded after move-out inspection, less documented damages or unpaid dues.
3. The tenant shall keep the unit in good condition and shall not sublease without written consent.
4. Either party may request early termination through the app; the other party must agree.
5. This lease is a summary of agreed terms; the parties may sign a separate notarized contract.''';

/// Landlord drafts the lease from an approved application. The tenant then
/// reviews and both parties sign inside the app.
class CreateLeasePage extends ConsumerStatefulWidget {
  const CreateLeasePage({super.key, required this.application});
  final RentalApplication application;

  @override
  ConsumerState<CreateLeasePage> createState() => _CreateLeasePageState();
}

class _CreateLeasePageState extends ConsumerState<CreateLeasePage> {
  late DateTime _start = widget.application.moveInDate;
  late final TextEditingController _rent = TextEditingController(
      text: '${(widget.application.rentCentavos / 100).round()}');
  final _deposit = TextEditingController();
  final _advance = TextEditingController();
  late final TextEditingController _months =
      TextEditingController(text: '${widget.application.leaseMonths}');
  final _dueDay = TextEditingController(text: '1');
  final _terms = TextEditingController(text: kDefaultLeaseTerms);
  bool _busy = false;
  bool _seeded = false;

  @override
  void dispose() {
    for (final c in [_rent, _deposit, _advance, _months, _dueDay, _terms]) {
      c.dispose();
    }
    super.dispose();
  }

  void _seedFromProperty() {
    final p =
        ref.read(propertyProvider(widget.application.propertyId)).valueOrNull;
    if (p == null || _seeded) return;
    _seeded = true;
    final rent = widget.application.rentCentavos;
    _deposit.text = '${(rent * p.depositMonths / 100).round()}';
    _advance.text = '${(rent * p.advanceMonths / 100).round()}';
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _start.isBefore(now) ? now : _start,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _start = d);
  }

  Future<void> _create() async {
    final me = ref.read(currentUserProvider).valueOrNull;
    final a = widget.application;
    if (me == null) return;
    final months = int.tryParse(_months.text.trim()) ?? 0;
    if (months < 1) {
      showMessage(context, 'Enter the lease length in months.', error: true);
      return;
    }
    final lease = Lease(
      id: a.id,
      propertyId: a.propertyId,
      propertyTitle: a.propertyTitle,
      landlordId: me.uid,
      landlordName: me.displayName,
      tenantId: a.tenantId,
      tenantName: a.tenantName,
      rentCentavos: Money.parsePesos(_rent.text) ?? 0,
      depositCentavos: Money.parsePesos(_deposit.text) ?? 0,
      advanceCentavos: Money.parsePesos(_advance.text) ?? 0,
      startDate: DateTime(_start.year, _start.month, _start.day),
      endDate: LeaseRules.endDateFor(
          DateTime(_start.year, _start.month, _start.day), months),
      paymentDueDay: int.tryParse(_dueDay.text.trim()) ?? 0,
      terms: _terms.text.trim(),
    );
    final ok = await runGuarded(context, (b) => setState(() => _busy = b),
        () => ref.read(leasesRepositoryProvider).createFromApplication(lease));
    if (ok && mounted) {
      showMessage(context, 'Lease created. Sign it to activate.');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(propertyProvider(widget.application.propertyId), (_, __) {
      if (!_seeded) setState(_seedFromProperty);
    });
    _seedFromProperty();
    final months = int.tryParse(_months.text.trim()) ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Create lease')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(
            '${widget.application.propertyTitle} · ${widget.application.tenantName}',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 16),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: const Text('Start date'),
          subtitle: Text(Dates.short(_start)),
          trailing:
              TextButton(onPressed: _pickStart, child: const Text('Change')),
        ),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _months,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Length (months)'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _dueDay,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'Rent due day', helperText: '1-28 of each month'),
            ),
          ),
        ]),
        if (months > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                'Ends ${Dates.short(LeaseRules.endDateFor(DateTime(_start.year, _start.month, _start.day), months))}',
                style: Theme.of(context).textTheme.bodySmall),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _rent,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Monthly rent (PHP)'),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _deposit,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Deposit (PHP)'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _advance,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Advance (PHP)'),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: _terms,
          maxLines: 10,
          decoration: const InputDecoration(
              labelText: 'Terms and conditions', alignLabelWithHint: true),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _create,
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Create lease'),
        ),
      ]),
    );
  }
}
