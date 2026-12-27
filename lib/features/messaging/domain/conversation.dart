/// Pure-Dart chat entities and rules (no Firebase imports).
library;

class Conversation {
  const Conversation({
    required this.id,
    required this.tenantId,
    required this.landlordId,
    required this.propertyId,
    required this.propertyTitle,
    required this.names,
    this.lastMessage = '',
    this.lastMessageAt,
    this.lastSenderId,
    this.lastRead = const {},
  });

  /// `{tenantId}_{propertyId}`: one thread per tenant per listing.
  final String id;
  final String tenantId;
  final String landlordId;
  final String propertyId;
  final String propertyTitle;

  /// uid -> display name of both participants.
  final Map<String, String> names;
  final String lastMessage;
  final DateTime? lastMessageAt;
  final String? lastSenderId;

  /// uid -> when that participant last opened the thread.
  final Map<String, DateTime> lastRead;

  List<String> get participants => [tenantId, landlordId];

  String otherUid(String me) => me == tenantId ? landlordId : tenantId;
  String otherName(String me) => names[otherUid(me)] ?? 'User';
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    this.createdAt,
  });
  final String id;
  final String senderId;
  final String text;
  final DateTime? createdAt;
}

class ConversationRules {
  const ConversationRules._();

  static const maxLength = 1000;

  static String idFor(String tenantId, String propertyId) =>
      '${tenantId}_$propertyId';

  /// Unread = last message is from the other person and newer than my last visit.
  static bool isUnread(Conversation c, String me) {
    final at = c.lastMessageAt;
    if (at == null || c.lastSenderId == null || c.lastSenderId == me) {
      return false;
    }
    final seen = c.lastRead[me];
    return seen == null || seen.isBefore(at);
  }

  static int unreadCount(Iterable<Conversation> all, String me) =>
      all.where((c) => isUnread(c, me)).length;

  /// Newest activity first; threads with no messages last.
  static List<Conversation> sorted(Iterable<Conversation> all) {
    final l = all.toList();
    l.sort((a, b) {
      final x = a.lastMessageAt, y = b.lastMessageAt;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return y.compareTo(x);
    });
    return l;
  }

  /// Returns an error message, or null when [text] can be sent.
  static String? validate(String text) {
    final t = text.trim();
    if (t.isEmpty) return 'Write a message first.';
    if (t.length > maxLength) {
      return 'Message is too long (max $maxLength characters).';
    }
    return null;
  }

  static String preview(String text, {int max = 80}) {
    final t = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return t.length <= max ? t : '${t.substring(0, max - 1)}…';
  }
}
