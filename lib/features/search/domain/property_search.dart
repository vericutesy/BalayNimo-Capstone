import 'package:balaynimo/core/utils/geo_utils.dart';
import 'package:balaynimo/features/matching/domain/matching_engine.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

enum SortOption {
  newest('Newest'),
  priceAsc('Price: low to high'),
  priceDesc('Price: high to low'),

  /// Only meaningful when a search center ([PropertyFilter.near]) is set.
  distance('Nearest first'),

  /// Highest suitability score first; needs the tenant's preferences.
  bestMatch('Best match');

  const SortOption(this.label);
  final String label;
}

/// A search center: the user's location or a picked place/landmark.
class NearPoint {
  const NearPoint({required this.lat, required this.lng, required this.label});
  final double lat;
  final double lng;
  final String label;
}

/// Tenant search criteria. All fields are optional; unset means "any".
class PropertyFilter {
  const PropertyFilter({
    this.query = '',
    this.minPriceCentavos,
    this.maxPriceCentavos,
    this.types = const {},
    this.minBedrooms,
    this.occupants,
    this.requirePetsAllowed = false,
    this.requireSmokingAllowed = false,
    this.furnishings = const {},
    this.amenities = const {},
    this.leaseMonths,
    this.availableBy,
    this.verifiedOnly = false,
    this.with360Only = false,
    this.near,
    this.radiusKm,
    this.sort = SortOption.newest,
  });

  static const defaultRadiusKm = 5.0;

  final String query;
  final int? minPriceCentavos;
  final int? maxPriceCentavos;
  final Set<PropertyType> types;
  final int? minBedrooms;

  /// Number of people who will live there; listing must allow at least this many.
  final int? occupants;
  final bool requirePetsAllowed;
  final bool requireSmokingAllowed;
  final Set<Furnishing> furnishings;
  final Set<String> amenities;

  /// Desired lease length; must fall within the listing's min..max.
  final int? leaseMonths;
  final DateTime? availableBy;
  final bool verifiedOnly;
  final bool with360Only;

  /// Search center and radius. `radiusKm == null` with a center means
  /// "sort by distance but do not cut off".
  final NearPoint? near;
  final double? radiusKm;
  final SortOption sort;

  PropertyFilter withQuery(String q) => _copy(query: q);
  PropertyFilter withSort(SortOption s) => _copy(sort: s);

  /// Sets (or, with null, clears) the search center. Setting a center selects
  /// the default radius and distance sort; clearing it drops both.
  PropertyFilter withNear(NearPoint? point, {double? radiusKm}) {
    if (point == null) {
      return _copy(
        clearNear: true,
        sort: sort == SortOption.distance ? SortOption.newest : sort,
      );
    }
    return _copy(
      near: point,
      radiusKm: radiusKm ?? this.radiusKm ?? defaultRadiusKm,
      sort: SortOption.distance,
    );
  }

  PropertyFilter withRadius(double? km) => _copy(radiusKm: km, setRadius: true);

  PropertyFilter _copy({
    String? query,
    SortOption? sort,
    NearPoint? near,
    double? radiusKm,
    bool setRadius = false,
    bool clearNear = false,
  }) =>
      PropertyFilter(
        query: query ?? this.query,
        minPriceCentavos: minPriceCentavos,
        maxPriceCentavos: maxPriceCentavos,
        types: types,
        minBedrooms: minBedrooms,
        occupants: occupants,
        requirePetsAllowed: requirePetsAllowed,
        requireSmokingAllowed: requireSmokingAllowed,
        furnishings: furnishings,
        amenities: amenities,
        leaseMonths: leaseMonths,
        availableBy: availableBy,
        verifiedOnly: verifiedOnly,
        with360Only: with360Only,
        near: clearNear ? null : (near ?? this.near),
        radiusKm: clearNear
            ? null
            : (setRadius || radiusKm != null ? radiusKm : this.radiusKm),
        sort: sort ?? this.sort,
      );

  /// Number of advanced filters in effect (query, sort and location excluded;
  /// location is shown by its own chip).
  int get activeCount => [
        minPriceCentavos != null || maxPriceCentavos != null,
        types.isNotEmpty,
        minBedrooms != null,
        occupants != null,
        requirePetsAllowed,
        requireSmokingAllowed,
        furnishings.isNotEmpty,
        amenities.isNotEmpty,
        leaseMonths != null,
        availableBy != null,
        verifiedOnly,
        with360Only,
      ].where((b) => b).length;
}

