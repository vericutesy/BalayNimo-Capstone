import 'dart:math' as math;

import 'package:balaynimo/core/utils/geo_utils.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

/// A place the tenant wants to live near (school, workplace, family...).
class PreferredLocation {
  const PreferredLocation({
    required this.label,
    required this.lat,
    required this.lng,
    this.radiusKm = 5,
  });
  final String label;
  final double lat;
  final double lng;
  final double radiusKm;

  Map<String, dynamic> toMap() =>
      {'label': label, 'lat': lat, 'lng': lng, 'radiusKm': radiusKm};

  factory PreferredLocation.fromMap(Map<String, dynamic> m) =>
      PreferredLocation(
        label: (m['label'] as String?) ?? '',
        lat: (m['lat'] as num?)?.toDouble() ?? 0,
        lng: (m['lng'] as num?)?.toDouble() ?? 0,
        radiusKm: (m['radiusKm'] as num?)?.toDouble() ?? 5,
      );
}

/// What a tenant is looking for. Stored in `users/{uid}.tenantProfile`.
/// Every field is optional; criteria the tenant did not fill are skipped.
class TenantPreferences {
  const TenantPreferences({
    this.budgetMinCentavos,
    this.budgetMaxCentavos,
    this.occupants,
    this.hasPets = false,
    this.smoker = false,
    this.preferredLeaseMonths,
    this.preferredLocations = const [],
    this.propertyTypes = const {},
    this.wantedAmenities = const {},
  });

  final int? budgetMinCentavos;
  final int? budgetMaxCentavos;
  final int? occupants;
  final bool hasPets;
  final bool smoker;
  final int? preferredLeaseMonths;
  final List<PreferredLocation> preferredLocations;
  final Set<PropertyType> propertyTypes;
  final Set<String> wantedAmenities;

  /// True when there is anything to match against.
  bool get isEmpty =>
      budgetMaxCentavos == null &&
      occupants == null &&
      !hasPets &&
      !smoker &&
      preferredLeaseMonths == null &&
      preferredLocations.isEmpty &&
      propertyTypes.isEmpty &&
      wantedAmenities.isEmpty;

  Map<String, dynamic> toMap() => {
        'budgetMinCentavos': budgetMinCentavos,
        'budgetMaxCentavos': budgetMaxCentavos,
        'occupants': occupants,
        'hasPets': hasPets,
        'smoker': smoker,
        'preferredLeaseMonths': preferredLeaseMonths,
        'preferredLocations': preferredLocations.map((e) => e.toMap()).toList(),
        'propertyTypes': propertyTypes.map((e) => e.key).toList(),
        'wantedAmenities': wantedAmenities.toList()..sort(),
      };

  factory TenantPreferences.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const TenantPreferences();
    return TenantPreferences(
      budgetMinCentavos: (m['budgetMinCentavos'] as num?)?.toInt(),
      budgetMaxCentavos: (m['budgetMaxCentavos'] as num?)?.toInt(),
      occupants: (m['occupants'] as num?)?.toInt(),
      hasPets: (m['hasPets'] as bool?) ?? false,
      smoker: (m['smoker'] as bool?) ?? false,
      preferredLeaseMonths: (m['preferredLeaseMonths'] as num?)?.toInt(),
      preferredLocations: ((m['preferredLocations'] as List?) ?? const [])
          .map((e) =>
              PreferredLocation.fromMap((e as Map).cast<String, dynamic>()))
          .toList(),
      propertyTypes: ((m['propertyTypes'] as List?) ?? const [])
          .map((e) => PropertyType.parse(e as String?))
          .toSet(),
      wantedAmenities:
          ((m['wantedAmenities'] as List?) ?? const []).cast<String>().toSet(),
    );
  }
}

/// Reputation inputs that feed the suitability score. All optional.
class TrustSignals {
  const TrustSignals({
    this.listingVerified = false,
    this.landlordVerified = false,
    this.landlordTrustScore,
    this.tenantVerified = false,
    this.tenantTrustScore,
  });

  final bool listingVerified;
  final bool landlordVerified;

  /// 0..100 from the Phase 13 trust score; null when the user has none yet.
  final double? landlordTrustScore;
  final bool tenantVerified;
  final double? tenantTrustScore;
}

enum MatchLevel {
  excellent('Excellent match'),
  good('Good match'),
  fair('Fair match'),
  low('Low match');

  const MatchLevel(this.label);
  final String label;
}

class CriterionScore {
  const CriterionScore(this.name, this.score, this.weight, this.note);
  final String name;

  /// 0.0 (poor) .. 1.0 (perfect)
  final double score;
  final int weight;
  final String note;
}

