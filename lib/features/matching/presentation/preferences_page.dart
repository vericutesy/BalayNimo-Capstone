import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/map/domain/place.dart';
import 'package:balaynimo/features/map/presentation/place_search_page.dart';
import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/profile/profile_repository.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/listing_form_page.dart'
    show kAmenityOptions;
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// Tenant "What I'm looking for" form. Feeds the matching engine; every
/// field is optional and unset fields are simply skipped when scoring.
class PreferencesPage extends ConsumerStatefulWidget {
  const PreferencesPage({super.key});

  @override
  ConsumerState<PreferencesPage> createState() => _PreferencesPageState();
}

class _PreferencesPageState extends ConsumerState<PreferencesPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _min;
  late final TextEditingController _max;
  late final TextEditingController _occupants;
  late final TextEditingController _lease;
  late bool _pets;
  late bool _smoker;
  late Set<PropertyType> _types;
  late Set<String> _amenities;
  late List<PreferredLocation> _locations;
  bool _busy = false;

  String _pesos(int? c) => c == null ? '' : (c / 100).round().toString();

  @override
  void initState() {
    super.initState();
    final p = ref.read(currentUserProvider).valueOrNull?.tenantPreferences ??
        const TenantPreferences();
    _min = TextEditingController(text: _pesos(p.budgetMinCentavos));
    _max = TextEditingController(text: _pesos(p.budgetMaxCentavos));
    _occupants = TextEditingController(text: p.occupants?.toString() ?? '');
    _lease =
        TextEditingController(text: p.preferredLeaseMonths?.toString() ?? '');
    _pets = p.hasPets;
    _smoker = p.smoker;
    _types = {...p.propertyTypes};
    _amenities = {...p.wantedAmenities};
    _locations = [...p.preferredLocations];
  }

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    _occupants.dispose();
    _lease.dispose();
    super.dispose();
  }

  String? _positiveInt(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final n = int.tryParse(v.trim());
    return n == null || n <= 0 ? 'Enter a whole number above 0' : null;
  }

  String? _peso(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final c = Money.parsePesos(v);
    return c == null || c <= 0 ? 'Enter an amount in pesos' : null;
  }

  Future<void> _addLocation() async {
    final place = await Navigator.of(context).push<Place>(
      MaterialPageRoute(builder: (_) => const PlaceSearchPage()),
    );
    if (place == null) return;
    setState(() => _locations.add(PreferredLocation(
        label: place.shortLabel, lat: place.lat, lng: place.lng)));
  }

  TenantPreferences _build() => TenantPreferences(
        budgetMinCentavos: Money.parsePesos(_min.text),
        budgetMaxCentavos: Money.parsePesos(_max.text),
        occupants: int.tryParse(_occupants.text.trim()),
        hasPets: _pets,
        smoker: _smoker,
        preferredLeaseMonths: int.tryParse(_lease.text.trim()),
        preferredLocations: _locations,
        propertyTypes: _types,
        wantedAmenities: _amenities,
      );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final min = Money.parsePesos(_min.text);
    final max = Money.parsePesos(_max.text);
    if (min != null && max != null && min > max) {
      showMessage(context, 'Minimum budget cannot exceed the maximum.',
          error: true);
      return;
    }
    final uid = ref.read(currentUserProvider).valueOrNull?.uid;
    if (uid == null) return;
    final ok = await runGuarded(
      context,
      (b) => setState(() => _busy = b),
      () => ref
          .read(profileRepositoryProvider)
          .updateTenantPreferences(uid, _build()),
    );
    if (ok && mounted) {
      showMessage(context, 'Preferences saved.');
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('My preferences')),
      body: Form(
        key: _formKey,
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(
            'Tell us what you need and we will show how well each home fits. '
            'Leave anything blank to skip it.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 20),
          Text('Monthly budget (PHP)', style: h),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _min,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Minimum'),
                validator: _peso,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _max,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Maximum'),
                validator: _peso,
              ),
            ),
          ]),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: _occupants,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Number of occupants'),
                validator: _positiveInt,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _lease,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Lease (months)'),
                validator: _positiveInt,
              ),
            ),
          ]),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('I have pets'),
            value: _pets,
            onChanged: (v) => setState(() => _pets = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('I smoke'),
            value: _smoker,
            onChanged: (v) => setState(() => _smoker = v),
          ),
          const SizedBox(height: 12),
          Text('Property types', style: h),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final t in PropertyType.values)
              FilterChip(
                label: Text(t.label),
                selected: _types.contains(t),
                onSelected: (s) =>
                    setState(() => s ? _types.add(t) : _types.remove(t)),
              ),
          ]),
          const SizedBox(height: 20),
          Text('Wanted amenities', style: h),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final a in kAmenityOptions)
              FilterChip(
                label: Text(a),
                selected: _amenities.contains(a),
                onSelected: (s) => setState(
                    () => s ? _amenities.add(a) : _amenities.remove(a)),
              ),
          ]),
          const SizedBox(height: 20),
          Text('Places I want to be near', style: h),
          const SizedBox(height: 4),
          Text(
              'Workplace, school, family... Homes outside the radius score lower.',
              style: Theme.of(context).textTheme.bodySmall),
          for (var i = 0; i < _locations.length; i++)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.place_outlined),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(_locations[i].label,
                                maxLines: 1, overflow: TextOverflow.ellipsis)),
                        IconButton(
                          tooltip: 'Remove',
                          icon: const Icon(Icons.close),
                          onPressed: () =>
                              setState(() => _locations.removeAt(i)),
                        ),
                      ]),
                      Row(children: [
                        Text('Within ${_locations[i].radiusKm.round()} km'),
                        Expanded(
                          child: Slider(
                            min: 1,
                            max: 30,
                            divisions: 29,
                            value:
                                _locations[i].radiusKm.clamp(1, 30).toDouble(),
                            onChanged: (v) => setState(() => _locations[i] =
                                PreferredLocation(
                                    label: _locations[i].label,
                                    lat: _locations[i].lat,
                                    lng: _locations[i].lng,
                                    radiusKm: v)),
                          ),
                        ),
                      ]),
                    ]),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _locations.length >= 3 ? null : _addLocation,
              icon: const Icon(Icons.add_location_alt_outlined),
              label: Text(_locations.length >= 3
                  ? 'Maximum of 3 places'
                  : 'Add a place'),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save preferences'),
          ),
        ]),
      ),
    );
  }
}
