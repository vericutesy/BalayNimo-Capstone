/// In-app notification (written by Cloud Functions). Pure Dart.
library;

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.data = const {},
    this.read = false,
    this.createdAt,
  });

  final String id;
  final String type;
  final String title;
  final String body;
  final Map<String, String> data;
  final bool read;
  final DateTime? createdAt;

  /// Screen to open when tapped, or null when there is none.
  String? get route {
    final explicit = data['route'];
    if (explicit != null && explicit.startsWith('/')) return explicit;
    final lease = data['leaseId'];
    switch (type) {
      case 'payment_received':
      case 'rent_reminder':
      case 'rent_overdue':
        return lease == null ? '/payments' : '/leases/$lease/payments';
      case 'predictive_alert':
        return '/insights';
      default:
        return null;
    }
  }
}

class NotificationRules {
  const NotificationRules._();

  static int unreadCount(Iterable<AppNotification> items) =>
      items.where((n) => !n.read).length;

  /// Newest first.
  static List<AppNotification> sorted(Iterable<AppNotification> items) {
    final l = items.toList();
    l.sort((a, b) {
      final x = a.createdAt, y = b.createdAt;
      if (x == null && y == null) return 0;
      if (x == null) return -1; // pending server timestamp = just created
      if (y == null) return 1;
      return y.compareTo(x);
    });
    return l;
  }

  /// Ids of unread items, for "mark all as read".
  static List<String> unreadIds(Iterable<AppNotification> items) => [
        for (final n in items)
          if (!n.read) n.id
      ];
}