class MatchResult {
  const MatchResult({
    required this.compatibilityPct,
    required this.suitabilityScore,
    required this.criteria,
    required this.dealBreakers,
    required this.trustScore,
  });

  /// How well the property fits the tenant's stated preferences, 0..100.
  final int compatibilityPct;

  /// Compatibility blended with trust and verification, 0..100.
  final int suitabilityScore;
  final List<CriterionScore> criteria;

  /// Hard conflicts (pets, smoking, occupants, far over budget).
  final List<String> dealBreakers;

  /// The 0..100 trust component used in [suitabilityScore].
  final int trustScore;

  MatchLevel get level => levelFor(compatibilityPct);

  static MatchLevel levelFor(int pct) => pct >= 85
      ? MatchLevel.excellent
      : pct >= 70
          ? MatchLevel.good
          : pct >= 50
              ? MatchLevel.fair
              : MatchLevel.low;
}

/// Explainable, rule-based tenant-property matcher. Deterministic and pure so
/// it can be unit-tested and defended: every point of the score is traceable.
class MatchingEngine {
  const MatchingEngine._();

  // Preference-fit weights (sum 100).
  static const wBudget = 25;
  static const wLocation = 20;
  static const wOccupants = 15;
  static const wPets = 10;
  static const wSmoking = 10;
  static const wLease = 10;
  static const wLifestyle = 10;

  // Suitability = 75% preference fit + 25% trust.
  static const fitShare = 0.75;

  // Compatibility is capped when a hard conflict exists.
  static const capPets = 50;
  static const capSmoking = 50;
  static const capOccupants = 40;
  static const capBudget = 40;

  /// Price above budget decays linearly and reaches 0 at budget * this factor.
  static const budgetOverrunLimit = 1.3;

  /// Distance beyond the tenant's radius decays and reaches 0 at radius * this.
  static const locationFalloff = 3.0;

