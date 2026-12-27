/// Pure-Dart landlord analytics (no Firebase, no Flutter). Every figure on the
/// dashboard comes from [LandlordAnalytics.compute] so it can be unit tested and
/// explained in the thesis.
library;

import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/maintenance/domain/maintenance.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';

class MonthAmount {
  const MonthAmount(this.year, this.month, this.centavos);
  final int year;
  final int month;
  final int centavos;

  String get key => PaymentRules.periodKey(DateTime(year, month));
}

class PropertyPerformance {
  const PropertyPerformance({
    required this.propertyId,
    required this.title,
    required this.status,
    required this.views,
    required this.favorites,
    required this.inquiries,
    required this.applications,
    required this.occupied,
  });
  final String propertyId;
  final String title;
  final PropertyStatus status;
  final int views;
  final int favorites;
  final int inquiries;
  final int applications;
  final bool occupied;

  /// Applications per 100 views; null when nobody has viewed it.
  double? get conversionPct => views == 0 ? null : applications * 100 / views;
}

class Funnel {
  const Funnel({
    required this.views,
    required this.saves,
    required this.inquiries,
    required this.applications,
    required this.approved,
    required this.leased,
  });
  final int views;
  final int saves;
  final int inquiries;
  final int applications;
  final int approved;
  final int leased;

  static double? pct(int part, int whole) =>
      whole == 0 ? null : part * 100 / whole;

  double? get viewToApplicationPct => pct(applications, views);
  double? get applicationToLeasePct => pct(leased, applications);
}

class MaintenanceStats {
  const MaintenanceStats({
    required this.total,
    required this.open,
    required this.overdue,
    required this.resolved,
    required this.avgResolutionHours,
    required this.withinTargetPct,
    required this.costLast12MonthsCentavos,
    required this.byCategory,
  });
  final int total;
  final int open;
  final int overdue;
  final int resolved;
  final double? avgResolutionHours;

  /// Share of resolved requests fixed within their priority target; null if none resolved.
  final double? withinTargetPct;
  final int costLast12MonthsCentavos;
  final Map<MaintenanceCategory, int> byCategory;
}

class LandlordAnalytics {
  const LandlordAnalytics({
    required this.monthlyIncome,
    required this.incomeThisMonthCentavos,
    required this.incomeLast12MonthsCentavos,
    required this.listedCount,
    required this.occupiedCount,
    required this.vacantCount,
    required this.overdueTenants,
    required this.overdueCentavos,
    required this.collectionRatePct,
    required this.maintenance,
    required this.funnel,
    required this.properties,
    required this.activeLeases,
    required this.expiringSoon,
  });

  /// Oldest first, exactly [AnalyticsRules.months] entries.
  final List<MonthAmount> monthlyIncome;
  final int incomeThisMonthCentavos;
  final int incomeLast12MonthsCentavos;

  /// Listings that count towards occupancy (active or rented).
  final int listedCount;
  final int occupiedCount;
  final int vacantCount;
  final int overdueTenants;
  final int overdueCentavos;

  /// Share of rent months already past due that are paid or covered; null with no history.
  final double? collectionRatePct;
  final MaintenanceStats maintenance;
  final Funnel funnel;
  final List<PropertyPerformance> properties;
  final int activeLeases;

  /// Live leases ending within [AnalyticsRules.expiringDays] days.
  final int expiringSoon;

  double? get occupancyPct =>
      listedCount == 0 ? null : occupiedCount * 100 / listedCount;

