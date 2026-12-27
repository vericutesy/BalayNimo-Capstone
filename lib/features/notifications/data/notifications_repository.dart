import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/notifications/domain/app_notification.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class NotificationsRepository {
  Stream<List<AppNotification>> watchMine(String uid);
  Future<void> markRead(String id);
  Future<void> markAllRead(List<String> ids);
  Future<void> delete(String id);
}

class NotificationMapper {
  const NotificationMapper._();

  static AppNotification fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final data =
        ((d['data'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v'));
    return AppNotification(
      id: doc.id,
      type: (d['type'] as String?) ?? '',
      title: (d['title'] as String?) ?? '',
      body: (d['body'] as String?) ?? '',
      data: data,
      read: (d['read'] as bool?) ?? false,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class NotificationsRepositoryImpl implements NotificationsRepository {
  NotificationsRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('notifications');

  @override
  Stream<List<AppNotification>> watchMine(String uid) => _col
      .where('userId', isEqualTo: uid)
      .orderBy('createdAt', descending: true)
      .limit(60)
      .snapshots()
      .map((s) => s.docs.map(NotificationMapper.fromDoc).toList());

  @override
  Future<void> markRead(String id) async {
    try {
      await _col.doc(id).update({'read': true});
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> markAllRead(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      final batch = _db.batch();
      for (final id in ids.take(400)) {
        batch.update(_col.doc(id), {'read': true});
      }
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> delete(String id) async {
    try {
      await _col.doc(id).delete();
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
    (ref) => NotificationsRepositoryImpl(ref.watch(firestoreProvider)));

final myNotificationsProvider =
    StreamProvider.autoDispose<List<AppNotification>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.watch(notificationsRepositoryProvider).watchMine(user.uid);
});

final unreadNotificationsProvider = Provider.autoDispose<int>((ref) {
  final list = ref.watch(myNotificationsProvider).valueOrNull;
  return list == null ? 0 : NotificationRules.unreadCount(list);
});
