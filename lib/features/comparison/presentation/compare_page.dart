import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/features/comparison/presentation/compare_providers.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';

class ComparePage extends ConsumerWidget {
  const ComparePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sel = ref.watch(compareProvider);
    final props = <Property>[];
    var loading = false;
    for (final id in sel.ids) {
      final a = ref.watch(propertyProvider(id));
      if (a.isLoading && !a.hasValue) loading = true;
      final p = a.valueOrNull;
      if (p != null) props.add(p);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Compare'),
        actions: [
          if (sel.ids.isNotEmpty)
            TextButton(
              onPressed: () => ref.read(compareProvider.notifier).clear(),
              child: const Text('Clear'),
            ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : props.length < 2
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                        'Pick at least 2 listings to compare (up to 3).',
                        textAlign: TextAlign.center),
                  ),
                )
              : _Table(properties: props),
    );
  }
}

class _Table extends ConsumerWidget {
  const _Table({required this.properties});
  final List<Property> properties;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final minPrice =
        properties.map((p) => p.priceCentavos).reduce((a, b) => a < b ? a : b);
    final maxArea =
        properties.map((p) => p.floorAreaSqm).reduce((a, b) => a > b ? a : b);

    Widget cell(String text, {bool best = false, bool header = false}) =>
        Container(
          width: 160,
          padding: const EdgeInsets.all(12),
          child: Text(
            text,
            style: TextStyle(
              fontWeight: (best || header) ? FontWeight.w700 : FontWeight.w400,
              color: best ? Colors.green.shade700 : null,
            ),
          ),
        );

    Widget row(String label, List<Widget> cells) => Column(children: [
          const Divider(height: 1),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 110,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(label, style: theme.textTheme.bodySmall),
              ),
            ),
            ...cells,
          ]),
        ]);

    String yn(bool v) => v ? 'Yes' : 'No';

    return SingleChildScrollView(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(width: 110),
            for (final p in properties)
              SizedBox(
                width: 160,
                child: InkWell(
                  onTap: () => context.push('/property/${p.id}'),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AspectRatio(
                            aspectRatio: 4 / 3,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: p.coverImageUrl == null
                                  ? const Icon(Icons.home_outlined)
                                  : Image.network(p.coverImageUrl!,
                                      fit: BoxFit.cover),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(p.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          TextButton(
                            onPressed: () =>
                                ref.read(compareProvider.notifier).remove(p.id),
                            child: const Text('Remove'),
                          ),
                        ]),
                  ),
                ),
              ),
          ]),
          row('Rent / month', [
            for (final p in properties)
              cell(Money.peso(p.priceCentavos),
                  best: p.priceCentavos == minPrice),
          ]),
          row('Location',
              [for (final p in properties) cell(p.address.oneLine)]),
          row('Type', [for (final p in properties) cell(p.type.label)]),
          row('Bedrooms', [for (final p in properties) cell('${p.bedrooms}')]),
          row('Bathrooms',
              [for (final p in properties) cell('${p.bathrooms}')]),
          row('Floor area', [
            for (final p in properties)
              cell('${p.floorAreaSqm} sqm', best: p.floorAreaSqm == maxArea),
          ]),
          row('Max occupants',
              [for (final p in properties) cell('${p.maxOccupants}')]),
          row('Furnishing',
              [for (final p in properties) cell(p.furnishing.label)]),
          row('Pets', [for (final p in properties) cell(yn(p.petsAllowed))]),
          row('Smoking',
              [for (final p in properties) cell(yn(p.smokingAllowed))]),
          row('Lease', [
            for (final p in properties)
              cell('${p.minLeaseMonths}–${p.maxLeaseMonths} months'),
          ]),
          row('Deposit / advance', [
            for (final p in properties)
              cell('${p.depositMonths} / ${p.advanceMonths} mo'),
          ]),
          row('Move-in cost', [
            for (final p in properties)
              cell(Money.peso(
                  p.priceCentavos * (p.depositMonths + p.advanceMonths))),
          ]),
          row('Available',
              [for (final p in properties) cell(Dates.short(p.availableFrom))]),
          row('Verified', [
            for (final p in properties)
              cell(yn(p.isVerifiedListing), header: p.isVerifiedListing),
          ]),
          row('360° tour',
              [for (final p in properties) cell(yn(p.hasPanorama))]),
          row('Amenities', [
            for (final p in properties)
              cell(p.amenities.isEmpty ? '—' : p.amenities.join(', ')),
          ]),
        ]),
      ),
    );
  }
}
