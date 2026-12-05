import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/features/search/domain/property_search.dart';

final searchFilterProvider =
    StateProvider<PropertyFilter>((ref) => const PropertyFilter());

/// Active listings that match the current filter, sorted.
final searchResultsProvider =
    Provider.autoDispose<AsyncValue<List<Property>>>((ref) {
  final filter = ref.watch(searchFilterProvider);
  return ref
      .watch(activeListingsProvider)
      .whenData((all) => PropertySearch.apply(all, filter));
});