  static MatchResult match(
    TenantPreferences prefs,
    Property p, {
    TrustSignals trust = const TrustSignals(),
  }) {
    final criteria = <CriterionScore>[];
    final dealBreakers = <String>[];
    var cap = 100;

    // ---- Budget ----
    final max = prefs.budgetMaxCentavos;
    if (max != null && max > 0) {
      double s;
      String note;
      if (p.priceCentavos <= max) {
        s = 1;
        note = 'Within your budget';
        final min = prefs.budgetMinCentavos;
        if (min != null && p.priceCentavos < min * 0.6) {
          s = 0.85; // suspiciously cheap relative to expectations
          note = 'Well below your usual budget';
        }
      } else {
        final over = (p.priceCentavos - max) / max;
        s = (1 - over / (budgetOverrunLimit - 1)).clamp(0.0, 1.0).toDouble();
        note = '${(over * 100).round()}% over budget';
        if (p.priceCentavos > max * budgetOverrunLimit) {
          dealBreakers.add('Rent is far above your budget');
          cap = math.min(cap, capBudget);
        }
      }
      criteria.add(CriterionScore('Budget', s, wBudget, note));
    }

    // ---- Location ----
    if (prefs.preferredLocations.isNotEmpty) {
      double best = 0;
      String note = '';
      for (final loc in prefs.preferredLocations) {
        final d = GeoMath.distanceKm(
            loc.lat, loc.lng, p.location.lat, p.location.lng);
        final r = loc.radiusKm <= 0 ? 1.0 : loc.radiusKm;
        double s;
        if (d <= r) {
          s = 1;
        } else {
          s = (1 - (d - r) / (r * (locationFalloff - 1)))
              .clamp(0.0, 1.0)
              .toDouble();
        }
        if (s >= best) {
          best = s;
          note =
              '${GeoMath.formatDistance(d)} from ${loc.label.isEmpty ? 'your place' : loc.label}';
        }
      }
      criteria.add(CriterionScore('Location', best, wLocation, note));
    }

    // ---- Occupants ----
    final occ = prefs.occupants;
    if (occ != null && occ > 0) {
      final ok = occ <= p.maxOccupants;
      criteria.add(CriterionScore(
          'Occupants',
          ok ? 1 : 0,
          wOccupants,
          ok
              ? 'Fits ${p.maxOccupants} occupants'
              : 'Allows only ${p.maxOccupants}'));
      if (!ok) {
        dealBreakers.add('Too many occupants for this property');
        cap = math.min(cap, capOccupants);
      }
    }

    // ---- Pets (only relevant if the tenant has pets) ----
    if (prefs.hasPets) {
      criteria.add(CriterionScore('Pets', p.petsAllowed ? 1 : 0, wPets,
          p.petsAllowed ? 'Pets allowed' : 'No pets allowed'));
      if (!p.petsAllowed) {
        dealBreakers.add('Pets are not allowed');
        cap = math.min(cap, capPets);
      }
    }

    // ---- Smoking (only relevant if the tenant smokes) ----
    if (prefs.smoker) {
      criteria.add(CriterionScore('Smoking', p.smokingAllowed ? 1 : 0, wSmoking,
          p.smokingAllowed ? 'Smoking allowed' : 'No smoking allowed'));
      if (!p.smokingAllowed) {
        dealBreakers.add('Smoking is not allowed');
        cap = math.min(cap, capSmoking);
      }
    }

    // ---- Lease duration ----
    final lease = prefs.preferredLeaseMonths;
    if (lease != null && lease > 0) {
      double s;
      String note;
      if (lease >= p.minLeaseMonths && lease <= p.maxLeaseMonths) {
        s = 1;
        note = 'Lease of $lease months is accepted';
      } else {
        final gap = lease < p.minLeaseMonths
            ? p.minLeaseMonths - lease
            : lease - p.maxLeaseMonths;
        s = (1 - gap / math.max(6, lease)).clamp(0.0, 1.0).toDouble();
        note = 'Lease is ${p.minLeaseMonths}-${p.maxLeaseMonths} months';
      }
      criteria.add(CriterionScore('Lease', s, wLease, note));
    }

    // ---- Lifestyle: property type and amenities ----
    final parts = <double>[];
    final notes = <String>[];
    if (prefs.propertyTypes.isNotEmpty) {
      final ok = prefs.propertyTypes.contains(p.type);
      parts.add(ok ? 1 : 0);
      notes.add(ok ? 'Preferred type' : 'Not a preferred type');
    }
    if (prefs.wantedAmenities.isNotEmpty) {
      final have = prefs.wantedAmenities.where(p.amenities.contains).length;
      parts.add(have / prefs.wantedAmenities.length);
      notes.add('$have of ${prefs.wantedAmenities.length} wanted amenities');
    }
    if (parts.isNotEmpty) {
      criteria.add(CriterionScore(
          'Lifestyle',
          parts.reduce((a, b) => a + b) / parts.length,
          wLifestyle,
          notes.join(', ')));
    }

    // ---- Compatibility ----
    final totalWeight = criteria.fold<int>(0, (a, c) => a + c.weight);
    var compat = 0.0;
    if (totalWeight > 0) {
      compat = criteria.fold<double>(0, (a, c) => a + c.score * c.weight) /
          totalWeight *
          100;
    } else {
      compat = 50; // nothing to compare: neutral, not misleading
    }
    final compatibility = math.min(compat.round(), cap);

    // ---- Trust / suitability ----
    final trustScore = _trust(trust);
    final suitability = (compatibility * fitShare + trustScore * (1 - fitShare))
        .round()
        .clamp(0, 100);

    return MatchResult(
      compatibilityPct: compatibility.clamp(0, 100),
      suitabilityScore: suitability,
      criteria: criteria,
      dealBreakers: dealBreakers,
      trustScore: trustScore,
    );
  }

  /// Average of the signals that exist; unverified/no data is neutral-low (40),
  /// not zero, so new users are not punished harshly.
  static int _trust(TrustSignals t) {
    final parts = <double>[
      t.listingVerified ? 100 : 40,
      t.landlordVerified ? 100 : 40,
      if (t.landlordTrustScore != null)
        t.landlordTrustScore!.clamp(0, 100).toDouble(),
    ];
    return (parts.reduce((a, b) => a + b) / parts.length).round();
  }

  /// Trust of a tenant as seen by a landlord screening applicants.
  static int tenantTrust(TrustSignals t) {
    final parts = <double>[
      t.tenantVerified ? 100 : 40,
      if (t.tenantTrustScore != null)
        t.tenantTrustScore!.clamp(0, 100).toDouble(),
    ];
    return (parts.reduce((a, b) => a + b) / parts.length).round();
  }

  /// Landlord's view of an applicant: same fit, tenant-side trust.
  static MatchResult matchApplicant(
    TenantPreferences prefs,
    Property p, {
    required TrustSignals trust,
  }) {
    final base = match(prefs, p);
    final tt = tenantTrust(trust);
    final suit = (base.compatibilityPct * fitShare + tt * (1 - fitShare))
        .round()
        .clamp(0, 100);
    return MatchResult(
      compatibilityPct: base.compatibilityPct,
      suitabilityScore: suit,
      criteria: base.criteria,
      dealBreakers: base.dealBreakers,
      trustScore: tt,
    );
  }
}
