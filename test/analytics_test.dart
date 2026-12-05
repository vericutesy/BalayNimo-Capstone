import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/analytics/domain/analytics.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/maintenance/domain/maintenance.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

final _now = DateTime(2027, 6, 15);

Lease _lease(
  String id,
  String propertyId, {
  LeaseStatus status = LeaseStatus.active,
  DateTime? end,
  bool signed = true,
}) =>
    Lease(
      id: id,
      propertyId: propertyId,
      propertyTitle: 'Home $propertyId',
      landlordId: 'L',
      landlordName: 'Lan',
      tenantId: 'T_$id',
      tenantName: 'Tess',
      rentCentavos: 1000000,
      depositCentavos: 0,
      advanceCentavos: 0,
      startDate: DateTime(2027, 1, 1),
      endDate: end ?? DateTime(2027, 12, 31),
      paymentDueDay: 5,
      status: status,
      landlordSignedAt: signed ? DateTime(2026, 12, 20) : null,
      tenantSignedAt: signed ? DateTime(2026, 12, 21) : null,
    );

Payment _rent(String leaseId, String period, {bool paid = true, int amount = 1000000, int fee = 0}) {
  final month = int.parse(period.substring(5));
  return Payment(
    id: PaymentRules.paymentId(leaseId, PaymentType.rent, period),
    leaseId: leaseId,
    propertyTitle: 'Home',
    tenantId: 'T_$leaseId',
    tenantName: 'Tess',
    landlordId: 'L',
    landlordName: 'Lan',
    type: PaymentType.rent,
    period: period,
    amountCentavos: amount,
    lateFeeCentavos: fee,
    status: paid ? PaymentStatus.paid : PaymentStatus.pending,
    paidAt: paid ? DateTime(2027, month, 5) : null,
  );
}

Payment _deposit(String leaseId, DateTime paidAt, int amount) => Payment(
      id: PaymentRules.paymentId(leaseId, PaymentType.deposit),
      leaseId: leaseId,
      propertyTitle: 'Home',
      tenantId: 'T_$leaseId',
      tenantName: 'Tess',
      landlordId: 'L',
      landlordName: 'Lan',
      type: PaymentType.deposit,
      amountCentavos: amount,
      status: PaymentStatus.paid,
      paidAt: paidAt,
    );

Property _prop(String id,
        {PropertyStatus status = PropertyStatus.active,
        int views = 0,
        int favorites = 0,
        int inquiries = 0,
        int applications = 0}) =>
    Property(
      id: id,
      landlordId: 'L',
      landlordName: 'Lan',
      landlordVerified: true,
      title: 'Home $id',
      description: 'd',
      type: PropertyType.apartment,
      status: status,
      priceCentavos: 1000000,
      depositMonths: 1,
      advanceMonths: 1,
      bedrooms: 1,
      bathrooms: 1,
      floorAreaSqm: 20,
      maxOccupants: 2,
      furnishing: Furnishing.semi,
      petsAllowed: false,
      smokingAllowed: false,
      minLeaseMonths: 6,
      maxLeaseMonths: 24,
      address: const PropertyAddress(barangay: 'B', city: 'C'),
      location: const GeoLocation(lat: 14.4, lng: 121.0, geohash: 'wdw'),
      availableFrom: DateTime(2027, 1, 1),
      stats: PropertyStats(
          views: views, favorites: favorites, inquiries: inquiries, applications: applications),
    );

MaintenanceRequest _req(
  String id, {
  MaintenancePriority priority = MaintenancePriority.medium,
  MaintenanceStatus status = MaintenanceStatus.open,
  MaintenanceCategory category = MaintenanceCategory.plumbing,
  DateTime? created,
  DateTime? resolved,
  int? cost,
}) =>
    MaintenanceRequest(
      id: id,
      leaseId: 'L1',
      propertyId: 'p1',
      propertyTitle: 'Home',
      tenantId: 'T',
      tenantName: 'Tess',
      landlordId: 'L',
      category: category,
      priority: priority,
      title: 't',
      description: 'd',
      status: status,
      createdAt: created,
      resolvedAt: resolved,
      costCentavos: cost,
    );

RentalApplication _app(ApplicationStatus s) => RentalApplication(
      id: 't_${s.key}',
      propertyId: 'p1',
      propertyTitle: 'Home',
      landlordId: 'L',
      tenantId: 't',
      tenantName: 'Tess',
      rentCentavos: 1000000,
      moveInDate: DateTime(2027, 2, 1),
      leaseMonths: 12,
      occupants: 1,
      status: s,
    );

