import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/leases/domain/lease.dart';

Lease _lease({
  LeaseStatus status = LeaseStatus.active,
  DateTime? start,
  DateTime? end,
  int dueDay = 5,
  DateTime? landlordSigned,
  DateTime? tenantSigned,
  LeaseRequest? request,
}) =>
    Lease(
      id: 't_p',
      propertyId: 'p',
      propertyTitle: 'Home',
      landlordId: 'L',
      landlordName: 'Lan',
      tenantId: 'T',
      tenantName: 'Ten',
      rentCentavos: 1000000,
      depositCentavos: 2000000,
      advanceCentavos: 1000000,
      startDate: start ?? DateTime(2027, 1, 1),
      endDate: end ?? DateTime(2027, 12, 31),
      paymentDueDay: dueDay,
      status: status,
      landlordSignedAt: landlordSigned,
      tenantSignedAt: tenantSigned,
      request: request,
    );

void main() {
  group('dates', () {
    test('addMonths clamps the day', () {
      expect(LeaseRules.addMonths(DateTime(2027, 1, 31), 1), DateTime(2027, 2, 28));
      expect(LeaseRules.addMonths(DateTime(2028, 1, 31), 1), DateTime(2028, 2, 29));
      expect(LeaseRules.addMonths(DateTime(2027, 11, 15), 3), DateTime(2028, 2, 15));
    });
    test('12 month lease ends the day before the anniversary', () {
      expect(LeaseRules.endDateFor(DateTime(2027, 1, 1), 12), DateTime(2027, 12, 31));
      expect(LeaseRules.endDateFor(DateTime(2027, 1, 15), 6), DateTime(2027, 7, 14));
    });
    test('termMonths inverts endDateFor', () {
      for (final m in [1, 3, 6, 12, 24]) {
        final s = DateTime(2027, 3, 15);
        expect(LeaseRules.termMonths(s, LeaseRules.endDateFor(s, m)), m);
      }
    });
  });

  group('signing', () {
    test('status after sign', () {
      expect(LeaseRules.statusAfterSign(landlordSigned: true, tenantSigned: false),
          LeaseStatus.pendingSignature);
      expect(LeaseRules.statusAfterSign(landlordSigned: true, tenantSigned: true),
          LeaseStatus.active);
    });
    test('each party signs once', () {
      final l = _lease(status: LeaseStatus.pendingSignature);
      expect(LeaseRules.canSign(l, 'L'), isTrue);
      expect(LeaseRules.canSign(l, 'T'), isTrue);
      expect(LeaseRules.canSign(l, 'X'), isFalse);
      final signed = _lease(
          status: LeaseStatus.pendingSignature, landlordSigned: DateTime(2027, 1, 1));
      expect(LeaseRules.canSign(signed, 'L'), isFalse);
      expect(LeaseRules.canSign(signed, 'T'), isTrue);
      expect(signed.fullySigned, isFalse);
    });
    test('cannot sign an active lease', () {
      expect(LeaseRules.canSign(_lease(), 'T'), isFalse);
    });
  });

  group('due dates and expiry', () {
    test('next due date this month or next', () {
      final l = _lease();
      expect(LeaseRules.nextDueDate(l, DateTime(2027, 3, 2)), DateTime(2027, 3, 5));
      expect(LeaseRules.nextDueDate(l, DateTime(2027, 3, 5)), DateTime(2027, 3, 5));
      expect(LeaseRules.nextDueDate(l, DateTime(2027, 3, 6)), DateTime(2027, 4, 5));
    });
    test('no due date after the lease ends', () {
      expect(LeaseRules.nextDueDate(_lease(), DateTime(2028, 2, 1)), isNull);
    });
    test('first due date respects start date', () {
      final l = _lease(start: DateTime(2027, 1, 20));
      expect(LeaseRules.nextDueDate(l, DateTime(2027, 1, 1)), DateTime(2027, 2, 5));
    });
    test('effective status flips to expired after end', () {
      expect(LeaseRules.effectiveStatus(_lease(), DateTime(2027, 6, 1)), LeaseStatus.active);
      expect(LeaseRules.effectiveStatus(_lease(), DateTime(2028, 1, 1)), LeaseStatus.expired);
      expect(
          LeaseRules.effectiveStatus(
              _lease(status: LeaseStatus.terminated), DateTime(2028, 1, 1)),
          LeaseStatus.terminated);
    });
    test('days remaining', () {
      expect(LeaseRules.daysRemaining(_lease(), DateTime(2027, 12, 1)), 30);
    });
  });

  group('requests', () {
    test('renewal only by tenant in the last 60 days', () {
      final l = _lease();
      expect(LeaseRules.canRequestRenewal(l, 'T', DateTime(2027, 11, 15)), isTrue);
      expect(LeaseRules.canRequestRenewal(l, 'T', DateTime(2027, 6, 1)), isFalse);
      expect(LeaseRules.canRequestRenewal(l, 'L', DateTime(2027, 11, 15)), isFalse);
      expect(LeaseRules.canRequestRenewal(l, 'T', DateTime(2028, 2, 1)), isFalse);
    });
    test('termination by either party while active', () {
      expect(LeaseRules.canRequestTermination(_lease(), 'T'), isTrue);
      expect(LeaseRules.canRequestTermination(_lease(), 'L'), isTrue);
      expect(LeaseRules.canRequestTermination(_lease(), 'X'), isFalse);
      expect(
          LeaseRules.canRequestTermination(
              _lease(status: LeaseStatus.pendingSignature), 'T'),
          isFalse);
    });
    test('only the other party resolves', () {
      final l = _lease(
        status: LeaseStatus.terminationRequested,
        request: const LeaseRequest(
            kind: LeaseRequestKind.termination, byUid: 'T', reason: 'moving'),
      );
      expect(LeaseRules.canResolveRequest(l, 'L'), isTrue);
      expect(LeaseRules.canResolveRequest(l, 'T'), isFalse);
      expect(LeaseRules.canResolveRequest(l, 'X'), isFalse);
      expect(LeaseRules.canResolveRequest(_lease(), 'L'), isFalse);
    });
  });

  group('validateTerms', () {
    String? v({int rent = 1, int dep = 0, int adv = 0, int day = 5, bool endAfter = true}) =>
        LeaseRules.validateTerms(
          rentCentavos: rent,
          depositCentavos: dep,
          advanceCentavos: adv,
          start: DateTime(2027, 1, 1),
          end: endAfter ? DateTime(2027, 12, 31) : DateTime(2026, 12, 31),
          dueDay: day,
        );
    test('valid', () => expect(v(), isNull));
    test('rent', () => expect(v(rent: 0), isNotNull));
    test('negative deposit', () => expect(v(dep: -1), isNotNull));
    test('end before start', () => expect(v(endAfter: false), isNotNull));
    test('due day bounds', () {
      expect(v(day: 0), isNotNull);
      expect(v(day: 29), isNotNull);
      expect(v(day: 28), isNull);
    });
  });

  test('move-in cost is deposit plus advance', () {
    expect(_lease().moveInCostCentavos, 3000000);
  });

  test('inspection counts damaged items', () {
    const i = Inspection(
      id: 'i',
      type: InspectionType.moveOut,
      createdBy: 'L',
      items: [
        InspectionItem(area: 'Kitchen', condition: ItemCondition.damaged),
        InspectionItem(area: 'Bedroom'),
      ],
    );
    expect(i.damagedCount, 1);
    expect(InspectionType.parse('move_out'), InspectionType.moveOut);
    final back = InspectionItem.fromMap(
        const InspectionItem(area: 'A', condition: ItemCondition.fair, notes: 'n').toMap());
    expect(back.condition, ItemCondition.fair);
    expect(back.notes, 'n');
  });
}
