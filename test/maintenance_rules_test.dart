import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/maintenance/domain/maintenance.dart';

MaintenanceRequest _r({
  MaintenanceStatus status = MaintenanceStatus.open,
  MaintenancePriority priority = MaintenancePriority.medium,
  MaintenanceCategory category = MaintenanceCategory.plumbing,
  DateTime? created,
  DateTime? resolved,
}) =>
    MaintenanceRequest(
      id: 'r',
      leaseId: 'L',
      propertyId: 'p',
      propertyTitle: 'Home',
      tenantId: 't',
      tenantName: 'Ten',
      landlordId: 'l',
      category: category,
      priority: priority,
      title: 'Leak',
      description: 'Kitchen sink leaks',
      status: status,
      createdAt: created,
      resolvedAt: resolved,
    );

void main() {
  group('landlord transitions', () {
    test('forward moves are allowed', () {
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.open, MaintenanceStatus.acknowledged), isTrue);
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.open, MaintenanceStatus.resolved), isTrue);
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.scheduled, MaintenanceStatus.inProgress), isTrue);
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.inProgress, MaintenanceStatus.resolved), isTrue);
    });
    test('backward and terminal moves are not', () {
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.inProgress, MaintenanceStatus.acknowledged), isFalse);
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.resolved, MaintenanceStatus.open), isFalse);
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.closed, MaintenanceStatus.resolved), isFalse);
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.cancelled, MaintenanceStatus.open), isFalse);
      expect(MaintenanceRules.landlordCanMove(MaintenanceStatus.open, MaintenanceStatus.closed), isFalse);
    });
  });

  test('tenant actions', () {
    expect(MaintenanceRules.tenantCanCancel(MaintenanceStatus.open), isTrue);
    expect(MaintenanceRules.tenantCanCancel(MaintenanceStatus.acknowledged), isTrue);
    expect(MaintenanceRules.tenantCanCancel(MaintenanceStatus.inProgress), isFalse);
    expect(MaintenanceRules.tenantCanConfirm(MaintenanceStatus.resolved), isTrue);
    expect(MaintenanceRules.tenantCanConfirm(MaintenanceStatus.open), isFalse);
    expect(MaintenanceRules.tenantCanReopen(MaintenanceStatus.resolved), isTrue);
    expect(MaintenanceRules.tenantCanReopen(MaintenanceStatus.closed), isFalse);
  });

  group('SLA', () {
    final created = DateTime(2027, 3, 1, 9);
    test('target hours per priority', () {
      expect(MaintenancePriority.urgent.slaHours, 24);
      expect(MaintenancePriority.high.slaHours, 72);
      expect(MaintenancePriority.medium.slaHours, 168);
      expect(MaintenancePriority.low.slaHours, 336);
    });
    test('overdue only while active and past the deadline', () {
      final r = _r(priority: MaintenancePriority.urgent, created: created);
      expect(MaintenanceRules.isOverdue(r, created.add(const Duration(hours: 23))), isFalse);
      expect(MaintenanceRules.isOverdue(r, created.add(const Duration(hours: 25))), isTrue);
      final done = _r(
          priority: MaintenancePriority.urgent,
          status: MaintenanceStatus.resolved,
          created: created);
      expect(MaintenanceRules.isOverdue(done, created.add(const Duration(days: 9))), isFalse);
    });
  });

  test('resolution time and average', () {
    final a = _r(created: DateTime(2027, 3, 1, 8), resolved: DateTime(2027, 3, 1, 20));
    final b = _r(created: DateTime(2027, 3, 2, 8), resolved: DateTime(2027, 3, 3, 8));
    final open = _r(created: DateTime(2027, 3, 4));
    expect(MaintenanceRules.resolutionHours(a), 12);
    expect(MaintenanceRules.resolutionHours(open), isNull);
    expect(MaintenanceRules.averageResolutionHours([a, b, open]), 18);
    expect(MaintenanceRules.averageResolutionHours([open]), isNull);
  });

  test('count by category', () {
    final c = MaintenanceRules.countByCategory([
      _r(),
      _r(),
      _r(category: MaintenanceCategory.electrical),
    ]);
    expect(c[MaintenanceCategory.plumbing], 2);
    expect(c[MaintenanceCategory.electrical], 1);
    expect(c[MaintenanceCategory.pest], isNull);
  });

  group('validateNew', () {
    String? v({String title = 'Leak', String desc = 'Sink', int photos = 0, bool lease = true}) =>
        MaintenanceRules.validateNew(
            title: title, description: desc, photoCount: photos, leaseAllows: lease);
    test('valid', () => expect(v(), isNull));
    test('needs a lease', () => expect(v(lease: false), contains('active lease')));
    test('title required and capped', () {
      expect(v(title: '  '), isNotNull);
      expect(v(title: 'x' * 81), isNotNull);
    });
    test('description required and capped', () {
      expect(v(desc: ''), isNotNull);
      expect(v(desc: 'x' * 501), isNotNull);
    });
    test('photo limit', () {
      expect(v(photos: 4), isNull);
      expect(v(photos: 5), isNotNull);
    });
  });

  test('lease states that allow requests', () {
    expect(MaintenanceRules.leaseAllowsRequests('active'), isTrue);
    expect(MaintenanceRules.leaseAllowsRequests('termination_requested'), isTrue);
    expect(MaintenanceRules.leaseAllowsRequests('pending_signature'), isFalse);
    expect(MaintenanceRules.leaseAllowsRequests('terminated'), isFalse);
  });

  test('enum parsing falls back safely', () {
    expect(MaintenanceStatus.parse('in_progress'), MaintenanceStatus.inProgress);
    expect(MaintenanceStatus.parse('???'), MaintenanceStatus.open);
    expect(MaintenanceCategory.parse('nope'), MaintenanceCategory.other);
    expect(MaintenancePriority.parse(null), MaintenancePriority.medium);
    expect(MaintenanceStatus.open.isActive, isTrue);
    expect(MaintenanceStatus.resolved.isActive, isFalse);
  });
}
