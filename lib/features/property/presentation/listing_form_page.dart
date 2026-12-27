import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/utils/geohash.dart';
import 'package:balaynimo/core/utils/validators.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/map/presentation/location_picker_page.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/domain/property_rules.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

const kAmenityOptions = [
  'Wi-Fi',
  'Air conditioning',
  'Parking',
  'Water heater',
  'Kitchen',
  'Laundry area',
  'CCTV / security',
  'Balcony',
  'Elevator',
  'Gym',
  'Swimming pool',
  'Near public transport',
];

/// Create ([propertyId] null) or edit a listing.
class ListingFormPage extends ConsumerWidget {
  const ListingFormPage({super.key, this.propertyId});
  final String? propertyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final title =
        propertyId == null ? AppStrings.newListing : AppStrings.editListing;
    if (propertyId == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: _ListingForm(user: user),
      );
    }
    final async = ref.watch(propertyProvider(propertyId!));
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text(AppStrings.genericError)),
        data: (p) => p == null
            ? const Center(child: Text(AppStrings.nothingHere))
            : _ListingForm(user: user, existing: p),
      ),
    );
  }
}

class _ListingForm extends ConsumerStatefulWidget {
  const _ListingForm({required this.user, this.existing});
  final AppUser user;
  final Property? existing;

  @override
  ConsumerState<_ListingForm> createState() => _ListingFormState();
}

class _ListingFormState extends ConsumerState<_ListingForm> {
  final _form = GlobalKey<FormState>();
  final _picker = ImagePicker();
  late final String _id;
  Property? get _ex => widget.existing;

  late final _title = TextEditingController(text: _ex?.title);
  late final _desc = TextEditingController(text: _ex?.description);
  late final _price = TextEditingController(
      text: _ex == null
          ? ''
          : (_ex!.priceCentavos / 100)
              .toStringAsFixed(_ex!.priceCentavos % 100 == 0 ? 0 : 2));
  late final _deposit =
      TextEditingController(text: '${_ex?.depositMonths ?? 1}');
  late final _advance =
      TextEditingController(text: '${_ex?.advanceMonths ?? 1}');
  late final _beds = TextEditingController(text: '${_ex?.bedrooms ?? 1}');
  late final _baths = TextEditingController(text: '${_ex?.bathrooms ?? 1}');
  late final _area = TextEditingController(
      text: _ex == null ? '' : _ex!.floorAreaSqm.toString());
  late final _occupants =
      TextEditingController(text: '${_ex?.maxOccupants ?? 2}');
  late final _minLease =
      TextEditingController(text: '${_ex?.minLeaseMonths ?? 6}');
  late final _maxLease =
      TextEditingController(text: '${_ex?.maxLeaseMonths ?? 12}');
  late final _rules = TextEditingController(text: _ex?.houseRules.join('\n'));
  late final _street = TextEditingController(text: _ex?.address.street);
  late final _barangay = TextEditingController(text: _ex?.address.barangay);
  late final _city = TextEditingController(text: _ex?.address.city);
  late final _province = TextEditingController(text: _ex?.address.province);
  late final _zip = TextEditingController(text: _ex?.address.zip);
  late final _lat = TextEditingController(
      text: _ex == null ? '' : _ex!.location.lat.toString());
  late final _lng = TextEditingController(
      text: _ex == null ? '' : _ex!.location.lng.toString());

  late PropertyType _type = _ex?.type ?? PropertyType.apartment;
  late Furnishing _furnishing = _ex?.furnishing ?? Furnishing.unfurnished;
  late bool _pets = _ex?.petsAllowed ?? false;
  late bool _smoking = _ex?.smokingAllowed ?? false;
  late final Set<String> _amenities = {...?_ex?.amenities};
  late DateTime _availableFrom = _ex?.availableFrom ?? DateTime.now();

  late final List<PropertyImage> _existingImages = [...?_ex?.images];
  final List<PropertyImage> _removed = [];
  final List<Uint8List> _newImages = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _id = _ex?.id ?? ref.read(propertyRepositoryProvider).newId();
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _desc,
      _price,
      _deposit,
      _advance,
      _beds,
      _baths,
      _area,
      _occupants,
      _minLease,
      _maxLease,
      _rules,
      _street,
      _barangay,
      _city,
      _province,
      _zip,
      _lat,
      _lng,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  int get _photoCount =>
      _existingImages.length - _removed.length + _newImages.length;

