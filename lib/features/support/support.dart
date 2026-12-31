import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/widgets/glass.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

typedef Ticket = QueryDocumentSnapshot<Map<String, dynamic>>;

CollectionReference<Map<String, dynamic>> get _tickets =>
    FirebaseFirestore.instance.collection('support_tickets');

List<Ticket> _newestFirst(List<Ticket> docs) => docs.toList()
  ..sort((a, b) =>
      (b.data()['createdAt'] as Timestamp).compareTo(a.data()['createdAt'] as Timestamp));

final myTicketsProvider = StreamProvider.autoDispose<List<Ticket>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  return _tickets
      .where('userId', isEqualTo: user.uid)
      .snapshots()
      .map((s) => _newestFirst(s.docs));
});

final allTicketsProvider = StreamProvider.autoDispose<List<Ticket>>(
    (ref) => _tickets.snapshots().map((s) => _newestFirst(s.docs)));

/// Small text dialog. Returns null when cancelled or left empty.
Future<String?> _ask(BuildContext context, String title, String label) async {
  final input = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: input,
        maxLines: 4,
        maxLength: 500,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
          onPressed: () => Navigator.pop(ctx, input.text.trim()),
          child: const Text('Send'),
        ),
      ],
    ),
  );
  return (text == null || text.isEmpty) ? null : text;
}

class SupportPage extends ConsumerWidget {
  const SupportPage({super.key});

  Future<void> _newTicket(BuildContext context, WidgetRef ref) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;
    final message = await _ask(context, 'New ticket', 'Describe your problem');
    if (message == null) return;
    try {
      await _tickets.add({
        'userId': user.uid,
        'userName': user.displayName,
        'message': message,
        'status': 'open',
        'createdAt': Timestamp.now(),
      });
    } catch (_) {
      if (context.mounted) {
        showMessage(context, 'Could not send your ticket.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help and Support')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newTicket(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New ticket'),
      ),
      body: ref.watch(myTicketsProvider).when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) =>
                const Center(child: Text('Could not load tickets.')),
            data: (items) => items.isEmpty
                ? const Center(child: Text('No tickets yet.'))
                : ListView(padding: const EdgeInsets.all(16), children: [
                    for (final t in items)
                      GlassCard(
                        child: ListTile(
                          title: Text(t.data()['message'] as String),
                          subtitle: Text(t.data()['status'] == 'open'
                              ? 'Waiting for reply'
                              : 'Admin: ${t.data()['reply']}'),
                        ),
                      ),
                  ]),
          ),
    );
  }
}

class AdminSupportTab extends ConsumerWidget {
  const AdminSupportTab({super.key});

  Future<void> _reply(BuildContext context, Ticket t) async {
    final reply = await _ask(context, 'Reply', 'Your answer');
    if (reply == null) return;
    final db = FirebaseFirestore.instance;
    final batch = db.batch()
      ..update(t.reference, {'reply': reply, 'status': 'resolved'})
      ..set(db.collection('notifications').doc(), {
        'userId': t.data()['userId'],
        'type': 'support',
        'title': 'Support replied',
        'body': reply,
        'data': <String, dynamic>{},
        'read': false,
        'createdAt': Timestamp.now(),
      });
    try {
      await batch.commit();
    } catch (_) {
      if (context.mounted) {
        showMessage(context, 'Could not send the reply.', error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(allTicketsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: SelectableText('$e')),
          data: (items) => items.isEmpty
              ? const Center(child: Text('No tickets yet.'))
              : ListView(padding: const EdgeInsets.all(20), children: [
                  for (final t in items)
                    GlassCard(
                      child: ListTile(
                        title: Text(
                            '${t.data()['userName']}: ${t.data()['message']}'),
                        subtitle: Text(t.data()['status'] == 'open'
                            ? 'Open · tap to reply'
                            : 'Resolved · ${t.data()['reply']}'),
                        onTap: t.data()['status'] == 'open'
                            ? () => _reply(context, t)
                            : null,
                      ),
                    ),
                ]),
        );
  }
}