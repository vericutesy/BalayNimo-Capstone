import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/applications/data/applications_repository.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// Tenant form to apply for a listing. A match snapshot is stored with the
/// application so the landlord sees the same score the tenant saw.
class ApplyPage extends ConsumerStatefulWidget {
  const ApplyPage({super.key, required this.property});
  final Property property;

  @override
  ConsumerState<ApplyPage> createState() => _ApplyPageState();
}

class _ApplyPageState extends ConsumerState<ApplyPage> {
  late DateTime _moveIn;
  late final TextEditingController _lease;
  late final TextEditingController _occupants;
  final _message = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final p = widget.property;
    final prefs = ref.read(currentUserProvider).valueOrNull?.tenantPreferences;
    final today = DateTime.now();
    _moveIn = p.availableFrom.isAfter(today) ? p.availableFrom : today;
    final lease = (prefs?.preferredLeaseMonths ?? p.minLeaseMonths)
        .clamp(p.minLeaseMonths, p.maxLeaseMonths);
    _lease = TextEditingController(text: '$lease');
    _occupants = TextEditingController(text: '${prefs?.occupants ?? 1}');
  }

  @override
  void dispose() {
    _lease.dispose();
    _occupants.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _moveIn.isBefore(now) ? now : _moveIn,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _moveIn = d);
  }

  Future<void> _submit() async {
    final me = ref.read(currentUserProvider).valueOrNull;
    if (me == null) return;
    final p = widget.property;
    final lease = int.tryParse(_lease.text.trim()) ?? 0;
    final occ = int.tryParse(_occupants.text.trim()) ?? 0;
    final err = ApplicationRules.validateApply(
      tenantVerified: me.isVerified,
      moveIn: _moveIn,
      leaseMonths: lease,
      occupants: occ,
      message: _message.text.trim(),
      minLease: p.minLeaseMonths,
      maxLease: p.maxLeaseMonths,
      maxOccupants: p.maxOccupants,
      today: DateTime.now(),
    );
    if (err != null) {
      showMessage(context, err, error: true);
      return;
    }
    final m = MatchingEngine.matchApplicant(
      me.tenantPreferences,
      p,
      trust: TrustSignals(
          tenantVerified: me.isVerified, tenantTrustScore: me.trustScore),
    );
    final app = RentalApplication(
      id: RentalApplication.idFor(me.uid, p.id),
      propertyId: p.id,
      propertyTitle: p.title,
      landlordId: p.landlordId,
      landlordName: p.landlordName,
      tenantId: me.uid,
      tenantName: me.displayName,
      rentCentavos: p.priceCentavos,
      moveInDate: _moveIn,
      leaseMonths: lease,
      occupants: occ,
      message: _message.text.trim(),
      tenantVerified: me.isVerified,
      match: MatchSnapshot(
        compatibility: m.compatibilityPct,
        suitability: m.suitabilityScore,
        dealBreakers: m.dealBreakers,
      ),
    );
    final ok = await runGuarded(context, (b) => setState(() => _busy = b),
        () => ref.read(applicationsRepositoryProvider).apply(app));
    if (ok && mounted) {
      showMessage(context, 'Application sent to the landlord.');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.property;
    return Scaffold(
      appBar: AppBar(title: const Text('Apply to rent')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text(p.title, style: Theme.of(context).textTheme.titleLarge),
        Text('${Money.peso(p.priceCentavos)} / month'),
        const SizedBox(height: 20),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_outlined),
          title: const Text('Move-in date'),
          subtitle: Text(Dates.short(_moveIn)),
          trailing:
              TextButton(onPressed: _pickDate, child: const Text('Change')),
        ),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _lease,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: 'Lease (months)',
                  helperText:
                      '${p.minLeaseMonths}-${p.maxLeaseMonths} accepted'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _occupants,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: 'Occupants',
                  helperText: 'Up to ${p.maxOccupants}'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _message,
          maxLines: 4,
          maxLength: ApplicationRules.maxMessageLength,
          decoration: const InputDecoration(
              labelText: 'Message to the landlord (optional)',
              alignLabelWithHint: true),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Send application'),
        ),
      ]),
    );
  }
}