  bool get _isDraftLike =>
      _ex == null ||
      _ex!.status == PropertyStatus.draft ||
      _ex!.status == PropertyStatus.rejected;

  Future<void> _addPhotos() async {
    final room = PropertyRules.maxImages - _photoCount;
    if (room <= 0) {
      showMessage(
          context, 'You can add up to ${PropertyRules.maxImages} photos.',
          error: true);
      return;
    }
    final picked = await _picker.pickMultiImage(
        maxWidth: 1920, imageQuality: 80, limit: room);
    if (picked.isEmpty) return;
    final bytes =
        await Future.wait(picked.take(room).map((x) => x.readAsBytes()));
    if (mounted) setState(() => _newImages.addAll(bytes));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _availableFrom.isBefore(now) ? now : _availableFrom,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (d != null) setState(() => _availableFrom = d);
  }

  int _int(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  /// Opens the map picker; fills coordinates and any empty address fields.
  Future<void> _pickOnMap() async {
    final result = await Navigator.of(context).push<PickedLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          initialLat: double.tryParse(_lat.text.trim()),
          initialLng: double.tryParse(_lng.text.trim()),
        ),
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      _lat.text = result.lat.toStringAsFixed(6);
      _lng.text = result.lng.toStringAsFixed(6);
      final place = result.place;
      if (place != null) {
        void fill(TextEditingController c, String v) {
          if (c.text.trim().isEmpty && v.isNotEmpty) c.text = v;
        }

        fill(_street, place.street);
        fill(_barangay, place.barangay);
        fill(_city, place.city);
        fill(_province, place.province);
        fill(_zip, place.zip);
      }
    });
  }

  Property _build() {
    final lat = double.parse(_lat.text.trim());
    final lng = double.parse(_lng.text.trim());
    final rules = _rules.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return Property(
      id: _id,
      landlordId: _ex?.landlordId ?? widget.user.uid,
      landlordName: _ex?.landlordName ?? widget.user.displayName,
      landlordVerified: _ex?.landlordVerified ?? widget.user.isVerified,
      title: _title.text,
      description: _desc.text,
      type: _type,
      status: _ex?.status ?? PropertyStatus.draft,
      verification: _ex?.verification ?? ListingVerification.unverified,
      priceCentavos: Money.parsePesos(_price.text) ?? 0,
      depositMonths: _int(_deposit),
      advanceMonths: _int(_advance),
      bedrooms: _int(_beds),
      bathrooms: _int(_baths),
      floorAreaSqm: double.tryParse(_area.text.trim()) ?? 0,
      maxOccupants: _int(_occupants),
      furnishing: _furnishing,
      petsAllowed: _pets,
      smokingAllowed: _smoking,
      minLeaseMonths: _int(_minLease),
      maxLeaseMonths: _int(_maxLease),
      houseRules: rules,
      amenities: _amenities.toList()..sort(),
      address: PropertyAddress(
        street: _street.text,
        barangay: _barangay.text,
        city: _city.text,
        province: _province.text,
        zip: _zip.text,
      ),
      location:
          GeoLocation(lat: lat, lng: lng, geohash: Geohash.encode(lat, lng)),
      images: _existingImages,
      availableFrom: DateTime(
          _availableFrom.year, _availableFrom.month, _availableFrom.day),
      hasPanorama: _ex?.hasPanorama ?? false,
      panoramaSceneCount: _ex?.panoramaSceneCount ?? 0,
    );
  }

  Future<void> _showIssues(List<String> issues) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Fix these before submitting'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final i in issues) Text('• $i')],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
          ],
        ),
      );

  Future<void> _save({required bool submit}) async {
    if (!_form.currentState!.validate()) return;
    final property = _build();
    if (submit) {
      // Readiness is checked on the final photo count, not stored images.
      final check = property.copyWith(
        images: List.generate(
            _photoCount, (i) => PropertyImage(path: '$i', url: '', order: i)),
      );
      final issues = PropertyRules.readinessIssues(check);
      if (issues.isNotEmpty) {
        await _showIssues(issues);
        return;
      }
    }
    final repo = ref.read(propertyRepositoryProvider);
    final ok =
        await runGuarded(context, (b) => setState(() => _busy = b), () async {
      if (_ex == null) {
        await repo.create(property, _newImages);
      } else {
        await repo.update(property, newImages: _newImages, removed: _removed);
      }
      if (submit) await repo.submitForReview(_id);
    });
    if (ok && mounted) {
      showMessage(context,
          submit ? AppStrings.listingSubmitted : AppStrings.draftSaved);
      context.pop();
    }
  }

  String? _intIn(String? v, {int min = 0, int max = 1000}) {
    final n = int.tryParse((v ?? '').trim());
    if (n == null) return AppStrings.required;
    if (n < min || n > max) return 'Enter $min–$max';
    return null;
  }

  String? _coord(String? v, {required bool isLat}) {
    final n = double.tryParse((v ?? '').trim());
    if (n == null) return AppStrings.required;
    final ok = isLat
        ? PropertyRules.isValidPhCoordinate(n, 121)
        : PropertyRules.isValidPhCoordinate(14, n);
    return ok ? null : 'Must be inside the Philippines';
  }

  @override
  Widget build(BuildContext context) {
    final h = Theme.of(context)
        .textTheme
        .titleMedium
        ?.copyWith(fontWeight: FontWeight.w700);
    const gap = SizedBox(height: 14);
    return AbsorbPointer(
      absorbing: _busy,
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Text(AppStrings.photos, style: h),
            const SizedBox(height: 4),
            Text(
                'At least ${PropertyRules.minImages} photos are required to submit. The first photo is the cover.',
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 10),
            _photoStrip(),
            const SizedBox(height: 24),
            Text('Basics', style: h),
            gap,
            TextFormField(
              controller: _title,
              maxLength: PropertyRules.maxTitleLength,
              decoration: const InputDecoration(labelText: AppStrings.title),
              validator: Validators.required,
            ),
            TextFormField(
              controller: _desc,
              maxLines: 5,
              decoration: const InputDecoration(
                  labelText: AppStrings.description, alignLabelWithHint: true),
              validator: Validators.required,
            ),
            gap,
            DropdownButtonFormField<PropertyType>(
              initialValue: _type,
              decoration:
                  const InputDecoration(labelText: AppStrings.propertyType),
              items: [
                for (final t in PropertyType.values)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 24),
            Text('Pricing', style: h),
            gap,
            TextFormField(
              controller: _price,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration:
                  const InputDecoration(labelText: AppStrings.monthlyRent),
              validator: (v) {
                final c = Money.parsePesos(v);
                return (c == null || c <= 0) ? 'Enter a valid amount' : null;
              },
            ),
            gap,
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _deposit,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: AppStrings.depositMonths),
                  validator: (v) => _intIn(v, max: 12),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _advance,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: AppStrings.advanceMonths),
                  validator: (v) => _intIn(v, max: 12),
                ),
              ),
            ]),
            const SizedBox(height: 24),
            Text('Details', style: h),
            gap,
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _beds,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: AppStrings.bedrooms),
                  validator: (v) => _intIn(v, max: 50),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _baths,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: AppStrings.bathrooms),
                  validator: (v) => _intIn(v, max: 50),
                ),
              ),
            ]),
            gap,
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _area,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration:
                      const InputDecoration(labelText: AppStrings.floorArea),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || n <= 0) ? 'Enter the area' : null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _occupants,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: AppStrings.maxOccupants),
                  validator: (v) => _intIn(v, min: 1, max: 50),
                ),
              ),
            ]),
            gap,
            DropdownButtonFormField<Furnishing>(
              initialValue: _furnishing,
              decoration:
                  const InputDecoration(labelText: AppStrings.furnishing),
              items: [
                for (final f in Furnishing.values)
                  DropdownMenuItem(value: f, child: Text(f.label)),
              ],
              onChanged: (v) => setState(() => _furnishing = v ?? _furnishing),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(AppStrings.petsAllowed),
              value: _pets,
              onChanged: (v) => setState(() => _pets = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(AppStrings.smokingAllowed),
              value: _smoking,
              onChanged: (v) => setState(() => _smoking = v),
            ),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _minLease,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: AppStrings.minLease),
                  validator: (v) => _intIn(v, min: 1, max: 120),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _maxLease,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: AppStrings.maxLease),
                  validator: (v) {
                    final base = _intIn(v, min: 1, max: 120);
                    if (base != null) return base;
                    return int.parse(v!.trim()) < _int(_minLease)
                        ? 'Must be ≥ min lease'
                        : null;
                  },
                ),
              ),
            ]),
            gap,
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(AppStrings.availableFrom),
              subtitle: Text(Dates.short(_availableFrom)),
              trailing: const Icon(Icons.calendar_month),
              onTap: _pickDate,
            ),
            const SizedBox(height: 8),
            Text(AppStrings.amenities, style: h),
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
            gap,
            TextFormField(
              controller: _rules,
              maxLines: 4,
              decoration: const InputDecoration(
                  labelText: AppStrings.houseRules, alignLabelWithHint: true),
            ),
            const SizedBox(height: 24),
            Text('Location', style: h),
            gap,
            TextFormField(
              controller: _street,
              decoration: const InputDecoration(labelText: AppStrings.street),
            ),
            gap,
            TextFormField(
              controller: _barangay,
              decoration: const InputDecoration(labelText: AppStrings.barangay),
              validator: Validators.required,
            ),
            gap,
            TextFormField(
              controller: _city,
              decoration: const InputDecoration(labelText: AppStrings.city),
              validator: Validators.required,
            ),
            gap,
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _province,
                  decoration:
                      const InputDecoration(labelText: AppStrings.province),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _zip,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: AppStrings.zip),
                ),
              ),
            ]),
            gap,
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _lat,
                  readOnly: true,
                  onTap: _pickOnMap,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                  decoration:
                      const InputDecoration(labelText: AppStrings.latitude),
                  validator: (v) => _coord(v, isLat: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _lng,
                  readOnly: true,
                  onTap: _pickOnMap,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true, signed: true),
                  decoration:
                      const InputDecoration(labelText: AppStrings.longitude),
                  validator: (v) => _coord(v, isLat: false),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _pickOnMap,
              icon: const Icon(Icons.pin_drop_outlined),
              label: Text(_lat.text.isEmpty
                  ? AppStrings.setLocationOnMap
                  : AppStrings.changeLocationOnMap),
            ),
            const SizedBox(height: 6),
            Text(AppStrings.locationHint,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 28),
            if (_busy)
              const Center(child: CircularProgressIndicator())
            else if (_isDraftLike) ...[
              FilledButton(
                onPressed: () => _save(submit: true),
                child: const Text(AppStrings.submitListing),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => _save(submit: false),
                child: const Text(AppStrings.saveDraft),
              ),
            ] else
              FilledButton(
                onPressed: () => _save(submit: true),
                child: const Text(AppStrings.saveAndResubmit),
              ),
          ],
        ),
      ),
    );
  }

  Widget _photoStrip() {
    Widget tile(Widget image, VoidCallback onRemove, {bool cover = false}) =>
        Stack(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(width: 110, height: 110, child: image),
          ),
          if (cover)
            Positioned(
              left: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(8)),
                child: const Text('Cover',
                    style: TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
          Positioned(
            right: 2,
            top: 2,
            child: InkWell(
              onTap: onRemove,
              child: const CircleAvatar(
                  radius: 12,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close, size: 14, color: Colors.white)),
            ),
          ),
        ]);

    final kept = _existingImages.where((i) => !_removed.contains(i)).toList();
    return SizedBox(
      height: 110,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        InkWell(
          onTap: _addPhotos,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_a_photo_outlined),
                SizedBox(height: 6),
                Text(AppStrings.addPhotos, textAlign: TextAlign.center)
              ],
            ),
          ),
        ),
        for (var i = 0; i < kept.length; i++) ...[
          const SizedBox(width: 10),
          tile(Image.network(kept[i].url, fit: BoxFit.cover),
              () => setState(() => _removed.add(kept[i])),
              cover: i == 0),
        ],
        for (var i = 0; i < _newImages.length; i++) ...[
          const SizedBox(width: 10),
          tile(Image.memory(_newImages[i], fit: BoxFit.cover),
              () => setState(() => _newImages.removeAt(i)),
              cover: kept.isEmpty && i == 0),
        ],
      ]),
    );
  }
}
