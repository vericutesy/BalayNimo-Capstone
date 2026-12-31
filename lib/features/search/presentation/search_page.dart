import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/widgets/inbox_actions.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/announcements/announcements.dart';
import 'package:balaynimo/features/comparison/presentation/compare_providers.dart';
import 'package:balaynimo/features/favorites/presentation/favorites_providers.dart';
import 'package:balaynimo/features/map/data/location_service.dart';
import 'package:balaynimo/features/map/domain/place.dart';
import 'package:balaynimo/features/map/presentation/map_providers.dart';
import 'package:balaynimo/features/map/presentation/place_search_page.dart';
import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/features/property/presentation/widgets/property_widgets.dart';
import 'package:balaynimo/features/search/domain/property_search.dart';
import 'package:balaynimo/features/search/presentation/filter_sheet.dart';
import 'package:balaynimo/features/search/presentation/search_providers.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// Tenant "Explore" tab: search, filters, sort, favorites and compare.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(searchFilterProvider).query;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setQuery(String q) =>
      ref.read(searchFilterProvider.notifier).update((f) => f.withQuery(q));

  Future<void> _openFilters() async {
    final current = ref.read(searchFilterProvider);
    final result = await showFilterSheet(context, current);
    if (result != null) ref.read(searchFilterProvider.notifier).state = result;
  }

  bool _locating = false;

  Future<void> _nearMe() async {
    setState(() => _locating = true);
    final res = await ref.read(locationServiceProvider).current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (!res.isOk) {
      showMessage(context, locationFailureMessage(res.failure!), error: true);
      return;
    }
    ref.read(searchFilterProvider.notifier).update((f) =>
        f.withNear(NearPoint(lat: res.lat!, lng: res.lng!, label: 'Near me')));
  }

  Future<void> _searchPlace() async {
    final place = await Navigator.of(context).push<Place>(
      MaterialPageRoute(builder: (_) => const PlaceSearchPage()),
    );
    if (place == null) return;
    ref.read(searchFilterProvider.notifier).update((f) => f.withNear(
        NearPoint(lat: place.lat, lng: place.lng, label: place.shortLabel)));
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(searchFilterProvider);
    final results = ref.watch(searchResultsProvider);
    final favIds = ref.watch(favoriteIdsProvider);
    final compare = ref.watch(compareProvider);
    final user = ref.watch(currentUserProvider).valueOrNull;
    final prefs = ref.watch(tenantPreferencesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Explore'),
        actions: [
          const InboxActions(),
          PopupMenuButton<SortOption>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort),
            initialValue: filter.sort,
            onSelected: (s) => ref
                .read(searchFilterProvider.notifier)
                .update((f) => f.withSort(s)),
            itemBuilder: (_) => [
              for (final s in SortOption.values)
                if ((s != SortOption.distance || filter.near != null) &&
                    (s != SortOption.bestMatch || !prefs.isEmpty))
                  PopupMenuItem(value: s, child: Text(s.label)),
            ],
          ),
        ],
      ),
      floatingActionButton: compare.ids.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/compare'),
              icon: const Icon(Icons.compare_arrows),
              label: Text('Compare (${compare.ids.length})'),
            ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _controller,
                textInputAction: TextInputAction.search,
                onChanged: _setQuery,
                decoration: InputDecoration(
                  hintText: 'City, barangay, landmark or keyword',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: filter.query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _controller.clear();
                            _setQuery('');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Badge(
              isLabelVisible: filter.activeCount > 0,
              label: Text('${filter.activeCount}'),
              child: IconButton.filledTonal(
                tooltip: 'Filters',
                onPressed: _openFilters,
                icon: const Icon(Icons.tune),
              ),
            ),
          ]),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              if (filter.near != null)
                InputChip(
                  avatar: const Icon(Icons.place, size: 18),
                  label: Text(
                    filter.radiusKm == null
                        ? filter.near!.label
                        : '${filter.near!.label} · ${filter.radiusKm!.round()} km',
                  ),
                  onDeleted: () => ref
                      .read(searchFilterProvider.notifier)
                      .update((f) => f.withNear(null)),
                )
              else ...[
                ActionChip(
                  avatar: _locating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.my_location, size: 18),
                  label: const Text('Near me'),
                  onPressed: _locating ? null : _nearMe,
                ),
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.place_outlined, size: 18),
                  label: const Text('Search a place'),
                  onPressed: _searchPlace,
                ),
              ],
            ],
          ),
        ),
        const AnnouncementBanner(),
        Expanded(
          child: results.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Could not load listings.'),
                TextButton(
                  onPressed: () => ref.invalidate(activeListingsProvider),
                  child: const Text('Retry'),
                ),
              ]),
            ),
            data: (items) => items.isEmpty
                ? _Empty(
                    hasFilters:
                        filter.activeCount > 0 || filter.query.isNotEmpty,
                    onClear: () {
                      _controller.clear();
                      ref.read(searchFilterProvider.notifier).state =
                          const PropertyFilter();
                    },
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                    itemCount: items.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Text('${items.length} homes',
                            style: Theme.of(context).textTheme.bodySmall);
                      }
                      final p = items[i - 1];
                      return _ResultCard(
                        property: p,
                        distanceKm: PropertySearch.distanceKm(p, filter),
                        matchPct: prefs.isEmpty
                            ? null
                            : MatchingEngine.match(prefs, p).compatibilityPct,
                        isFavorite: favIds.contains(p.id),
                        inCompare: compare.contains(p.id),
                        onFavorite: user == null
                            ? null
                            : () => runGuarded(context, (_) {}, () {
                                  return ref
                                      .read(favoritesRepositoryProvider)
                                      .toggle(
                                        user.uid,
                                        p,
                                        isFavorite: favIds.contains(p.id),
                                      );
                                }),
                        onCompare: () {
                          final ok =
                              ref.read(compareProvider.notifier).toggle(p.id);
                          if (!ok) {
                            showMessage(
                                context, 'You can compare up to 3 homes.',
                                error: true);
                          }
                        },
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.property,
    required this.distanceKm,
    required this.matchPct,
    required this.isFavorite,
    required this.inCompare,
    required this.onFavorite,
    required this.onCompare,
  });
  final Property property;
  final double? distanceKm;
  final int? matchPct;
  final bool isFavorite;
  final bool inCompare;
  final VoidCallback? onFavorite;
  final VoidCallback onCompare;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      PropertyCard(
        property: property,
        distanceKm: distanceKm,
        matchPct: matchPct,
        onTap: () => context.push('/property/${property.id}'),
      ),
      Positioned(
        right: 8,
        top: 8,
        child: Row(children: [
          _RoundButton(
            tooltip: inCompare ? 'Remove from compare' : 'Add to compare',
            icon: inCompare ? Icons.check_circle : Icons.compare_arrows,
            color: inCompare ? Colors.green : null,
            onPressed: onCompare,
          ),
          const SizedBox(width: 6),
          _RoundButton(
            tooltip: isFavorite ? 'Remove from saved' : 'Save',
            icon: isFavorite ? Icons.favorite : Icons.favorite_border,
            color: isFavorite ? Colors.red : null,
            onPressed: onFavorite,
          ),
        ]),
      ),
    ]);
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.color,
  });
  final String tooltip;
  final IconData icon;
  final Color? color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withAlpha(230),
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          visualDensity: VisualDensity.compact,
          icon: Icon(icon, color: color ?? Colors.black87),
          onPressed: onPressed,
        ),
      );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.hasFilters, required this.onClear});
  final bool hasFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.search_off, size: 48),
            const SizedBox(height: 12),
            Text(hasFilters
                ? 'No homes match your search.'
                : 'No listings are available yet.'),
            if (hasFilters)
              TextButton(
                  onPressed: onClear,
                  child: const Text('Clear search and filters')),
          ]),
        ),
      );
}
