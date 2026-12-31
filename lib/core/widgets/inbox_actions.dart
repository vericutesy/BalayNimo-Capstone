import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:balaynimo/features/messaging/data/messaging_repository.dart';
import 'package:balaynimo/features/notifications/data/notifications_repository.dart';

class InboxActions extends ConsumerWidget {
  const InboxActions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(unreadConversationsProvider);
    final notes = ref.watch(unreadNotificationsProvider);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: 'Messages',
        icon: Badge(
          isLabelVisible: messages > 0,
          label: Text('$messages'),
          child: const Icon(Icons.send_outlined),
        ),
        onPressed: () => context.push('/messages'),
      ),
      IconButton(
        tooltip: 'Notifications',
        icon: Badge(
          isLabelVisible: notes > 0,
          label: Text('$notes'),
          child: const Icon(Icons.notifications_none),
        ),
        onPressed: () => context.push('/notifications'),
      ),
    ]);
  }
}