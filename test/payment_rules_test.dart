import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';

Lease _lease({
  int rent = 1000000,
  int advance = 1000000,
  DateTime? start,
  DateTime? end,
  int dueDay = 5,
}) =>
    Lease(
      id: 'L1',
      propertyId: 'p',
      propertyTitle: 'Home',
      landlordId: 'l',
      landlordName: 'Lan',
      tenantId: 't',
      tenantName: 'Ten',
      rentCentavos: rent,
      depositCentavos: 2000000,
      advanceCentavos: advance,
      startDate: start ?? DateTime(2027, 1, 1),
      endDate: end ?? DateTime(2027, 12, 31),
      paymentDueDay: dueDay,
      status: LeaseStatus.active,
    );

Payment _pay(String id, PaymentType type,
        {PaymentStatus status = PaymentStatus.paid, String? period, int amount = 1000000}) =>
    Payment(
      id: id,
      leaseId: 'L1',
      propertyTitle: 'Home',
      tenantId: 't',
      tenantName: 'Ten',
      landlordId: 'l',
      landlordName: 'Lan',
      type: type,
      period: period,
      amountCentavos: amount,
      status: status,
    );

void main() {
  test('payment ids match the server (functions/src/pricing.ts)', () {
    expect(PaymentRules.paymentId('L1', PaymentType.rent, '2027-03'), 'L1_rent_2027-03');
    expect(PaymentRules.paymentId('L1', PaymentType.deposit), 'L1_deposit');
    expect(PaymentRules.paymentId('L1', PaymentType.advance), 'L1_advance');
    expect(PaymentRules.periodKey(DateTime(2027, 3, 5)), '2027-03');
  });

  group('due dates', () {
    test('12 months give 12 due dates', () {
      final d = PaymentRules.dueDates(_lease());
      expect(d.length, 12);
      expect(d.first, DateTime(2027, 1, 5));
      expect(d.last, DateTime(2027, 12, 5));
    });
    test('first month is skipped when the lease starts after the due day', () {
      final d = PaymentRules.dueDates(_lease(start: DateTime(2027, 1, 20), end: DateTime(2028, 1, 19)));
      expect(d.first, DateTime(2027, 2, 5));
      expect(d.last, DateTime(2028, 1, 5));
      expect(d.length, 12);
    });
    test('crosses a year boundary', () {
      final d = PaymentRules.dueDates(_lease(start: DateTime(2027, 11, 1), end: DateTime(2028, 2, 29)));
      expect(d.map(PaymentRules.periodKey), ['2027-11', '2027-12', '2028-01', '2028-02']);
    });
  });

  group('late fee', () {
    final due = DateTime(2027, 3, 5);
    test('none inside grace', () {
      expect(PaymentRules.lateFee(1000000, due, DateTime(2027, 3, 5)), 0);
      expect(PaymentRules.lateFee(1000000, due, DateTime(2027, 3, 8)), 0);
    });
    test('3 percent after grace', () {
      expect(PaymentRules.lateFee(1000000, due, DateTime(2027, 3, 9)), 30000);
    });
  });

  group('schedule', () {
    test('statuses by date', () {
      final l = _lease(advance: 0);
      final s = PaymentRules.buildSchedule(l, const [], DateTime(2027, 3, 20));
      expect(s[0].status, PeriodStatus.overdue); // Jan
      expect(s[1].status, PeriodStatus.overdue); // Feb
      expect(s[2].status, PeriodStatus.overdue); // Mar 5, 15 days late
      expect(s[2].lateFeeCentavos, 30000);
      expect(s[2].amountDueCentavos, 1030000);
      expect(s[3].status, PeriodStatus.upcoming); // Apr 5 is >7 days away
    });
    test('due window before and after the due date', () {
      final l = _lease(advance: 0, start: DateTime(2027, 3, 1), end: DateTime(2027, 4, 30));
      expect(PaymentRules.buildSchedule(l, const [], DateTime(2027, 2, 27))[0].status, PeriodStatus.due);
      expect(PaymentRules.buildSchedule(l, const [], DateTime(2027, 2, 20))[0].status, PeriodStatus.upcoming);
      expect(PaymentRules.buildSchedule(l, const [], DateTime(2027, 3, 8))[0].status, PeriodStatus.due);
      expect(PaymentRules.buildSchedule(l, const [], DateTime(2027, 3, 9))[0].status, PeriodStatus.overdue);
    });
    test('paid period is paid, with its payment attached', () {
      final l = _lease(advance: 0);
      final pay = _pay('L1_rent_2027-01', PaymentType.rent, period: '2027-01');
      final s = PaymentRules.buildSchedule(l, [pay], DateTime(2027, 3, 20));
      expect(s[0].status, PeriodStatus.paid);
      expect(s[0].payment, same(pay));
      expect(s[0].payable, isFalse);
    });
    test('a pending (unpaid) payment does not count as paid', () {
      final l = _lease(advance: 0);
      final pay = _pay('L1_rent_2027-01', PaymentType.rent,
          period: '2027-01', status: PaymentStatus.pending);
      expect(PaymentRules.buildSchedule(l, [pay], DateTime(2027, 3, 20))[0].status,
          PeriodStatus.overdue);
    });
    test('paid advance covers the first months', () {
      final l = _lease(advance: 2000000); // two months
      final adv = _pay('L1_advance', PaymentType.advance, amount: 2000000);
      final s = PaymentRules.buildSchedule(l, [adv], DateTime(2027, 3, 20));
      expect(s[0].status, PeriodStatus.covered);
      expect(s[1].status, PeriodStatus.covered);
      expect(s[2].status, PeriodStatus.overdue);
      // unpaid advance covers nothing
      final none = PaymentRules.buildSchedule(l, const [], DateTime(2027, 3, 20));
      expect(none[0].status, PeriodStatus.overdue);
    });
  });

  test('totals', () {
    final pays = [
      _pay('a', PaymentType.rent, period: '2027-01', amount: 1000000),
      _pay('b', PaymentType.deposit, amount: 2000000),
      _pay('c', PaymentType.rent, period: '2027-02', status: PaymentStatus.pending),
    ];
    expect(PaymentRules.totalPaid(pays), 3000000);
    final l = _lease(advance: 0);
    final s = PaymentRules.buildSchedule(l, const [], DateTime(2027, 2, 20));
    // Jan and Feb overdue (Feb 5 is 15 days late): 1,000,000 + 30,000 each
    expect(PaymentRules.totalOutstanding(s), 2060000);
  });

  test('move-in cost estimate', () {
    expect(
        PaymentRules.moveInCost(rentCentavos: 1000000, depositMonths: 2, advanceMonths: 1),
        3000000);
  });

  test('payment helpers', () {
    final p = _pay('x', PaymentType.rent, period: '2027-03');
    expect(p.title, 'Rent 2027-03');
    expect(_pay('y', PaymentType.deposit).title, 'Security deposit');
    expect(PaymentType.parse('advance'), PaymentType.advance);
    expect(PaymentStatus.parse('zzz'), PaymentStatus.pending);
  });
}
