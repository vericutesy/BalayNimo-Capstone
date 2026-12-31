import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/admin/data/admin_repository.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final announcementsProvider = StreamProvider.autoDispose((ref) => ref
    .watch(firestoreProvider)
    .collection('announcements')
    .orderBy('createdAt', descending: true)
    .limit(5)
    .snapshots()
    .map((s) => s.docs));

/// Tenant banner on Explore. Hidden when there is nothing to show.
class AnnouncementBanner extends ConsumerWidget {
  const AnnouncementBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final docs = ref.watch(announcementsProvider).valueOrNull ?? [];
    if (docs.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 92,
      child: PageView(children: [
        for (final d in docs)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.campaign_outlined),
                title: Text('${d.data()['title']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('${d.data()['message']}',
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: Text('${d.data()['title']}'),
                    content: SingleChildScrollView(
                        child: Text('${d.data()['message']}')),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Close')),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Admin page: notify users in the app, or post to the Explore banner.
class AdminAnnouncementsTab extends ConsumerStatefulWidget {
  const AdminAnnouncementsTab({super.key});

  @override
  ConsumerState<AdminAnnouncementsTab> createState() => _AdminState();
}

class _AdminState extends ConsumerState<AdminAnnouncementsTab> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  String _audience = 'all';
  final _selected = <String>{};
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  bool _filled() {
    if (_title.text.trim().isNotEmpty && _message.text.trim().isNotEmpty) {
      return true;
    }
    showMessage(context, 'Enter a title and a message.', error: true);
    return false;
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    final ok =
        await runGuarded(context, (b) => setState(() => _busy = b), action);
    if (ok && mounted) {
      _title.clear();
      _message.clear();
      showMessage(context, done);
    }
  }

  Future<void> _send() async {
    if (!_filled()) return;
    final users = (ref.read(allUsersProvider).valueOrNull ?? [])
        .where((u) =>
            u.role != UserRole.admin &&
            switch (_audience) {
              'tenant' => u.role == UserRole.tenant,
              'landlord' => u.role == UserRole.landlord,
              'choose' => _selected.contains(u.uid),
              _ => true,
            })
        .toList();
    if (users.isEmpty) {
      showMessage(context, 'Choose who to notify.', error: true);
      return;
    }
    final db = ref.read(firestoreProvider);
    final batch = db.batch();
    for (final u in users) {
      batch.set(db.collection('notifications').doc(), {
        'userId': u.uid,
        'type': 'announcement',
        'title': _title.text.trim(),
        'body': _message.text.trim(),
        'data': <String, String>{},
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await _run(batch.commit, 'Sent to ${users.length} user(s).');
  }

  Future<void> _post() async {
    if (!_filled()) return;
    await _run(
      () => ref.read(firestoreProvider).collection('announcements').add({
        'title': _title.text.trim(),
        'message': _message.text.trim(),
        'createdAt': Timestamp.now(),
      }),
      'Posted to the banner.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(announcementsProvider);
    final people = (ref.watch(allUsersProvider).valueOrNull ?? [])
        .where((u) => u.role != UserRole.admin);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Announcements', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(
        initialValue: _audience,
        decoration: const InputDecoration(labelText: 'Notify'),
        items: const [
          DropdownMenuItem(value: 'all', child: Text('All users')),
          DropdownMenuItem(value: 'tenant', child: Text('Tenants')),
          DropdownMenuItem(value: 'landlord', child: Text('Landlords')),
          DropdownMenuItem(value: 'choose', child: Text('Choose people')),
        ],
        onChanged: (v) => setState(() => _audience = v ?? 'all'),
      ),
      if (_audience == 'choose') ...[
        const SizedBox(height: 12),
        Text('${_selected.length} selected'),
        Card(
          child: SizedBox(
            height: 240,
            child: ListView(children: [
              for (final u in people)
                CheckboxListTile(
                  value: _selected.contains(u.uid),
                  title: Text(u.displayName),
                  subtitle: Text('${u.role.name} · ${u.email}'),
                  onChanged: (checked) => setState(() {
                    if (checked ?? false) {
                      _selected.add(u.uid);
                    } else {
                      _selected.remove(u.uid);
                    }
                  }),
                ),
            ]),
          ),
        ),
      ],
      const SizedBox(height: 12),
      TextField(
        controller: _title,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'Title'),
      ),
      TextField(
        controller: _message,
        maxLength: 500,
        maxLines: 4,
        decoration: const InputDecoration(labelText: 'Message'),
      ),
      const SizedBox(height: 8),
      FilledButton(
          onPressed: _busy ? null : _send,
          child: const Text('Send notification')),
      const SizedBox(height: 8),
      OutlinedButton(
          onPressed: _busy ? null : _post,
          child: const Text('Post to Explore banner')),
      const SizedBox(height: 16),
      if (docs.hasError) Text('Error: ${docs.error}'),
      for (final d in docs.valueOrNull ?? [])
        Card(
          child: ListTile(
            title: Text('${d.data()['title']}'),
            subtitle: Text('${d.data()['message']}'),
            trailing: IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () =>
                  runGuarded(context, (_) {}, () => d.reference.delete()),
            ),
          ),
        ),
    ]);
  }
}