  static LandlordAnalytics compute({
    required List<Lease> leases,
    required List<Payment> payments,
    required List<MaintenanceRequest> maintenance,
    required List<RentalApplication> applications,
    required List<Property> properties,
    required DateTime now,
  }) {
    final live = leases.where((l) => l.status.isLive && l.fullySigned).toList();

    // ---- income ----
    final income = AnalyticsRules.incomeByMonth(payments, now);
    final thisMonth = income.last.centavos;
    final last12 = income.fold<int>(0, (a, m) => a + m.centavos);

    // ---- occupancy ----
    final occupiedIds = {
      for (final l in live)
        if (!l.endDate.isBefore(DateTime(now.year, now.month, now.day)))
          l.propertyId,
    };
    final listed = properties
        .where((p) =>
            p.status == PropertyStatus.active ||
            p.status == PropertyStatus.rented)
        .toList();
    final occupied = listed.where((p) => occupiedIds.contains(p.id)).length;

    // ---- overdue & collection ----
    var overdueCentavos = 0;
    final overdueTenantIds = <String>{};
    var pastDue = 0, settled = 0;
    for (final l in live) {
      final mine = payments.where((p) => p.leaseId == l.id).toList();
      final schedule = PaymentRules.buildSchedule(l, mine, now);
      for (final p in schedule) {
        if (p.status == PeriodStatus.overdue) {
          overdueCentavos += p.amountDueCentavos;
          overdueTenantIds.add(l.tenantId);
        }
        final past = PaymentRules.daysBetween(p.dueDate, now) > 0;
        if (past) {
          pastDue++;
          if (p.status == PeriodStatus.paid || p.status == PeriodStatus.covered) {
            settled++;
          }
        }
      }
    }

    // ---- expiring ----
    final today = DateTime(now.year, now.month, now.day);
    final expiring = live.where((l) {
      final d = PaymentRules.daysBetween(today, l.endDate);
      return d >= 0 && d <= AnalyticsRules.expiringDays;
    }).length;

    // ---- per property + funnel ----
    final perf = [
      for (final p in properties.where((p) =>
          p.status != PropertyStatus.draft &&
          p.status != PropertyStatus.removed))
        PropertyPerformance(
          propertyId: p.id,
          title: p.title,
          status: p.status,
          views: p.stats.views,
          favorites: p.stats.favorites,
          inquiries: p.stats.inquiries,
          applications: p.stats.applications,
          occupied: occupiedIds.contains(p.id),
        ),
    ]..sort((a, b) => b.applications != a.applications
        ? b.applications.compareTo(a.applications)
        : b.views.compareTo(a.views));

    final funnel = Funnel(
      views: properties.fold(0, (a, p) => a + p.stats.views),
      saves: properties.fold(0, (a, p) => a + p.stats.favorites),
      inquiries: properties.fold(0, (a, p) => a + p.stats.inquiries),
      applications: applications
          .where((a) => a.status != ApplicationStatus.withdrawn)
          .length,
      approved: applications
          .where((a) =>
              a.status == ApplicationStatus.approved ||
              a.status == ApplicationStatus.leased)
          .length,
      leased: applications
          .where((a) => a.status == ApplicationStatus.leased)
          .length,
    );

    return LandlordAnalytics(
      monthlyIncome: income,
      incomeThisMonthCentavos: thisMonth,
      incomeLast12MonthsCentavos: last12,
      listedCount: listed.length,
      occupiedCount: occupied,
      vacantCount: listed.length - occupied,
      overdueTenants: overdueTenantIds.length,
      overdueCentavos: overdueCentavos,
      collectionRatePct: pastDue == 0 ? null : settled * 100 / pastDue,
      maintenance: AnalyticsRules.maintenanceStats(maintenance, now),
      funnel: funnel,
      properties: perf,
      activeLeases: live.length,
      expiringSoon: expiring,
    );
  }
}

class AnalyticsRules {
  const AnalyticsRules._();

  /// Months shown in the income chart.
  static const months = 12;
  static const expiringDays = 60;

  /// Paid payments grouped by the month they were paid, oldest first, zero-filled.
  static List<MonthAmount> incomeByMonth(
      Iterable<Payment> payments, DateTime now) {
    final totals = <String, int>{};
    for (final p in payments) {
      final at = p.paidAt;
      if (!p.isPaid || at == null) continue;
      final k = PaymentRules.periodKey(at);
      totals[k] = (totals[k] ?? 0) + p.amountCentavos;
    }
    final out = <MonthAmount>[];
    for (var i = months - 1; i >= 0; i--) {
      final d = DateTime(now.year, now.month - i);
      out.add(
          MonthAmount(d.year, d.month, totals[PaymentRules.periodKey(d)] ?? 0));
    }
    return out;
  }

  static MaintenanceStats maintenanceStats(
      Iterable<MaintenanceRequest> items, DateTime now) {
    final list =
        items.where((r) => r.status != MaintenanceStatus.cancelled).toList();
    final resolvedList =
        list.where((r) => r.resolvedAt != null && r.createdAt != null).toList();
    final onTime = resolvedList
        .where((r) => !r.resolvedAt!.isAfter(MaintenanceRules.slaDeadline(r)))
        .length;
    final cutoff = DateTime(now.year, now.month - (months - 1));
    final cost = list
        .where((r) => r.resolvedAt != null && !r.resolvedAt!.isBefore(cutoff))
        .fold<int>(0, (a, r) => a + (r.costCentavos ?? 0));
    return MaintenanceStats(
      total: list.length,
      open: list.where((r) => r.status.isActive).length,
      overdue: list.where((r) => MaintenanceRules.isOverdue(r, now)).length,
      resolved: resolvedList.length,
      avgResolutionHours: MaintenanceRules.averageResolutionHours(resolvedList),
      withinTargetPct:
          resolvedList.isEmpty ? null : onTime * 100 / resolvedList.length,
      costLast12MonthsCentavos: cost,
      byCategory: MaintenanceRules.countByCategory(list),
    );
  }

  /// Human friendly duration, e.g. `5 h`, `2.5 days`.
  static String hoursLabel(double? h) {
    if (h == null) return '-';
    if (h < 48) return '${h.round()} h';
    return '${(h / 24).toStringAsFixed(1)} days';
  }

  static String pctLabel(double? v) => v == null ? '-' : '${v.round()}%';
}
