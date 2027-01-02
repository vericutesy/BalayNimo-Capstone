/// Pure-Dart entities and rules for rental applications (no Firebase imports).
library;

enum ApplicationStatus {
  submitted('submitted', 'Submitted'),
  underReview('under_review', 'Under review'),
  approved('approved', 'Approved'),
  rejected('rejected', 'Rejected'),
  withdrawn('withdrawn', 'Withdrawn'),
  leased('leased', 'Leased');

  const ApplicationStatus(this.key, this.label);
  final String key;
  final String label;

  static ApplicationStatus parse(String? v) => ApplicationStatus.values
      .firstWhere((e) => e.key == v, orElse: () => ApplicationStatus.submitted);

  /// Still waiting on a decision or on lease creation.
  bool get isOpen =>
      this == submitted || this == underReview || this == approved;
}

enum VisitStatus {
  none('none', 'No visit'),
  proposed('proposed', 'Visit proposed'),
  confirmed('confirmed', 'Visit confirmed'),
  declined('declined', 'Visit declined'),
  completed('completed', 'Visit done'),
  cancelled('cancelled', 'Visit cancelled');

  const VisitStatus(this.key, this.label);
  final String key;
  final String label;

  static VisitStatus parse(String? v) => VisitStatus.values
      .firstWhere((e) => e.key == v, orElse: () => VisitStatus.none);
}

/// Score frozen at apply time so the landlord sees what the tenant saw.
class MatchSnapshot {
  const MatchSnapshot({
    this.compatibility = 0,
    this.suitability = 0,
    this.dealBreakers = const [],
  });
  final int compatibility;
  final int suitability;
  final List<String> dealBreakers;

  Map<String, dynamic> toMap() => {
        'compatibility': compatibility,
        'suitability': suitability,
        'dealBreakers': dealBreakers,
      };

  factory MatchSnapshot.fromMap(Map<String, dynamic>? m) => MatchSnapshot(
        compatibility: (m?['compatibility'] as num?)?.toInt() ?? 0,
        suitability: (m?['suitability'] as num?)?.toInt() ?? 0,
        dealBreakers:
            ((m?['dealBreakers'] as List?) ?? const []).cast<String>(),
      );
}

class RentalApplication {
  const RentalApplication({
    required this.id,
    required this.propertyId,
    required this.propertyTitle,
    required this.landlordId,
    required this.tenantId,
    required this.tenantName,
    required this.rentCentavos,
    required this.moveInDate,
    required this.leaseMonths,
    required this.occupants,
    this.landlordName = '',
    this.message = '',
    this.status = ApplicationStatus.submitted,
    this.rejectReason,
    this.visitAt,
    this.visitStatus = VisitStatus.none,
    this.visitBy,
    this.tenantVerified = false,
    this.match = const MatchSnapshot(),
    this.createdAt,
    this.updatedAt,
  });

  /// `{tenantId}_{propertyId}`: one application per tenant per listing.
  final String id;
  final String propertyId;
  final String propertyTitle;
  final String landlordId;
  final String landlordName;
  final String tenantId;
  final String tenantName;
  final int rentCentavos;
  final DateTime moveInDate;
  final int leaseMonths;
  final int occupants;
  final String message;
  final ApplicationStatus status;
  final String? rejectReason;
  final DateTime? visitAt;
  final VisitStatus visitStatus;
  final String? visitBy; // who last proposed or cancelled
  final bool tenantVerified;
  final MatchSnapshot match;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static String idFor(String tenantId, String propertyId) =>
      '${tenantId}_$propertyId';
}

class ApplicationRules {
  const ApplicationRules._();

  static const maxMessageLength = 500;

  /// Landlord status moves (mirrors firestore.rules).
  static const _landlordMoves = <ApplicationStatus, Set<ApplicationStatus>>{
    ApplicationStatus.submitted: {
      ApplicationStatus.underReview,
      ApplicationStatus.approved,
      ApplicationStatus.rejected,
    },
    ApplicationStatus.underReview: {
      ApplicationStatus.approved,
      ApplicationStatus.rejected,
    },
    ApplicationStatus.approved: {
      ApplicationStatus.rejected,
      ApplicationStatus.leased,
    },
  };

  static bool landlordCanMove(ApplicationStatus from, ApplicationStatus to) =>
      _landlordMoves[from]?.contains(to) ?? false;

  /// Tenants may withdraw any open application.
  static bool tenantCanWithdraw(ApplicationStatus s) => s.isOpen;

  /// A withdrawn application can be re-submitted; a rejected one cannot.
  static bool tenantCanReapply(ApplicationStatus s) =>
      s == ApplicationStatus.withdrawn;

  static bool landlordCanProposeVisit(RentalApplication a) =>
      (a.status == ApplicationStatus.submitted ||
          a.status == ApplicationStatus.underReview) &&
      (a.visitStatus == VisitStatus.none ||
          a.visitStatus == VisitStatus.declined ||
          a.visitStatus == VisitStatus.proposed);

  static bool tenantCanRespondToVisit(RentalApplication a) =>
      a.visitStatus == VisitStatus.proposed && a.status.isOpen;

  static bool landlordCanCompleteVisit(RentalApplication a) =>
      a.visitStatus == VisitStatus.confirmed && a.status.isOpen;

  /// The side that did not propose the time confirms or declines it.
  static bool canRespond(RentalApplication a, String uid) =>
      a.visitStatus == VisitStatus.proposed &&
      a.status.isOpen &&
      (a.visitBy ?? a.landlordId) != uid;

  static bool canReschedule(RentalApplication a) =>
      a.status.isOpen &&
      a.visitStatus != VisitStatus.none &&
      a.visitStatus != VisitStatus.completed;

  static bool canCancelVisit(RentalApplication a) =>
      a.status.isOpen &&
      (a.visitStatus == VisitStatus.proposed ||
          a.visitStatus == VisitStatus.confirmed);

  /// Returns an error message, or null when the application may be submitted.
  static String? validateApply({
    required bool tenantVerified,
    required DateTime moveIn,
    required int leaseMonths,
    required int occupants,
    required String message,
    required int minLease,
    required int maxLease,
    required int maxOccupants,
    required DateTime today,
  }) {
    if (!tenantVerified) return 'Verify your account before applying.';
    final t = DateTime(today.year, today.month, today.day);
    if (DateTime(moveIn.year, moveIn.month, moveIn.day).isBefore(t)) {
      return 'Move-in date cannot be in the past.';
    }
    if (leaseMonths < minLease || leaseMonths > maxLease) {
      return 'This home accepts leases of $minLease-$maxLease months.';
    }
    if (occupants < 1) return 'Enter the number of occupants.';
    if (occupants > maxOccupants) {
      return 'This home allows up to $maxOccupants occupants.';
    }
    if (message.length > maxMessageLength) {
      return 'Message is too long (max $maxMessageLength characters).';
    }
    return null;
  }

  /// A visit must be proposed in the future.
  static String? validateVisit(DateTime at, DateTime now) =>
      at.isAfter(now) ? null : 'Pick a time in the future.';
}