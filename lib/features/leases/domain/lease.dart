/// Pure-Dart lease entities and rules (no Firebase imports).
library;

enum LeaseStatus {
  pendingSignature('pending_signature', 'Awaiting signatures'),
  active('active', 'Active'),
  renewalRequested('renewal_requested', 'Renewal requested'),
  terminationRequested('termination_requested', 'Termination requested'),
  terminated('terminated', 'Terminated'),
  expired('expired', 'Expired');

  const LeaseStatus(this.key, this.label);
  final String key;
  final String label;

  static LeaseStatus parse(String? v) =>
      LeaseStatus.values.firstWhere((e) => e.key == v,
          orElse: () => LeaseStatus.pendingSignature);

  bool get isLive =>
      this == active ||
      this == renewalRequested ||
      this == terminationRequested;
}

enum LeaseRequestKind { renewal, termination }

/// A pending renewal or termination request on an active lease.
class LeaseRequest {
  const LeaseRequest({
    required this.kind,
    required this.byUid,
    this.reason = '',
    this.proposedEndDate,
    this.at,
  });
  final LeaseRequestKind kind;
  final String byUid;
  final String reason;

  /// For renewals: the end date the tenant is asking for.
  final DateTime? proposedEndDate;
  final DateTime? at;
}

class Lease {
  const Lease({
    required this.id,
    required this.propertyId,
    required this.propertyTitle,
    required this.landlordId,
    required this.landlordName,
    required this.tenantId,
    required this.tenantName,
    required this.rentCentavos,
    required this.depositCentavos,
    required this.advanceCentavos,
    required this.startDate,
    required this.endDate,
    this.paymentDueDay = 1,
    this.terms = '',
    this.status = LeaseStatus.pendingSignature,
    this.landlordSignedAt,
    this.tenantSignedAt,
    this.request,
    this.createdAt,
  });

  /// Same id as the application it came from.
  final String id;
  final String propertyId;
  final String propertyTitle;
  final String landlordId;
  final String landlordName;
  final String tenantId;
  final String tenantName;
  final int rentCentavos;
  final int depositCentavos;
  final int advanceCentavos;
  final DateTime startDate;
  final DateTime endDate;

  /// Day of the month rent is due (1-28).
  final int paymentDueDay;
  final String terms;
  final LeaseStatus status;
  final DateTime? landlordSignedAt;
  final DateTime? tenantSignedAt;
  final LeaseRequest? request;
  final DateTime? createdAt;

  bool get fullySigned => landlordSignedAt != null && tenantSignedAt != null;
  int get moveInCostCentavos => depositCentavos + advanceCentavos;
}

class LeaseRules {
  const LeaseRules._();

  static const minDueDay = 1;
  static const maxDueDay = 28;

