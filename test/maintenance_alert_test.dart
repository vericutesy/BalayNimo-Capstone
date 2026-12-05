import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/predictive/domain/maintenance_alert.dart';

MaintenanceAlert _a(
  String id,
  int score, {
  AlertStatus status = AlertStatus.active,
  DateTime? next,
}) =>
    MaintenanceAlert(
      id: id,
      propertyId: 'p',
      propertyTitle: 'Home',
      category: 'plumbing',
      riskScore: score,
      level: RiskLevel.forScore(score),
      reasons: const ['r'],
      suggestedAction: 'Inspect',
      status: status,
      predictedNext: next,
    );

void main() {
  test('risk levels match the server thresholds', () {
    expect(RiskLevel.forScore(39), RiskLevel.low);
    expect(RiskLevel.forScore(40), RiskLevel.medium);
    expect(RiskLevel.forScore(69), RiskLevel.medium);
    expect(RiskLevel.forScore(70), RiskLevel.high);
  });

  test('sorted puts active first, then by risk', () {
    final s = AlertRules.sorted([
      _a('dismissed-high', 90, status: AlertStatus.dismissed),
      _a('low', 45),
      _a('high', 80),
      _a('mid', 60),
    ]);
    expect(s.map((e) => e.id), ['high', 'mid', 'low', 'dismissed-high']);
  });

  test('counts only active alerts', () {
    final all = [
      _a('a', 80),
      _a('b', 50),
      _a('c', 90, status: AlertStatus.actioned),
    ];
    expect(AlertRules.activeCount(all), 2);
    expect(AlertRules.highCount(all), 1);
  });

  test('next label', () {
    final now = DateTime(2027, 6, 1);
    expect(AlertRules.nextLabel(_a('x', 50), now), isNull);
    expect(AlertRules.nextLabel(_a('x', 50, next: DateTime(2027, 5, 20)), now), 'due now');
    expect(AlertRules.nextLabel(_a('x', 50, next: DateTime(2027, 6, 11)), now), 'in about 10 days');
    expect(AlertRules.nextLabel(_a('x', 50, next: DateTime(2027, 6, 29)), now), 'in about 4 weeks');
  });

  test('parsing falls back safely', () {
    expect(AlertStatus.parse('dismissed'), AlertStatus.dismissed);
    expect(AlertStatus.parse('???'), AlertStatus.active);
    expect(RiskLevel.parse(null), RiskLevel.low);
  });
}
