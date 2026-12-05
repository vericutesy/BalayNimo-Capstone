import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/features/search/domain/property_search.dart';

final searchFilterProvider =
    StateProvider<PropertyFilter>((ref) => const PropertyFilter());

/// The signed-in tenant's saved matching preferences (empty when unset).
final tenantPreferencesProvider = Provider<TenantPreferences>((ref) =>
    ref.watch(currentUserProvider).valueOrNull?.tenantPreferences ??
    const TenantPreferences());

/// Active listings that match the current filter, sorted.
final searchResultsProvider =
    Provider.autoDispose<AsyncValue<List<Property>>>((ref) {
  final filter = ref.watch(searchFilterProvider);
  final prefs = ref.watch(tenantPreferencesProvider);
  return ref
      .watch(activeListingsProvider)
      .whenData((all) => PropertySearch.apply(all, filter, prefs: prefs));
});
