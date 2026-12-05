import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/applications/domain/application.dart';

RentalApplication _app({
  ApplicationStatus status = ApplicationStatus.submitted,
  VisitStatus visit = VisitStatus.none,
}) =>
    RentalApplication(
      id: 't_p',
      propertyId: 'p',
      propertyTitle: 'Home',
      landlordId: 'l',
      tenantId: 't',
      tenantName: 'Tess',
      rentCentavos: 1000000,
      moveInDate: DateTime(2027, 2, 1),
      leaseMonths: 12,
      occupants: 2,
      status: status,
      visitStatus: visit,
    );

String? _validate({
  bool verified = true,
  DateTime? moveIn,
  int lease = 12,
  int occupants = 2,
  String message = '',
}) =>
    ApplicationRules.validateApply(
      tenantVerified: verified,
      moveIn: moveIn ?? DateTime(2027, 2, 1),
      leaseMonths: lease,
      occupants: occupants,
      message: message,
      minLease: 6,
      maxLease: 24,
      maxOccupants: 4,
      today: DateTime(2027, 1, 10),
    );

void main() {
  test('application id is tenant_property', () {
    expect(RentalApplication.idFor('u1', 'p9'), 'u1_p9');
  });

  group('landlord status moves', () {
    test('allowed', () {
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.submitted, ApplicationStatus.underReview), isTrue);
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.underReview, ApplicationStatus.approved), isTrue);
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.approved, ApplicationStatus.leased), isTrue);
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.approved, ApplicationStatus.rejected), isTrue);
    });
    test('forbidden', () {
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.rejected, ApplicationStatus.approved), isFalse);
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.withdrawn, ApplicationStatus.approved), isFalse);
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.submitted, ApplicationStatus.leased), isFalse);
      expect(ApplicationRules.landlordCanMove(
          ApplicationStatus.leased, ApplicationStatus.rejected), isFalse);
    });
  });

  test('tenant withdraw and reapply', () {
    expect(ApplicationRules.tenantCanWithdraw(ApplicationStatus.submitted), isTrue);
    expect(ApplicationRules.tenantCanWithdraw(ApplicationStatus.approved), isTrue);
    expect(ApplicationRules.tenantCanWithdraw(ApplicationStatus.leased), isFalse);
    expect(ApplicationRules.tenantCanWithdraw(ApplicationStatus.rejected), isFalse);
    expect(ApplicationRules.tenantCanReapply(ApplicationStatus.withdrawn), isTrue);
    expect(ApplicationRules.tenantCanReapply(ApplicationStatus.rejected), isFalse);
  });

  group('visit flow', () {
    test('landlord may propose while open and undecided', () {
      expect(ApplicationRules.landlordCanProposeVisit(_app()), isTrue);
      expect(ApplicationRules.landlordCanProposeVisit(
          _app(visit: VisitStatus.declined)), isTrue);
      expect(ApplicationRules.landlordCanProposeVisit(
          _app(status: ApplicationStatus.approved)), isFalse);
      expect(ApplicationRules.landlordCanProposeVisit(
          _app(visit: VisitStatus.confirmed)), isFalse);
    });
    test('tenant responds only to a proposal', () {
      expect(ApplicationRules.tenantCanRespondToVisit(
          _app(visit: VisitStatus.proposed)), isTrue);
      expect(ApplicationRules.tenantCanRespondToVisit(_app()), isFalse);
    });
    test('landlord completes only a confirmed visit', () {
      expect(ApplicationRules.landlordCanCompleteVisit(
          _app(visit: VisitStatus.confirmed)), isTrue);
      expect(ApplicationRules.landlordCanCompleteVisit(
          _app(visit: VisitStatus.proposed)), isFalse);
    });
    test('visit must be in the future', () {
      final now = DateTime(2027, 1, 1, 12);
      expect(ApplicationRules.validateVisit(now.add(const Duration(hours: 1)), now), isNull);
      expect(ApplicationRules.validateVisit(now.subtract(const Duration(hours: 1)), now),
          isNotNull);
    });
  });

  group('validateApply', () {
    test('valid', () => expect(_validate(), isNull));
    test('unverified', () => expect(_validate(verified: false), contains('Verify')));
    test('past move-in', () => expect(_validate(moveIn: DateTime(2027, 1, 1)), contains('past')));
    test('move-in today is fine', () => expect(_validate(moveIn: DateTime(2027, 1, 10)), isNull));
    test('lease out of range', () {
      expect(_validate(lease: 3), contains('6-24'));
      expect(_validate(lease: 36), contains('6-24'));
    });
    test('occupants', () {
      expect(_validate(occupants: 0), isNotNull);
      expect(_validate(occupants: 5), contains('4'));
    });
    test('message length', () => expect(_validate(message: 'x' * 501), isNotNull));
  });

  test('statuses parse and report openness', () {
    expect(ApplicationStatus.parse('under_review'), ApplicationStatus.underReview);
    expect(ApplicationStatus.parse('nonsense'), ApplicationStatus.submitted);
    expect(ApplicationStatus.approved.isOpen, isTrue);
    expect(ApplicationStatus.leased.isOpen, isFalse);
  });

  test('match snapshot round-trips', () {
    const m = MatchSnapshot(compatibility: 80, suitability: 72, dealBreakers: ['Pets are not allowed']);
    final back = MatchSnapshot.fromMap(m.toMap());
    expect(back.compatibility, 80);
    expect(back.suitability, 72);
    expect(back.dealBreakers, ['Pets are not allowed']);
  });
}
