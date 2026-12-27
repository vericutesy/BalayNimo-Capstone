import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/messaging/data/messaging_repository.dart';
import 'package:balaynimo/features/messaging/domain/conversation.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

/// Starts (or reopens) the chat between a tenant and the landlord of a listing.
Future<void> openChat(
  BuildContext context,
  WidgetRef ref, {
  required String tenantId,
  required String tenantName,
  required String landlordId,
  required String landlordName,
  required String propertyId,
  required String propertyTitle,
}) async {
  final conv = Conversation(
    id: ConversationRules.idFor(tenantId, propertyId),
    tenantId: tenantId,
    landlordId: landlordId,
    propertyId: propertyId,
    propertyTitle: propertyTitle,
    names: {tenantId: tenantName, landlordId: landlordName},
  );
  String? id;
  final ok = await runGuarded(
      context,
      (_) {},
      () async =>
          id = await ref.read(messagingRepositoryProvider).ensure(conv));
  if (ok && id != null && context.mounted) context.push('/chat/$id');
}

class ChatPage extends ConsumerStatefulWidget {
  const ChatPage({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends ConsumerState<ChatPage> {
  final _text = TextEditingController();
  bool _sending = false;
  DateTime? _markedFor;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send(String me) async {
    final t = _text.text;
    final err = ConversationRules.validate(t);
    if (err != null) {
      showMessage(context, err, error: true);
      return;
    }
    setState(() => _sending = true);
    final ok = await runGuarded(
      context,
      (_) {},
      () => ref
          .read(messagingRepositoryProvider)
          .send(widget.conversationId, senderId: me, text: t),
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) _text.clear();
  }

  /// Marks the thread read once per newer incoming message.
  void _markRead(Conversation c, String me) {
    final at = c.lastMessageAt;
    if (at == null || _markedFor == at || !ConversationRules.isUnread(c, me)) {
      return;
    }
    _markedFor = at;
    ref.read(messagingRepositoryProvider).markRead(c.id, me).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final conv =
        ref.watch(conversationProvider(widget.conversationId)).valueOrNull;
    final msgs = ref.watch(chatMessagesProvider(widget.conversationId));
    final theme = Theme.of(context);
    if (me == null || conv == null) {
      return Scaffold(
          appBar: AppBar(),
          body: const Center(child: CircularProgressIndicator()));
    }
    WidgetsBinding.instance
        .addPostFrameCallback((_) => _markRead(conv, me.uid));
    final time = DateFormat.jm();
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(conv.otherName(me.uid), style: theme.textTheme.titleMedium),
          Text(conv.propertyTitle,
              style: theme.textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis),
        ]),
        actions: [
          IconButton(
            tooltip: 'View listing',
            icon: const Icon(Icons.home_outlined),
            onPressed: () => context.push('/property/${conv.propertyId}'),
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: msgs.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) =>
                const Center(child: Text('Could not load messages.')),
            data: (items) => items.isEmpty
                ? const Center(child: Text('Say hello \u{1F44B}'))
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final m = items[i];
                      final mine = m.senderId == me.uid;
                      return Align(
                        alignment:
                            mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 3),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.75),
                          decoration: BoxDecoration(
                            color: mine
                                ? theme.colorScheme.primaryContainer
                                : theme.colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(m.text)),
                                if (m.createdAt != null)
                                  Text(time.format(m.createdAt!),
                                      style: theme.textTheme.labelSmall),
                              ]),
                        ),
                      );
                    },
                  ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.newline,
                  decoration: const InputDecoration(hintText: 'Message'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : () => _send(me.uid),
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