class PropertySearch {
  const PropertySearch._();

  /// Distance from the filter's search center, or null when there is none.
  static double? distanceKm(Property p, PropertyFilter f) {
    final n = f.near;
    if (n == null) return null;
    return GeoMath.distanceKm(n.lat, n.lng, p.location.lat, p.location.lng);
  }

  static bool matches(Property p, PropertyFilter f) {
    if (!PropertyRulesVisibility.isVisible(p)) return false;

    final tokens =
        f.query.toLowerCase().split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    if (tokens.isNotEmpty) {
      final haystack = [
        p.title,
        p.description,
        p.type.label,
        p.address.oneLine,
        p.address.zip,
      ].join(' ').toLowerCase();
      if (!tokens.every(haystack.contains)) return false;
    }
    if (f.minPriceCentavos != null && p.priceCentavos < f.minPriceCentavos!) {
      return false;
    }
    if (f.maxPriceCentavos != null && p.priceCentavos > f.maxPriceCentavos!) {
      return false;
    }
    if (f.types.isNotEmpty && !f.types.contains(p.type)) return false;
    if (f.minBedrooms != null && p.bedrooms < f.minBedrooms!) return false;
    if (f.occupants != null && p.maxOccupants < f.occupants!) return false;
    if (f.requirePetsAllowed && !p.petsAllowed) return false;
    if (f.requireSmokingAllowed && !p.smokingAllowed) return false;
    if (f.furnishings.isNotEmpty && !f.furnishings.contains(p.furnishing)) {
      return false;
    }
    if (f.amenities.isNotEmpty &&
        !p.amenities.toSet().containsAll(f.amenities)) {
      return false;
    }
    if (f.leaseMonths != null &&
        (f.leaseMonths! < p.minLeaseMonths ||
            f.leaseMonths! > p.maxLeaseMonths)) {
      return false;
    }
    if (f.availableBy != null && p.availableFrom.isAfter(f.availableBy!)) {
      return false;
    }
    if (f.verifiedOnly && !p.isVerifiedListing) return false;
    if (f.with360Only && !p.hasPanorama) return false;
    if (f.near != null && f.radiusKm != null) {
      if (distanceKm(p, f)! > f.radiusKm!) return false;
    }
    return true;
  }

  /// Filters and sorts. Returns a new list.
  static List<Property> apply(
    List<Property> all,
    PropertyFilter f, {
    TenantPreferences? prefs,
  }) {
    final out = all.where((p) => matches(p, f)).toList();
    switch (f.sort) {
      case SortOption.bestMatch:
        if (prefs == null || prefs.isEmpty) {
          out.sort(_byNewest);
        } else {
          final s = {
            for (final p in out)
              p.id: MatchingEngine.match(prefs, p).suitabilityScore
          };
          out.sort((a, b) {
            final c = s[b.id]!.compareTo(s[a.id]!);
            return c != 0 ? c : _byNewest(a, b);
          });
        }
      case SortOption.newest:
        out.sort(_byNewest);
      case SortOption.priceAsc:
        out.sort((a, b) => a.priceCentavos.compareTo(b.priceCentavos));
      case SortOption.priceDesc:
        out.sort((a, b) => b.priceCentavos.compareTo(a.priceCentavos));
      case SortOption.distance:
        if (f.near == null) {
          out.sort(_byNewest);
        } else {
          final d = {for (final p in out) p.id: distanceKm(p, f)!};
          out.sort((a, b) => d[a.id]!.compareTo(d[b.id]!));
        }
    }
    return out;
  }

  static int _byNewest(Property a, Property b) {
    final ad = a.createdAt, bd = b.createdAt;
    if (ad == null && bd == null) return 0;
    if (ad == null) return 1;
    if (bd == null) return -1;
    return bd.compareTo(ad);
  }
}

/// Tenants only ever see active listings (mirrors Security Rules).
class PropertyRulesVisibility {
  const PropertyRulesVisibility._();
  static bool isVisible(Property p) => p.status == PropertyStatus.active;
}
