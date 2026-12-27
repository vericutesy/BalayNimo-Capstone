/// Pure-Dart payment entities and rules (no Firebase imports).
/// Grace period, late fee and period keys mirror functions/src/pricing.ts.
library;

import 'package:balaynimo/features/leases/domain/lease.dart';

enum PaymentType {
  rent('rent', 'Rent'),
  deposit('deposit', 'Security deposit'),
  advance('advance', 'Advance rent');

  const PaymentType(this.key, this.label);
  final String key;
  final String label;

  static PaymentType parse(String? v) => PaymentType.values
      .firstWhere((e) => e.key == v, orElse: () => PaymentType.rent);
}

enum PaymentStatus {
  pending('pending', 'Pending'),
  paid('paid', 'Paid'),
  failed('failed', 'Failed');

  const PaymentStatus(this.key, this.label);
  final String key;
  final String label;

  static PaymentStatus parse(String? v) => PaymentStatus.values
      .firstWhere((e) => e.key == v, orElse: () => PaymentStatus.pending);
}

class Payment {
  const Payment({
    required this.id,
    required this.leaseId,
    required this.propertyTitle,
    required this.tenantId,
    required this.tenantName,
    required this.landlordId,
    required this.landlordName,
    required this.type,
    required this.amountCentavos,
    this.period,
    this.lateFeeCentavos = 0,
    this.status = PaymentStatus.pending,
    this.method,
    this.receiptNo,
    this.paidAt,
    this.createdAt,
  });

  final String id;
  final String leaseId;
  final String propertyTitle;
  final String tenantId;
  final String tenantName;
  final String landlordId;
  final String landlordName;
  final PaymentType type;

  /// `YYYY-MM` for rent payments, otherwise null.
  final String? period;
  final int amountCentavos;
  final int lateFeeCentavos;
  final PaymentStatus status;

  /// `gcash`, `maya` or `other` once paid.
  final String? method;
  final String? receiptNo;
  final DateTime? paidAt;
  final DateTime? createdAt;

  bool get isPaid => status == PaymentStatus.paid;

  String get title => type == PaymentType.rent ? 'Rent $period' : type.label;

  String get methodLabel => switch (method) {
        'gcash' => 'GCash',
        'maya' => 'Maya',
        null => '-',
        _ => 'Other',
      };
}

enum PeriodStatus { paid, covered, upcoming, due, overdue }

/// One month of the rent schedule.
class RentPeriod {
  const RentPeriod({
    required this.key,
    required this.dueDate,
    required this.rentCentavos,
    required this.status,
    this.lateFeeCentavos = 0,
    this.payment,
  });
  final String key;
  final DateTime dueDate;
  final int rentCentavos;
  final PeriodStatus status;
  final int lateFeeCentavos;
  final Payment? payment;

  int get amountDueCentavos => rentCentavos + lateFeeCentavos;
  bool get payable =>
      status != PeriodStatus.paid && status != PeriodStatus.covered;
}

class PaymentRules {
  const PaymentRules._();

  static const graceDays = 3;
  static const lateFeeRate = 0.03;

  /// Months before the due date a period is flagged "due" (otherwise "upcoming").
  static const dueSoonDays = 7;

  static String periodKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}';

  static String paymentId(String leaseId, PaymentType type, [String? period]) =>
      type == PaymentType.rent
          ? '${leaseId}_rent_$period'
          : '${leaseId}_${type.key}';

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static int daysBetween(DateTime a, DateTime b) =>
      _day(b).difference(_day(a)).inDays;

  /// Every rent due date inside the lease term, in order.
  static List<DateTime> dueDates(Lease l) {
    final start = _day(l.startDate), end = _day(l.endDate);
    final out = <DateTime>[];
    var y = start.year, m = start.month;
    while (
        DateTime(y, m, 1).isBefore(end) || (y == end.year && m == end.month)) {
      final d = DateTime(y, m, l.paymentDueDay);
      if (!d.isBefore(start) && !d.isAfter(end)) out.add(d);
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }
    return out;
  }

  /// Flat fee, once per overdue month, only after the grace period.
  static int lateFee(int rentCentavos, DateTime due, DateTime today) =>
      daysBetween(due, today) > graceDays
          ? (rentCentavos * lateFeeRate).round()
          : 0;

  /// Advance rent covers the first N months, where N = advance / rent.
  static int monthsCoveredByAdvance(Lease l) =>
      l.rentCentavos <= 0 ? 0 : l.advanceCentavos ~/ l.rentCentavos;

  static List<RentPeriod> buildSchedule(
    Lease l,
    List<Payment> payments,
    DateTime now,
  ) {
    final today = _day(now);
    final byId = {for (final p in payments) p.id: p};
    final advancePaid =
        byId[paymentId(l.id, PaymentType.advance)]?.isPaid ?? false;
    final covered = advancePaid ? monthsCoveredByAdvance(l) : 0;

    final out = <RentPeriod>[];
    final dues = dueDates(l);
    for (var i = 0; i < dues.length; i++) {
      final due = dues[i];
      final key = periodKey(due);
      final pay = byId[paymentId(l.id, PaymentType.rent, key)];
      PeriodStatus status;
      var fee = 0;
      if (pay != null && pay.isPaid) {
        status = PeriodStatus.paid;
      } else if (i < covered) {
        status = PeriodStatus.covered;
      } else {
        final d = daysBetween(due, today); // > 0 means past due
        if (d > graceDays) {
          status = PeriodStatus.overdue;
          fee = lateFee(l.rentCentavos, due, today);
        } else if (d >= -dueSoonDays) {
          status = PeriodStatus.due;
        } else {
          status = PeriodStatus.upcoming;
        }
      }
      out.add(RentPeriod(
        key: key,
        dueDate: due,
        rentCentavos: l.rentCentavos,
        status: status,
        lateFeeCentavos: fee,
        payment: pay,
      ));
    }
    return out;
  }

  static int totalPaid(Iterable<Payment> payments) =>
      payments.where((p) => p.isPaid).fold(0, (a, p) => a + p.amountCentavos);

  static int totalOutstanding(Iterable<RentPeriod> periods) => periods
      .where((p) => p.status == PeriodStatus.overdue)
      .fold(0, (a, p) => a + p.amountDueCentavos);

  /// What a tenant pays up front: deposit + advance (months of rent each).
  static int moveInCost({
    required int rentCentavos,
    required int depositMonths,
    required int advanceMonths,
  }) =>
      rentCentavos * (depositMonths + advanceMonths);
}
