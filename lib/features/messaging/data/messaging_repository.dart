import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/messaging/domain/conversation.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

abstract class MessagingRepository {
  Stream<List<Conversation>> watchMine(String uid);
  Stream<Conversation?> watch(String id);
  Stream<List<ChatMessage>> watchMessages(String id);

  /// Opens the thread, creating it on first contact.
  Future<String> ensure(Conversation c);
  Future<void> send(String conversationId,
      {required String senderId, required String text});
  Future<void> markRead(String conversationId, String uid);
}

class ConversationMapper {
  const ConversationMapper._();

  static Conversation fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final names =
        ((d['names'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v'));
    final read = <String, DateTime>{};
    ((d['lastRead'] as Map?) ?? const {}).forEach((k, v) {
      if (v is Timestamp) read['$k'] = v.toDate();
    });
    return Conversation(
      id: doc.id,
      tenantId: (d['tenantId'] as String?) ?? '',
      landlordId: (d['landlordId'] as String?) ?? '',
      propertyId: (d['propertyId'] as String?) ?? '',
      propertyTitle: (d['propertyTitle'] as String?) ?? '',
      names: names,
      lastMessage: (d['lastMessage'] as String?) ?? '',
      lastMessageAt: (d['lastMessageAt'] as Timestamp?)?.toDate(),
      lastSenderId: d['lastSenderId'] as String?,
      lastRead: read,
    );
  }

  static ChatMessage messageFromDoc(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return ChatMessage(
      id: doc.id,
      senderId: (d['senderId'] as String?) ?? '',
      text: (d['text'] as String?) ?? '',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class MessagingRepositoryImpl implements MessagingRepository {
  MessagingRepositoryImpl(this._db);
  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('conversations');

  @override
  Stream<List<Conversation>> watchMine(String uid) => _col
      .where('participants', arrayContains: uid)
      .orderBy('lastMessageAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => s.docs.map(ConversationMapper.fromDoc).toList());

  @override
  Stream<Conversation?> watch(String id) => _col
      .doc(id)
      .snapshots()
      .map((s) => s.exists ? ConversationMapper.fromDoc(s) : null);

  @override
  Stream<List<ChatMessage>> watchMessages(String id) => _col
      .doc(id)
      .collection('messages')
      .orderBy('createdAt', descending: true)
      .limit(200)
      .snapshots()
      .map((s) => s.docs.map(ConversationMapper.messageFromDoc).toList());

  @override
  Future<String> ensure(Conversation c) async {
    try {
      final ref = _col.doc(c.id);
      final snap = await ref.get();
      if (!snap.exists) {
        await ref.set({
          'tenantId': c.tenantId,
          'landlordId': c.landlordId,
          'participants': c.participants,
          'propertyId': c.propertyId,
          'propertyTitle': c.propertyTitle,
          'names': c.names,
          'lastMessage': '',
          'lastRead': <String, dynamic>{},
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      return c.id;
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> send(String conversationId,
      {required String senderId, required String text}) async {
    final err = ConversationRules.validate(text);
    if (err != null) throw Failure(err);
    final t = text.trim();
    try {
      final ref = _col.doc(conversationId);
      final batch = _db.batch();
      batch.set(ref.collection('messages').doc(), {
        'senderId': senderId,
        'text': t,
        'createdAt': FieldValue.serverTimestamp(),
      });
      batch.update(ref, {
        'lastMessage': ConversationRules.preview(t),
        'lastMessageAt': FieldValue.serverTimestamp(),
        'lastSenderId': senderId,
        'lastRead.$senderId': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> markRead(String conversationId, String uid) async {
    try {
      await _col
          .doc(conversationId)
          .update({'lastRead.$uid': FieldValue.serverTimestamp()});
    } catch (e) {
      throw Failure.from(e);
    }
  }
}

final messagingRepositoryProvider = Provider<MessagingRepository>(
    (ref) => MessagingRepositoryImpl(ref.watch(firestoreProvider)));

final myConversationsProvider =
    StreamProvider.autoDispose<List<Conversation>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return ref.watch(messagingRepositoryProvider).watchMine(user.uid);
});

final unreadConversationsProvider = Provider.autoDispose<int>((ref) {
  final uid = ref.watch(currentUserProvider).valueOrNull?.uid;
  final list = ref.watch(myConversationsProvider).valueOrNull;
  if (uid == null || list == null) return 0;
  return ConversationRules.unreadCount(list, uid);
});

final conversationProvider = StreamProvider.autoDispose
    .family<Conversation?, String>(
        (ref, id) => ref.watch(messagingRepositoryProvider).watch(id));

final chatMessagesProvider = StreamProvider.autoDispose
    .family<List<ChatMessage>, String>(
        (ref, id) => ref.watch(messagingRepositoryProvider).watchMessages(id));
