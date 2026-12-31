/// Pure-Dart maintenance entities and rules (no Firebase imports).
/// Transitions are mirrored by firestore.rules.
library;

enum MaintenanceCategory {
  plumbing('plumbing', 'Plumbing'),
  electrical('electrical', 'Electrical'),
  appliance('appliance', 'Appliance'),
  structural('structural', 'Structural'),
  pest('pest', 'Pest control'),
  other('other', 'Other');

  const MaintenanceCategory(this.key, this.label);
  final String key;
  final String label;

  static MaintenanceCategory parse(String? v) => MaintenanceCategory.values
      .firstWhere((e) => e.key == v, orElse: () => MaintenanceCategory.other);
}

enum MaintenancePriority {
  low('low', 'Low', 14 * 24),
  medium('medium', 'Medium', 7 * 24),
  high('high', 'High', 72),
  urgent('urgent', 'Urgent', 24);

  const MaintenancePriority(this.key, this.label, this.slaHours);
  final String key;
  final String label;

  /// Target hours to resolve, counted from the request being opened.
  final int slaHours;

  static MaintenancePriority parse(String? v) => MaintenancePriority.values
      .firstWhere((e) => e.key == v, orElse: () => MaintenancePriority.medium);
}

enum MaintenanceStatus {
  open('open', 'Open'),
  acknowledged('acknowledged', 'Acknowledged'),
  scheduled('scheduled', 'Scheduled'),
  inProgress('in_progress', 'In progress'),
  resolved('resolved', 'Resolved'),
  closed('closed', 'Closed'),
  cancelled('cancelled', 'Cancelled');

  const MaintenanceStatus(this.key, this.label);
  final String key;
  final String label;

  static MaintenanceStatus parse(String? v) => MaintenanceStatus.values
      .firstWhere((e) => e.key == v, orElse: () => MaintenanceStatus.open);

  /// Still needs work from the landlord.
  bool get isActive =>
      this == open ||
      this == acknowledged ||
      this == scheduled ||
      this == inProgress;
}

class MaintenancePhoto {
  const MaintenancePhoto({required this.path, required this.url});
  final String path;
  final String url;

  Map<String, dynamic> toMap() => {'path': path, 'url': url};
  factory MaintenancePhoto.fromMap(Map<String, dynamic> m) => MaintenancePhoto(
        path: (m['path'] as String?) ?? '',
        url: (m['url'] as String?) ?? '',
      );
}

class MaintenanceRequest {
  const MaintenanceRequest({
    required this.id,
    required this.leaseId,
    required this.propertyId,
    required this.propertyTitle,
    required this.tenantId,
    required this.tenantName,
    required this.landlordId,
    required this.category,
    required this.priority,
    required this.title,
    required this.description,
    this.photos = const [],
    this.status = MaintenanceStatus.open,
    this.scheduledAt,
    this.resolutionNotes = '',
    this.costCentavos,
    this.createdAt,
    this.updatedAt,
    this.resolvedAt,
    this.videoUrl,
  });

  final String id;
  final String leaseId;
  final String propertyId;
  final String propertyTitle;
  final String tenantId;
  final String tenantName;
  final String landlordId;
  final MaintenanceCategory category;
  final MaintenancePriority priority;
  final String title;
  final String description;
  final List<MaintenancePhoto> photos;
  final MaintenanceStatus status;
  final DateTime? scheduledAt;
  final String resolutionNotes;

  /// What the repair cost (landlord-entered, optional). Feeds Phase 11/14.
  final int? costCentavos;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? resolvedAt;
  final String? videoUrl;
}

/// A comment or status note on the request thread.
class MaintenanceUpdate {
  const MaintenanceUpdate({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.text,
    this.createdAt,
  });
  final String id;
  final String authorId;
  final String authorName;
  final String text;
  final DateTime? createdAt;
}

class MaintenanceRules {
  const MaintenanceRules._();

  static const maxPhotos = 4;
  static const maxTitle = 80;
  static const maxText = 500;

  static const _landlordMoves = <MaintenanceStatus, Set<MaintenanceStatus>>{
    MaintenanceStatus.open: {
      MaintenanceStatus.acknowledged,
      MaintenanceStatus.scheduled,
      MaintenanceStatus.inProgress,
      MaintenanceStatus.resolved,
    },
    MaintenanceStatus.acknowledged: {
      MaintenanceStatus.scheduled,
      MaintenanceStatus.inProgress,
      MaintenanceStatus.resolved,
    },
    MaintenanceStatus.scheduled: {
      MaintenanceStatus.inProgress,
      MaintenanceStatus.resolved,
    },
    MaintenanceStatus.inProgress: {MaintenanceStatus.resolved},
  };

  static bool landlordCanMove(MaintenanceStatus from, MaintenanceStatus to) =>
      _landlordMoves[from]?.contains(to) ?? false;

  /// Tenant may cancel before work starts.
  static bool tenantCanCancel(MaintenanceStatus s) =>
      s == MaintenanceStatus.open || s == MaintenanceStatus.acknowledged;

  /// Tenant confirms a fix (closed) or says it is not fixed (reopen).
  static bool tenantCanConfirm(MaintenanceStatus s) =>
      s == MaintenanceStatus.resolved;
  static bool tenantCanReopen(MaintenanceStatus s) =>
      s == MaintenanceStatus.resolved;

  static DateTime slaDeadline(MaintenanceRequest r) =>
      (r.createdAt ?? DateTime.now()).add(Duration(hours: r.priority.slaHours));

  /// Active request past its target resolution time.
  static bool isOverdue(MaintenanceRequest r, DateTime now) =>
      r.status.isActive && r.createdAt != null && now.isAfter(slaDeadline(r));

  /// Hours from opening to resolution; null if not resolved yet.
  static double? resolutionHours(MaintenanceRequest r) =>
      r.createdAt == null || r.resolvedAt == null
          ? null
          : r.resolvedAt!.difference(r.createdAt!).inMinutes / 60;

  static double? averageResolutionHours(Iterable<MaintenanceRequest> items) {
    final h = items.map(resolutionHours).whereType<double>().toList();
    return h.isEmpty ? null : h.reduce((a, b) => a + b) / h.length;
  }

  static Map<MaintenanceCategory, int> countByCategory(
      Iterable<MaintenanceRequest> items) {
    final out = <MaintenanceCategory, int>{};
    for (final r in items) {
      out[r.category] = (out[r.category] ?? 0) + 1;
    }
    return out;
  }

  /// Returns an error message, or null when the request can be submitted.
  static String? validateNew({
    required String title,
    required String description,
    required int photoCount,
    required bool leaseAllows,
  }) {
    if (!leaseAllows) return 'You need an active lease to report an issue.';
    if (title.trim().isEmpty) return 'Add a short title.';
    if (title.trim().length > maxTitle) {
      return 'Title is too long (max $maxTitle).';
    }
    if (description.trim().isEmpty) return 'Describe the problem.';
    if (description.length > maxText) {
      return 'Description is too long (max $maxText).';
    }
    if (photoCount > maxPhotos) {
      return 'You can attach up to $maxPhotos photos.';
    }
    return null;
  }

  /// Lease states in which a tenant can report problems.
  static bool leaseAllowsRequests(String leaseStatusKey) => const {
        'active',
        'renewal_requested',
        'termination_requested'
      }.contains(leaseStatusKey);
}
