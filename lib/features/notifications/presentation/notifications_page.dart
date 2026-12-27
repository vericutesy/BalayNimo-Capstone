import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:balaynimo/features/notifications/data/notifications_repository.dart';
import 'package:balaynimo/features/notifications/domain/app_notification.dart';

IconData notificationIcon(String type) => switch (type) {
      'message' => Icons.chat_bubble_outline,
      'application' || 'visit' => Icons.assignment_outlined,
      'lease' => Icons.description_outlined,
      'payment_received' ||
      'rent_reminder' ||
      'rent_overdue' =>
        Icons.payments_outlined,
      'maintenance' => Icons.build_outlined,
      'predictive_alert' => Icons.insights_outlined,
      'listing' => Icons.home_work_outlined,
      _ => Icons.notifications_none,
    };

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myNotificationsProvider);
    final repo = ref.read(notificationsRepositoryProvider);
    final fmt = DateFormat.MMMd().add_jm();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () {
              final items = async.valueOrNull;
              if (items != null) {
                repo.markAllRead(NotificationRules.unreadIds(items));
              }
            },
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load notifications.')),
        data: (all) {
          final items = NotificationRules.sorted(all);
          if (items.isEmpty) {
            return const Center(child: Text('You are all caught up.'));
          }
          return ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final n = items[i];
              return Dismissible(
                key: ValueKey(n.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: Theme.of(context).colorScheme.errorContainer,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: const Icon(Icons.delete_outline),
                ),
                onDismissed: (_) => repo.delete(n.id),
                child: ListTile(
                  leading: Icon(notificationIcon(n.type)),
                  title: Text(n.title,
                      style: TextStyle(
                          fontWeight:
                              n.read ? FontWeight.w500 : FontWeight.w800)),
                  subtitle: Text(
                      '${n.body}${n.createdAt == null ? '' : '\n${fmt.format(n.createdAt!)}'}'),
                  isThreeLine: n.createdAt != null,
                  trailing: n.read ? null : const CircleAvatar(radius: 5),
                  onTap: () {
                    if (!n.read) repo.markRead(n.id);
                    final r = n.route;
                    if (r != null) context.push(r);
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