  /// Start date plus whole months, clamping the day (Jan 31 + 1 month = Feb 28).
  static DateTime addMonths(DateTime d, int months) {
    final total = d.month - 1 + months;
    final y = d.year + total ~/ 12;
    final m = total % 12 + 1;
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d.day > last ? last : d.day);
  }

  /// A lease of N months ends the day before the same date N months later.
  static DateTime endDateFor(DateTime start, int months) =>
      addMonths(start, months).subtract(const Duration(days: 1));

  static LeaseStatus statusAfterSign({
    required bool landlordSigned,
    required bool tenantSigned,
  }) =>
      landlordSigned && tenantSigned
          ? LeaseStatus.active
          : LeaseStatus.pendingSignature;

  static bool canSign(Lease l, String uid) {
    if (l.status != LeaseStatus.pendingSignature) return false;
    if (uid == l.landlordId) return l.landlordSignedAt == null;
    if (uid == l.tenantId) return l.tenantSignedAt == null;
    return false;
  }

  /// Whole months between start and end, rounded up.
  static int termMonths(DateTime start, DateTime end) {
    var n = 1;
    while (endDateFor(start, n).isBefore(end) && n < 600) {
      n++;
    }
    return n;
  }

  static int daysRemaining(Lease l, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return l.endDate.difference(today).inDays;
  }

  /// Live leases past their end date are shown as expired (no write needed).
  static LeaseStatus effectiveStatus(Lease l, DateTime now) =>
      l.status == LeaseStatus.active && daysRemaining(l, now) < 0
          ? LeaseStatus.expired
          : l.status;

  /// The next rent due date on or after [now], inside the lease term.
  /// Null when the lease has no more due dates.
  static DateTime? nextDueDate(Lease l, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    var y = today.year, m = today.month;
    for (var i = 0; i < 2; i++) {
      final d = DateTime(y, m, l.paymentDueDay);
      if (!d.isBefore(today) &&
          !d.isBefore(l.startDate) &&
          !d.isAfter(l.endDate)) {
        return d;
      }
      m++;
      if (m > 12) {
        m = 1;
        y++;
      }
    }
    return null;
  }

  static bool canRequestRenewal(Lease l, String uid, DateTime now) =>
      uid == l.tenantId &&
      l.status == LeaseStatus.active &&
      daysRemaining(l, now) <= 60 &&
      daysRemaining(l, now) >= 0;

  static bool canRequestTermination(Lease l, String uid) =>
      (uid == l.tenantId || uid == l.landlordId) &&
      l.status == LeaseStatus.active;

  /// Only the party that did NOT make the request may resolve it.
  static bool canResolveRequest(Lease l, String uid) {
    final r = l.request;
    if (r == null) return false;
    if (l.status != LeaseStatus.renewalRequested &&
        l.status != LeaseStatus.terminationRequested) {
      return false;
    }
    final isParty = uid == l.tenantId || uid == l.landlordId;
    return isParty && uid != r.byUid;
  }

  /// Returns an error message, or null when the lease terms are valid.
  static String? validateTerms({
    required int rentCentavos,
    required int depositCentavos,
    required int advanceCentavos,
    required DateTime start,
    required DateTime end,
    required int dueDay,
  }) {
    if (rentCentavos <= 0) return 'Rent must be greater than zero.';
    if (depositCentavos < 0 || advanceCentavos < 0) {
      return 'Deposit and advance cannot be negative.';
    }
    if (!end.isAfter(start)) return 'End date must be after the start date.';
    if (dueDay < minDueDay || dueDay > maxDueDay) {
      return 'Due day must be between $minDueDay and $maxDueDay.';
    }
    return null;
  }
}

enum InspectionType {
  moveIn('move_in', 'Move-in'),
  moveOut('move_out', 'Move-out');

  const InspectionType(this.key, this.label);
  final String key;
  final String label;

  static InspectionType parse(String? v) => InspectionType.values
      .firstWhere((e) => e.key == v, orElse: () => InspectionType.moveIn);
}

enum ItemCondition {
  good('good', 'Good'),
  fair('fair', 'Fair'),
  damaged('damaged', 'Damaged');

  const ItemCondition(this.key, this.label);
  final String key;
  final String label;

  static ItemCondition parse(String? v) => ItemCondition.values
      .firstWhere((e) => e.key == v, orElse: () => ItemCondition.good);
}

class InspectionItem {
  const InspectionItem(
      {required this.area,
      this.condition = ItemCondition.good,
      this.notes = ''});
  final String area;
  final ItemCondition condition;
  final String notes;

  Map<String, dynamic> toMap() =>
      {'area': area, 'condition': condition.key, 'notes': notes};

  factory InspectionItem.fromMap(Map<String, dynamic> m) => InspectionItem(
        area: (m['area'] as String?) ?? '',
        condition: ItemCondition.parse(m['condition'] as String?),
        notes: (m['notes'] as String?) ?? '',
      );
}

class Inspection {
  const Inspection({
    required this.id,
    required this.type,
    required this.items,
    required this.createdBy,
    this.notes = '',
    this.acknowledgedBy,
    this.createdAt,
  });
  final String id;
  final InspectionType type;
  final List<InspectionItem> items;
  final String createdBy;
  final String notes;
  final String? acknowledgedBy;
  final DateTime? createdAt;

  int get damagedCount =>
      items.where((i) => i.condition == ItemCondition.damaged).length;

  static const defaultAreas = [
    'Living area',
    'Bedroom',
    'Kitchen',
    'Bathroom',
    'Doors and windows',
    'Electrical and plumbing',
  ];
}
