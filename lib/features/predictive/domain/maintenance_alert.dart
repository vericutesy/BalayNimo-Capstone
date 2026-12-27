/// Predictive-maintenance alert (written by Cloud Functions, read here).
/// Pure Dart, no Firebase imports.
library;

enum RiskLevel {
  low('low', 'Low'),
  medium('medium', 'Medium'),
  high('high', 'High');

  const RiskLevel(this.key, this.label);
  final String key;
  final String label;

  static RiskLevel parse(String? v) => RiskLevel.values
      .firstWhere((e) => e.key == v, orElse: () => RiskLevel.low);

  /// Same thresholds as functions/src/predictive.ts `levelFor`.
  static RiskLevel forScore(int score) => score >= 70
      ? high
      : score >= 40
          ? medium
          : low;
}

enum AlertStatus {
  active('active', 'Active'),
  dismissed('dismissed', 'Dismissed'),
  actioned('actioned', 'Handled');

  const AlertStatus(this.key, this.label);
  final String key;
  final String label;

  static AlertStatus parse(String? v) => AlertStatus.values
      .firstWhere((e) => e.key == v, orElse: () => AlertStatus.active);
}

class MaintenanceAlert {
  const MaintenanceAlert({
    required this.id,
    required this.propertyId,
    required this.propertyTitle,
    required this.category,
    required this.riskScore,
    required this.level,
    required this.reasons,
    required this.suggestedAction,
    this.status = AlertStatus.active,
    this.predictedNext,
    this.requestsLast12Months = 0,
    this.generatedAt,
  });

  final String id;
  final String propertyId;
  final String propertyTitle;

  /// Matches `MaintenanceCategory.key`.
  final String category;
  final int riskScore;
  final RiskLevel level;
  final List<String> reasons;
  final String suggestedAction;
  final AlertStatus status;
  final DateTime? predictedNext;
  final int requestsLast12Months;
  final DateTime? generatedAt;
}

class AlertRules {
  const AlertRules._();

  /// Active alerts first, highest risk first; dismissed/handled at the end.
  static List<MaintenanceAlert> sorted(Iterable<MaintenanceAlert> alerts) {
    final l = alerts.toList();
    l.sort((a, b) {
      final aActive = a.status == AlertStatus.active ? 0 : 1;
      final bActive = b.status == AlertStatus.active ? 0 : 1;
      if (aActive != bActive) return aActive.compareTo(bActive);
      return b.riskScore.compareTo(a.riskScore);
    });
    return l;
  }

  static int activeCount(Iterable<MaintenanceAlert> alerts) =>
      alerts.where((a) => a.status == AlertStatus.active).length;

  static int highCount(Iterable<MaintenanceAlert> alerts) => alerts
      .where((a) => a.status == AlertStatus.active && a.level == RiskLevel.high)
      .length;

  /// "in about 12 days", "now", or null when unknown.
  static String? nextLabel(MaintenanceAlert a, DateTime now) {
    final d = a.predictedNext;
    if (d == null) return null;
    final days = DateTime(d.year, d.month, d.day)
        .difference(DateTime(now.year, now.month, now.day))
        .inDays;
    if (days <= 0) return 'due now';
    if (days < 14) return 'in about $days days';
    return 'in about ${(days / 7).round()} weeks';
  }
}
