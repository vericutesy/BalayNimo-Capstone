import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/moderation/domain/moderation.dart';
import 'package:balaynimo/features/payments/domain/payment.dart';

final _now = DateTime(2027, 6, 15, 12);

Report _report(String id, {ReportStatus status = ReportStatus.open, DateTime? at}) => Report(
      id: id,
      reporterId: 'R',
      reporterName: 'Rae',
      targetType: ReportTarget.property,
      targetId: 'p1',
      targetTitle: 'Home',
      reason: ReportReason.scam,
      status: status,
      createdAt: at,
    );

FraudFlag _flag(String id, int score, {FlagStatus status = FlagStatus.open, DateTime? at}) =>
    FraudFlag(
      id: id,
      targetType: ReportTarget.property,
      targetId: id,
      title: id,
      score: score,
      signals: const [],
      status: status,
      createdAt: at,
    );

Payment _pay(
  String id, {
  PaymentStatus status = PaymentStatus.paid,
  int amount = 1000000,
  int fee = 0,
  String? method = 'gcash',
  DateTime? created,
}) =>
    Payment(
      id: id,
      leaseId: 'L',
      propertyTitle: 'Home',
      tenantId: 'T',
      tenantName: 'Tess',
      landlordId: 'LL',
      landlordName: 'Lan',
      type: PaymentType.rent,
      period: '2027-06',
      amountCentavos: amount,
      lateFeeCentavos: fee,
      status: status,
      method: method,
      createdAt: created,
    );

void main() {
  group('report rules', () {
    test('id is reporter_type_target', () {
      expect(ReportRules.idFor('u1', ReportTarget.property, 'p9'), 'u1_property_p9');
      expect(ReportRules.idFor('u1', ReportTarget.dispute, 'T_p'), 'u1_dispute_T_p');
    });

    test('validation', () {
      String? v({ReportReason? reason = ReportReason.scam, String details = '', ReportTarget type = ReportTarget.property, String target = 'p1'}) =>
          ReportRules.validate(
              reporterId: 'u1', type: type, targetId: target, reason: reason, details: details);
      expect(v(reason: null), isNotNull);
      expect(v(), isNull);
      expect(v(type: ReportTarget.user, target: 'u1'), isNotNull);
      expect(v(type: ReportTarget.user, target: 'u2'), isNull);
      expect(v(reason: ReportReason.other, details: 'short'), isNotNull);
      expect(v(reason: ReportReason.other, details: 'This is a longer description'), isNull);
      expect(v(details: 'x' * 501), isNotNull);
    });

    test('queue keeps only open reports, oldest first, undated last', () {
      final q = ReportRules.queue([
        _report('new', at: DateTime(2027, 6, 2)),
        _report('done', status: ReportStatus.resolved, at: DateTime(2027, 1, 1)),
        _report('pending'),
        _report('old', at: DateTime(2027, 5, 1)),
      ]);
      expect(q.map((r) => r.id), ['old', 'new', 'pending']);
    });

    test('parsing falls back safely', () {
      expect(ReportReason.parse('fake_listing'), ReportReason.fakeListing);
      expect(ReportReason.parse('???'), ReportReason.other);
      expect(ReportTarget.parse('dispute'), ReportTarget.dispute);
      expect(ReportStatus.parse(null), ReportStatus.open);
    });
  });

  group('fraud flag queue', () {
    test('open only, highest score first, then oldest', () {
      final q = FlagRules.queue([
        _flag('mid', 50, at: DateTime(2027, 6, 1)),
        _flag('high', 90),
        _flag('cleared', 99, status: FlagStatus.cleared),
        _flag('mid-older', 50, at: DateTime(2027, 5, 1)),
      ]);
      expect(q.map((f) => f.id), ['high', 'mid-older', 'mid']);
      expect(q.first.isHigh, isTrue);
      expect(q.last.isHigh, isFalse);
    });

    test('thresholds mirror the Cloud Function', () {
      expect(FlagRules.flagThreshold, 40);
      expect(FlagRules.highThreshold, 70);
    });
  });

  group('transactions', () {
    test('a pending checkout is stuck only after 24 hours', () {
      final fresh = _pay('a', status: PaymentStatus.pending, created: _now.subtract(const Duration(hours: 5)));
      final old = _pay('b', status: PaymentStatus.pending, created: _now.subtract(const Duration(hours: 30)));
      final paidOld = _pay('c', created: _now.subtract(const Duration(days: 9)));
      final noTime = _pay('d', status: PaymentStatus.pending);
      expect(TransactionRules.isStuck(fresh, _now), isFalse);
      expect(TransactionRules.isStuck(old, _now), isTrue);
      expect(TransactionRules.isStuck(paidOld, _now), isFalse);
      expect(TransactionRules.isStuck(noTime, _now), isFalse);
    });

    test('filters', () {
      final list = [
        _pay('paid'),
        _pay('pending', status: PaymentStatus.pending, created: _now),
        _pay('stuck', status: PaymentStatus.pending, created: _now.subtract(const Duration(days: 2))),
        _pay('failed', status: PaymentStatus.failed),
      ];
      List<String> f(TransactionFilter x) =>
          list.where((p) => TransactionRules.matches(p, x, _now)).map((p) => p.id).toList();
      expect(f(TransactionFilter.all).length, 4);
      expect(f(TransactionFilter.paid), ['paid']);
      expect(f(TransactionFilter.pending), ['pending', 'stuck']);
      expect(f(TransactionFilter.failed), ['failed']);
      expect(f(TransactionFilter.stuck), ['stuck']);
    });

    test('summary totals, late fees and methods', () {
      final s = TransactionRules.summarize([
        _pay('a', amount: 1000000, fee: 30000),
        _pay('b', amount: 500000, method: 'maya'),
        _pay('c', amount: 700000, method: 'gcash'),
        _pay('d', status: PaymentStatus.pending, created: _now.subtract(const Duration(days: 3))),
        _pay('e', status: PaymentStatus.failed),
      ], _now);
      expect(s.count, 5);
      expect(s.paidCount, 3);
      expect(s.paidCentavos, 2200000);
      expect(s.lateFeeCentavos, 30000);
      expect(s.pendingCount, 1);
      expect(s.stuckCount, 1);
      expect(s.failedCount, 1);
      expect(s.byMethod, {'GCash': 1700000, 'Maya': 500000});
    });

    test('empty summary', () {
      final s = TransactionRules.summarize(const [], _now);
      expect(s.count, 0);
      expect(s.byMethod, isEmpty);
    });

    test('newest first, undated on top', () {
      final l = TransactionRules.newestFirst([
        _pay('old', created: DateTime(2027, 1, 1)),
        _pay('pending-ts'),
        _pay('new', created: DateTime(2027, 6, 1)),
      ]);
      expect(l.map((p) => p.id), ['pending-ts', 'new', 'old']);
    });
  });

  group('system stats', () {
    test('totals and attention count', () {
      const s = SystemStats(
        tenants: 10,
        landlords: 4,
        pendingVerifications: 2,
        pendingListings: 3,
        openReports: 1,
        openFlags: 5,
        openAppeals: 1,
        activeListings: 20,
      );
      expect(s.users, 14);
      expect(s.needsAttention, 12);
      expect(const SystemStats().needsAttention, 0);
    });
  });
}
