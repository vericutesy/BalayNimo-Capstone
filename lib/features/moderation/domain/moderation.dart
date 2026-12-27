/// Pure-Dart moderation entities and rules (no Firebase imports).
/// Mirrored by the `reports`, `fraud_flags` and review-appeal blocks in firestore.rules.
library;

import 'package:balaynimo/features/payments/domain/payment.dart';

enum ReportTarget {
  property('property', 'Listing'),
  user('user', 'User'),
  review('review', 'Review'),
  dispute('dispute', 'Lease dispute');

  const ReportTarget(this.key, this.label);
  final String key;
  final String label;

  static ReportTarget parse(String? v) => ReportTarget.values
      .firstWhere((e) => e.key == v, orElse: () => ReportTarget.user);
}

enum ReportReason {
  scam('scam', 'Scam or asking for money'),
  fakeListing('fake_listing', 'Fake or misleading listing'),
  harassment('harassment', 'Harassment or abuse'),
  inappropriate('inappropriate', 'Inappropriate content'),
  paymentDispute('payment_dispute', 'Payment or deposit dispute'),
  other('other', 'Something else');

  const ReportReason(this.key, this.label);
  final String key;
  final String label;

  static ReportReason parse(String? v) => ReportReason.values
      .firstWhere((e) => e.key == v, orElse: () => ReportReason.other);
}

enum ReportStatus {
  open('open', 'Open'),
  resolved('resolved', 'Resolved'),
  dismissed('dismissed', 'Dismissed');

  const ReportStatus(this.key, this.label);
  final String key;
  final String label;

  static ReportStatus parse(String? v) => ReportStatus.values
      .firstWhere((e) => e.key == v, orElse: () => ReportStatus.open);
}

class Report {
  const Report({
    required this.id,
    required this.reporterId,
    required this.reporterName,
    required this.targetType,
    required this.targetId,
    required this.targetTitle,
    required this.reason,
    this.details = '',
    this.status = ReportStatus.open,
    this.resolution = '',
    this.leaseId,
    this.createdAt,
  });

  final String id;
  final String reporterId;
  final String reporterName;
  final ReportTarget targetType;

  /// Listing id, user id, review id or lease id depending on [targetType].
  final String targetId;
  final String targetTitle;
  final ReportReason reason;
  final String details;
  final ReportStatus status;
  final String resolution;
  final String? leaseId;
  final DateTime? createdAt;
}

class ReportRules {
  const ReportRules._();

  static const maxDetails = 500;
  static const maxResolution = 500;

  /// One report per person per target: a repeat report is rejected by the rules.
  static String idFor(String reporterId, ReportTarget type, String targetId) =>
      '${reporterId}_${type.key}_$targetId';

  static String? validate({
    required String reporterId,
    required ReportTarget type,
    required String targetId,
    required ReportReason? reason,
    required String details,
  }) {
    if (reason == null) return 'Choose what is wrong.';
    if (type == ReportTarget.user && targetId == reporterId) {
      return 'You cannot report yourself.';
    }
    if (reason == ReportReason.other && details.trim().length < 10) {
      return 'Please describe the problem (at least 10 characters).';
    }
    if (details.trim().length > maxDetails) {
      return 'Keep the details under $maxDetails characters.';
    }
    return null;
  }

  static String? validateResolution(String note) =>
      note.trim().length > maxResolution
          ? 'Keep the note under $maxResolution characters.'
          : null;

  /// Oldest first so nothing waits forever; reports without a timestamp yet go last.
  static List<Report> queue(Iterable<Report> reports) {
    final list = reports.where((r) => r.status == ReportStatus.open).toList();
    list.sort((a, b) {
      final x = a.createdAt, y = b.createdAt;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });
    return list;
  }
}

enum FlagStatus {
  open('open', 'Open'),
  cleared('cleared', 'Cleared'),
  confirmed('confirmed', 'Confirmed');

  const FlagStatus(this.key, this.label);
  final String key;
  final String label;

  static FlagStatus parse(String? v) => FlagStatus.values
      .firstWhere((e) => e.key == v, orElse: () => FlagStatus.open);
}

class FlagSignal {
  const FlagSignal(
      {required this.code, required this.points, required this.detail});
  final String code;
  final int points;
  final String detail;
}

class FraudFlag {
  const FraudFlag({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.title,
    required this.score,
    required this.signals,
    this.status = FlagStatus.open,
    this.createdAt,
  });

  final String id;

  /// `property` or `user`.
  final ReportTarget targetType;
  final String targetId;
  final String title;
  final int score;
  final List<FlagSignal> signals;
  final FlagStatus status;
  final DateTime? createdAt;