LandlordAnalytics _compute({
  List<Lease> leases = const [],
  List<Payment> payments = const [],
  List<MaintenanceRequest> maintenance = const [],
  List<RentalApplication> applications = const [],
  List<Property> properties = const [],
  DateTime? now,
}) =>
    LandlordAnalytics.compute(
      leases: leases,
      payments: payments,
      maintenance: maintenance,
      applications: applications,
      properties: properties,
      now: now ?? _now,
    );

void main() {
  group('income', () {
    test('twelve zero-filled months, oldest first, across a year boundary', () {
      final months = AnalyticsRules.incomeByMonth(const [], DateTime(2027, 2, 10));
      expect(months.length, 12);
      expect(months.first.key, '2026-03');
      expect(months.last.key, '2027-02');
      expect(months.every((m) => m.centavos == 0), isTrue);
    });

    test('groups paid payments by the month they were paid, ignoring pending and old ones', () {
      final months = AnalyticsRules.incomeByMonth([
        _rent('L1', '2027-05'),
        _rent('L2', '2027-05'),
        _rent('L1', '2027-06', paid: false),
        _deposit('L1', DateTime(2025, 1, 1), 999),
        _deposit('L1', DateTime(2027, 6, 2), 2000000),
      ], _now);
      expect(months.last.centavos, 2000000); // June
      expect(months[10].centavos, 2000000); // May: two rents
      expect(months.fold<int>(0, (a, m) => a + m.centavos), 4000000);
    });
  });

  group('dashboard', () {
    late LandlordAnalytics a;
    setUp(() {
      a = _compute(
        leases: [
          _lease('L1', 'p1'),
          _lease('L2', 'p2', status: LeaseStatus.terminated),
          _lease('L3', 'p9', signed: false, status: LeaseStatus.pendingSignature),
        ],
        payments: [
          for (final m in ['01', '02', '03', '04', '05']) _rent('L1', '2027-$m'),
          _deposit('L1', DateTime(2027, 6, 2), 2000000),
        ],
        properties: [
          _prop('p1', views: 100, favorites: 12, inquiries: 8, applications: 5),
          _prop('p2', views: 50, favorites: 2, inquiries: 1),
          _prop('p3', status: PropertyStatus.draft, views: 999),
        ],
      );
    });

    test('income', () {
      expect(a.incomeThisMonthCentavos, 2000000);
      expect(a.incomeLast12MonthsCentavos, 7000000);
    });

    test('occupancy counts only active or rented listings with a live lease', () {
      expect(a.listedCount, 2);
      expect(a.occupiedCount, 1);
      expect(a.vacantCount, 1);
      expect(a.occupancyPct, 50);
      expect(a.activeLeases, 1);
    });

    test('overdue rent includes the late fee and counts the tenant once', () {
      expect(a.overdueTenants, 1);
      expect(a.overdueCentavos, 1030000); // June rent + 3% fee
    });

    test('collection rate is paid months over months already past due', () {
      expect(a.collectionRatePct, closeTo(5 * 100 / 6, 1e-9));
    });

    test('drafts are excluded from the listing table; best converting first', () {
      expect(a.properties.map((p) => p.propertyId), ['p1', 'p2']);
      expect(a.properties.first.conversionPct, 5.0);
      expect(a.properties.last.conversionPct, 0.0);
      expect(a.properties.first.occupied, isTrue);
    });
  });

  group('empty and edge cases', () {
    test('a brand-new landlord gets zeros and nulls, not errors', () {
      final a = _compute();
      expect(a.incomeLast12MonthsCentavos, 0);
      expect(a.occupancyPct, isNull);
      expect(a.collectionRatePct, isNull);
      expect(a.maintenance.total, 0);
      expect(a.maintenance.avgResolutionHours, isNull);
      expect(a.funnel.viewToApplicationPct, isNull);
      expect(a.properties, isEmpty);
    });

    test('an advance-covered month is not overdue and counts as settled', () {
      final l = Lease(
        id: 'LA',
        propertyId: 'p1',
        propertyTitle: 'H',
        landlordId: 'L',
        landlordName: 'Lan',
        tenantId: 'T',
        tenantName: 'Tess',
        rentCentavos: 1000000,
        depositCentavos: 0,
        advanceCentavos: 1000000,
        startDate: DateTime(2027, 6, 1),
        endDate: DateTime(2028, 5, 31),
        paymentDueDay: 5,
        status: LeaseStatus.active,
        landlordSignedAt: DateTime(2027, 5, 1),
        tenantSignedAt: DateTime(2027, 5, 1),
      );
      final adv = Payment(
        id: PaymentRules.paymentId('LA', PaymentType.advance),
        leaseId: 'LA',
        propertyTitle: 'H',
        tenantId: 'T',
        tenantName: 'Tess',
        landlordId: 'L',
        landlordName: 'Lan',
        type: PaymentType.advance,
        amountCentavos: 1000000,
        status: PaymentStatus.paid,
        paidAt: DateTime(2027, 5, 20),
      );
      final a = _compute(leases: [l], payments: [adv], properties: [_prop('p1')]);
      expect(a.overdueCentavos, 0);
      expect(a.collectionRatePct, 100);
    });

    test('leases ending within 60 days are flagged; ended-but-not-expired ones are not occupied', () {
      final soon = _compute(leases: [_lease('L1', 'p1', end: DateTime(2027, 7, 20))], properties: [_prop('p1')]);
      expect(soon.expiringSoon, 1);
      final past = _compute(leases: [_lease('L1', 'p1', end: DateTime(2027, 6, 1))], properties: [_prop('p1')]);
      expect(past.expiringSoon, 0);
      expect(past.occupiedCount, 0);
    });
  });

  group('maintenance', () {
    test('open, overdue, averages, target share, cost and categories', () {
      final m = AnalyticsRules.maintenanceStats([
        _req('r1',
            status: MaintenanceStatus.closed,
            created: DateTime(2027, 5, 1),
            resolved: DateTime(2027, 5, 2),
            cost: 50000),
        _req('r2',
            priority: MaintenancePriority.urgent,
            status: MaintenanceStatus.resolved,
            category: MaintenanceCategory.electrical,
            created: DateTime(2027, 5, 10),
            resolved: DateTime(2027, 5, 13),
            cost: 30000),
        _req('r3', priority: MaintenancePriority.high, created: DateTime(2027, 6, 1)),
        _req('r4', status: MaintenanceStatus.cancelled, created: DateTime(2027, 6, 1)),
      ], _now);
      expect(m.total, 3);
      expect(m.open, 1);
      expect(m.overdue, 1);
      expect(m.resolved, 2);
      expect(m.avgResolutionHours, 48);
      expect(m.withinTargetPct, 50);
      expect(m.costLast12MonthsCentavos, 80000);
      expect(m.byCategory[MaintenanceCategory.plumbing], 2);
      expect(m.byCategory[MaintenanceCategory.electrical], 1);
    });

    test('repair cost older than the 12-month window is left out', () {
      final m = AnalyticsRules.maintenanceStats([
        _req('old',
            status: MaintenanceStatus.closed,
            created: DateTime(2025, 1, 1),
            resolved: DateTime(2025, 1, 2),
            cost: 99999),
      ], _now);
      expect(m.costLast12MonthsCentavos, 0);
    });
  });

  group('funnel', () {
    test('withdrawn applications do not count; approved includes leased', () {
      final a = _compute(
        applications: [
          _app(ApplicationStatus.submitted),
          _app(ApplicationStatus.approved),
          _app(ApplicationStatus.leased),
          _app(ApplicationStatus.withdrawn),
        ],
        properties: [_prop('p1', views: 150, favorites: 10, inquiries: 6)],
      );
      expect(a.funnel.views, 150);
      expect(a.funnel.saves, 10);
      expect(a.funnel.inquiries, 6);
      expect(a.funnel.applications, 3);
      expect(a.funnel.approved, 2);
      expect(a.funnel.leased, 1);
      expect(a.funnel.viewToApplicationPct, 2.0);
      expect(a.funnel.applicationToLeasePct, closeTo(100 / 3, 1e-9));
    });
  });

  group('labels', () {
    test('hours and percentages', () {
      expect(AnalyticsRules.hoursLabel(null), '-');
      expect(AnalyticsRules.hoursLabel(5.4), '5 h');
      expect(AnalyticsRules.hoursLabel(60), '2.5 days');
      expect(AnalyticsRules.pctLabel(null), '-');
      expect(AnalyticsRules.pctLabel(83.3), '83%');
    });
  });
}
