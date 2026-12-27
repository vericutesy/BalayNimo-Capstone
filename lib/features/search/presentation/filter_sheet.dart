import 'package:flutter/material.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/listing_form_page.dart'
    show kAmenityOptions;
import 'package:balaynimo/features/search/domain/property_search.dart';

/// Shows the advanced-filter sheet and returns the new filter (or null if
/// dismissed). Query and sort are preserved from [current].
Future<PropertyFilter?> showFilterSheet(
    BuildContext context, PropertyFilter current) {
  return showModalBottomSheet<PropertyFilter>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _FilterSheet(current: current),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.current});
  final PropertyFilter current;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final _minPrice = TextEditingController(
      text: widget.current.minPriceCentavos == null
          ? ''
          : '${widget.current.minPriceCentavos! ~/ 100}');
  late final _maxPrice = TextEditingController(
      text: widget.current.maxPriceCentavos == null
          ? ''
          : '${widget.current.maxPriceCentavos! ~/ 100}');
  late final _occupants =
      TextEditingController(text: widget.current.occupants?.toString() ?? '');
  late final _lease =
      TextEditingController(text: widget.current.leaseMonths?.toString() ?? '');

  late Set<PropertyType> _types = {...widget.current.types};
  late Set<Furnishing> _furnishings = {...widget.current.furnishings};
  late Set<String> _amenities = {...widget.current.amenities};
  late int? _bedrooms = widget.current.minBedrooms;
  late bool _pets = widget.current.requirePetsAllowed;
  late bool _smoking = widget.current.requireSmokingAllowed;
  late bool _verified = widget.current.verifiedOnly;
  late bool _pano = widget.current.with360Only;
  late DateTime? _availableBy = widget.current.availableBy;
  late double? _radius = widget.current.radiusKm;

  @override
  void dispose() {
    for (final c in [_minPrice, _maxPrice, _occupants, _lease]) {
      c.dispose();
    }
    super.dispose();
  }

  void _reset() => setState(() {
        _minPrice.clear();
        _maxPrice.clear();
        _occupants.clear();
        _lease.clear();
        _types = {};
        _furnishings = {};
        _amenities = {};
        _bedrooms = null;
        _pets = _smoking = _verified = _pano = false;
        _availableBy = null;
      });

  int? _pesosToCentavos(String text) {
    final c = Money.parsePesos(text);
    return (c == null || c == 0) ? null : c;
  }

  int? _positiveInt(String text) {
    final n = int.tryParse(text.trim());
    return (n == null || n < 1) ? null : n;
  }

  void _apply() {
    var min = _pesosToCentavos(_minPrice.text);
    var max = _pesosToCentavos(_maxPrice.text);
    if (min != null && max != null && min > max) {
      final t = min;
      min = max;
      max = t;
    }
    Navigator.pop(
      context,
      PropertyFilter(
        query: widget.current.query,
        sort: widget.current.sort,
        near: widget.current.near,
        radiusKm: widget.current.near == null ? null : _radius,
        minPriceCentavos: min,
        maxPriceCentavos: max,
        types: _types,
        minBedrooms: _bedrooms,
        occupants: _positiveInt(_occupants.text),
        requirePetsAllowed: _pets,
        requireSmokingAllowed: _smoking,
        furnishings: _furnishings,
        amenities: _amenities,
        leaseMonths: _positiveInt(_lease.text),
        availableBy: _availableBy,
        verifiedOnly: _verified,
        with360Only: _pano,
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _availableBy ?? now,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d != null) setState(() => _availableBy = d);
  }

  @override
  Widget build(BuildContext context) {
    final h = Theme.of(context)
        .textTheme
        .titleSmall
        ?.copyWith(fontWeight: FontWeight.w700);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scroll) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(children: [
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              children: [
                Row(children: [
                  Text('Filters',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const Spacer(),
                  TextButton(onPressed: _reset, child: const Text('Reset')),
                ]),
                const SizedBox(height: 8),
                if (widget.current.near != null) ...[
                  Text('Distance from ${widget.current.near!.label}', style: h),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    for (final km in [1.0, 3.0, 5.0, 10.0, 25.0])
                      ChoiceChip(
                        label: Text('${km.round()} km'),
                        selected: _radius == km,
                        onSelected: (_) => setState(() => _radius = km),
                      ),
                    ChoiceChip(
                      label: const Text('Any'),
                      selected: _radius == null,
                      onSelected: (_) => setState(() => _radius = null),
                    ),
                  ]),
                  const SizedBox(height: 20),
                ],
                Text('Monthly budget (₱)', style: h),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _minPrice,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Min'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _maxPrice,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Max'),
                    ),
                  ),
                ]),
                const SizedBox(height: 20),
                Text('Property type', style: h),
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
                Text('Bedrooms (minimum)', style: h),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  ChoiceChip(
                    label: const Text('Any'),
                    selected: _bedrooms == null,
                    onSelected: (_) => setState(() => _bedrooms = null),
                  ),
                  for (final n in [1, 2, 3, 4])
                    ChoiceChip(
                      label: Text(n == 4 ? '4+' : '$n+'),
                      selected: _bedrooms == n,
                      onSelected: (_) => setState(() => _bedrooms = n),
                    ),
                ]),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _occupants,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Occupants'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _lease,
                      keyboardType: TextInputType.number,
                      decoration:
                          const InputDecoration(labelText: 'Lease (months)'),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Move in by'),
                  subtitle: Text(_availableBy == null
                      ? 'Any date'
                      : Dates.short(_availableBy!)),
                  trailing: _availableBy == null
                      ? const Icon(Icons.calendar_month)
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () => setState(() => _availableBy = null),
                        ),
                  onTap: _pickDate,
                ),
                const SizedBox(height: 8),
                Text('Furnishing', style: h),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final f in Furnishing.values)
                    FilterChip(
                      label: Text(f.label),
                      selected: _furnishings.contains(f),
                      onSelected: (s) => setState(() =>
                          s ? _furnishings.add(f) : _furnishings.remove(f)),
                    ),
                ]),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Pets allowed'),
                  value: _pets,
                  onChanged: (v) => setState(() => _pets = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Smoking allowed'),
                  value: _smoking,
                  onChanged: (v) => setState(() => _smoking = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Verified listings only'),
                  value: _verified,
                  onChanged: (v) => setState(() => _verified = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('With 360° tour'),
                  value: _pano,
                  onChanged: (v) => setState(() => _pano = v),
                ),
                const SizedBox(height: 8),
                Text('Amenities', style: h),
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
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: FilledButton(
                  onPressed: _apply, child: const Text('Show results')),
            ),
          ),
        ]),
      ),
    );
  }
}
