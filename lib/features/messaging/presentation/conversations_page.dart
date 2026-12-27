import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:balaynimo/features/messaging/data/messaging_repository.dart';
import 'package:balaynimo/features/messaging/domain/conversation.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class ConversationsPage extends ConsumerWidget {
  const ConversationsPage({super.key});

  static String _when(DateTime d, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    if (day == today) return DateFormat.jm().format(d);
    if (today.difference(day).inDays < 7) return DateFormat.E().format(d);
    return DateFormat.MMMd().format(d);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider).valueOrNull;
    final async = ref.watch(myConversationsProvider);
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: const Text('Messages')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load messages.')),
        data: (items) {
          if (me == null || items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                    'No conversations yet. Message a landlord from any listing.',
                    textAlign: TextAlign.center),
              ),
            );
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final c = items[i];
              final unread = ConversationRules.isUnread(c, me.uid);
              return ListTile(
                leading: CircleAvatar(
                    child: Text(c
                            .otherName(me.uid)
                            .characters
                            .firstOrNull
                            ?.toUpperCase() ??
                        '?')),
                title: Text(c.otherName(me.uid),
                    style: TextStyle(
                        fontWeight:
                            unread ? FontWeight.w800 : FontWeight.w500)),
                subtitle: Text('${c.propertyTitle}\n${c.lastMessage}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight:
                            unread ? FontWeight.w600 : FontWeight.w400)),
                isThreeLine: true,
                trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (c.lastMessageAt != null)
                        Text(_when(c.lastMessageAt!, now),
                            style: Theme.of(context).textTheme.bodySmall),
                      if (unread)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: CircleAvatar(radius: 5),
                        ),
                    ]),
                onTap: () => context.push('/chat/${c.id}'),
              );
            },
          );
        },
      ),
    );
  }
}
