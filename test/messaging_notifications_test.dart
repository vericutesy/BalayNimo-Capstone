import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/messaging/domain/conversation.dart';
import 'package:balaynimo/features/notifications/domain/app_notification.dart';

Conversation _c({
  DateTime? at,
  String? sender,
  Map<String, DateTime> read = const {},
}) =>
    Conversation(
      id: 'T_p',
      tenantId: 'T',
      landlordId: 'L',
      propertyId: 'p',
      propertyTitle: 'Sunny Condo',
      names: const {'T': 'Tess', 'L': 'Lan'},
      lastMessage: 'hi',
      lastMessageAt: at,
      lastSenderId: sender,
      lastRead: read,
    );

AppNotification _n(String id,
        {String type = 'message',
        bool read = false,
        DateTime? at,
        Map<String, String> data = const {}}) =>
    AppNotification(
        id: id, type: type, title: 't', body: 'b', read: read, createdAt: at, data: data);

void main() {
  group('conversations', () {
    test('id is tenant_property', () {
      expect(ConversationRules.idFor('u1', 'p9'), 'u1_p9');
    });

    test('other participant and name', () {
      final c = _c();
      expect(c.otherUid('T'), 'L');
      expect(c.otherUid('L'), 'T');
      expect(c.otherName('T'), 'Lan');
      expect(c.otherName('L'), 'Tess');
      expect(c.participants, ['T', 'L']);
    });

    test('unread only for messages from the other side newer than my last visit', () {
      final at = DateTime(2027, 3, 1, 12);
      expect(ConversationRules.isUnread(_c(), 'T'), isFalse);
      expect(ConversationRules.isUnread(_c(at: at, sender: 'T'), 'T'), isFalse);
      expect(ConversationRules.isUnread(_c(at: at, sender: 'L'), 'T'), isTrue);
      expect(
          ConversationRules.isUnread(
              _c(at: at, sender: 'L', read: {'T': at.subtract(const Duration(minutes: 1))}), 'T'),
          isTrue);
      expect(
          ConversationRules.isUnread(_c(at: at, sender: 'L', read: {'T': at}), 'T'), isFalse);
    });

    test('unread count and sorting', () {
      final a = DateTime(2027, 3, 1), b = DateTime(2027, 3, 2);
      final list = [
        _c(at: a, sender: 'L'),
        _c(at: b, sender: 'L', read: {'T': b}),
        _c(),
      ];
      expect(ConversationRules.unreadCount(list, 'T'), 1);
      final s = ConversationRules.sorted(list);
      expect(s.first.lastMessageAt, b);
      expect(s.last.lastMessageAt, isNull);
    });

    test('validate message text', () {
      expect(ConversationRules.validate('  '), isNotNull);
      expect(ConversationRules.validate('hello'), isNull);
      expect(ConversationRules.validate('x' * 1000), isNull);
      expect(ConversationRules.validate('x' * 1001), isNotNull);
    });

    test('preview collapses whitespace and truncates', () {
      expect(ConversationRules.preview('a \n  b'), 'a b');
      final p = ConversationRules.preview('x' * 200, max: 10);
      expect(p.length, 10);
      expect(p.endsWith('…'), isTrue);
    });
  });

  group('notifications', () {
    test('explicit route wins, otherwise derived from type', () {
      expect(_n('a', data: {'route': '/applications/x'}).route, '/applications/x');
      expect(_n('b', type: 'rent_reminder', data: {'leaseId': 'L1'}).route,
          '/leases/L1/payments');
      expect(_n('c', type: 'payment_received').route, '/payments');
      expect(_n('d', type: 'predictive_alert').route, '/insights');
      expect(_n('e', type: 'weird').route, isNull);
      expect(_n('f', data: {'route': 'not-a-route'}).route, isNull);
    });

    test('unread count and ids', () {
      final items = [_n('1'), _n('2', read: true), _n('3')];
      expect(NotificationRules.unreadCount(items), 2);
      expect(NotificationRules.unreadIds(items), ['1', '3']);
    });

    test('sorted newest first, pending timestamps on top', () {
      final items = [
        _n('old', at: DateTime(2027, 1, 1)),
        _n('pending'),
        _n('new', at: DateTime(2027, 3, 1)),
      ];
      expect(NotificationRules.sorted(items).map((e) => e.id), ['pending', 'new', 'old']);
    });
  });
}