  bool get isHigh => score >= FlagRules.highThreshold;
}

class FlagRules {
  const FlagRules._();

  /// Mirrors functions/src/fraud.ts.
  static const flagThreshold = 40;
  static const highThreshold = 70;

  /// Highest risk first, then oldest.
  static List<FraudFlag> queue(Iterable<FraudFlag> flags) {
    final list = flags.where((f) => f.status == FlagStatus.open).toList();
    list.sort((a, b) {
      if (a.score != b.score) return b.score.compareTo(a.score);
      final x = a.createdAt, y = b.createdAt;
      if (x == null || y == null) return 0;
      return x.compareTo(y);
    });
    return list;
  }
}

class TransactionSummary {
  const TransactionSummary({
    required this.count,
    required this.paidCount,
    required this.paidCentavos,
    required this.pendingCount,
    required this.stuckCount,
    required this.failedCount,
    required this.lateFeeCentavos,
    required this.byMethod,
  });
  final int count;
  final int paidCount;
  final int paidCentavos;
  final int pendingCount;

  /// Pending for longer than [TransactionRules.stuckAfter].
  final int stuckCount;
  final int failedCount;
  final int lateFeeCentavos;
  final Map<String, int> byMethod;
}

enum TransactionFilter { all, paid, pending, failed, stuck }

class TransactionRules {
  const TransactionRules._();

  /// A checkout left unpaid this long is probably abandoned, or the webhook never arrived.
  static const stuckAfter = Duration(hours: 24);

  static bool isStuck(Payment p, DateTime now) =>
      p.status == PaymentStatus.pending &&
      p.createdAt != null &&
      now.difference(p.createdAt!) > stuckAfter;

  static bool matches(Payment p, TransactionFilter f, DateTime now) =>
      switch (f) {
        TransactionFilter.all => true,
        TransactionFilter.paid => p.status == PaymentStatus.paid,
        TransactionFilter.pending => p.status == PaymentStatus.pending,
        TransactionFilter.failed => p.status == PaymentStatus.failed,
        TransactionFilter.stuck => isStuck(p, now),
      };

  static TransactionSummary summarize(
      Iterable<Payment> payments, DateTime now) {
    var paid = 0,
        paidC = 0,
        pending = 0,
        stuck = 0,
        failed = 0,
        fees = 0,
        count = 0;
    final byMethod = <String, int>{};
    for (final p in payments) {
      count++;
      switch (p.status) {
        case PaymentStatus.paid:
          paid++;
          paidC += p.amountCentavos;
          fees += p.lateFeeCentavos;
          final m = p.methodLabel;
          byMethod[m] = (byMethod[m] ?? 0) + p.amountCentavos;
        case PaymentStatus.pending:
          pending++;
          if (isStuck(p, now)) stuck++;
        case PaymentStatus.failed:
          failed++;
      }
    }
    return TransactionSummary(
      count: count,
      paidCount: paid,
      paidCentavos: paidC,
      pendingCount: pending,
      stuckCount: stuck,
      failedCount: failed,
      lateFeeCentavos: fees,
      byMethod: byMethod,
    );
  }

  /// Newest first; payments without a timestamp yet on top.
  static List<Payment> newestFirst(Iterable<Payment> payments) {
    final list = payments.toList();
    list.sort((a, b) {
      final x = a.createdAt, y = b.createdAt;
      if (x == null && y == null) return 0;
      if (x == null) return -1;
      if (y == null) return 1;
      return y.compareTo(x);
    });
    return list;
  }
}

/// Platform-wide counters for the admin overview.
class SystemStats {
  const SystemStats({
    this.tenants = 0,
    this.landlords = 0,
    this.pendingVerifications = 0,
    this.suspendedUsers = 0,
    this.activeListings = 0,
    this.pendingListings = 0,
    this.activeLeases = 0,
    this.openReports = 0,
    this.openFlags = 0,
    this.openAppeals = 0,
    this.paidLast30DaysCentavos = 0,
  });
  final int tenants;
  final int landlords;
  final int pendingVerifications;
  final int suspendedUsers;
  final int activeListings;
  final int pendingListings;
  final int activeLeases;
  final int openReports;
  final int openFlags;
  final int openAppeals;
  final int paidLast30DaysCentavos;

  int get users => tenants + landlords;

  /// Items waiting for an admin decision.
  int get needsAttention =>
      pendingVerifications +
      pendingListings +
      openReports +
      openFlags +
      openAppeals;
}
