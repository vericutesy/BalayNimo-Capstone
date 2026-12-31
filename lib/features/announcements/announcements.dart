import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:balaynimo/features/admin/data/admin_repository.dart';
import 'package:balaynimo/shared/domain/app_user.dart';

Future<void> composeEmail(BuildContext context,
    {String to = '',
    List<String> bcc = const [],
    String subject = '',
    String body = ''}) async {
  final uri = Uri.https('mail.google.com', '/mail/', {
    'view': 'cm',
    'fs': '1',
    if (to.isNotEmpty) 'to': to,
    if (bcc.isNotEmpty) 'bcc': bcc.join(','),
    if (subject.isNotEmpty) 'su': subject,
    if (body.isNotEmpty) 'body': body,
  });
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    showMessage(context, 'Could not open Gmail.', error: true);
  }
}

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

/// Admin page for posting and removing announcements.
class AdminAnnouncementsTab extends ConsumerStatefulWidget {
  const AdminAnnouncementsTab({super.key});

  @override
  ConsumerState<AdminAnnouncementsTab> createState() => _AdminState();
}

class _AdminState extends ConsumerState<AdminAnnouncementsTab> {
  final _title = TextEditingController();
  final _message = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final title = _title.text.trim();
    final message = _message.text.trim();
    if (title.isEmpty || message.isEmpty) {
      showMessage(context, 'Enter a title and a message.', error: true);
      return;
    }
    final ok = await runGuarded(context, (b) => setState(() => _busy = b), () {
      return ref.read(firestoreProvider).collection('announcements').add({
        'title': title,
        'message': message,
        'createdAt': Timestamp.now(),
      });
    });
    if (ok && mounted) {
      _title.clear();
      _message.clear();
      showMessage(context, 'Announcement posted.');
    }
  }

  void _email(UserRole? role) {
    final users = ref.read(allUsersProvider).valueOrNull ?? [];
    final emails = [
      for (final u in users)
        if (u.role != UserRole.admin &&
            (role == null || u.role == role) &&
            u.email.isNotEmpty)
          u.email
    ];
    if (emails.isEmpty) {
      showMessage(context, 'No users to email.', error: true);
      return;
    }
    composeEmail(context,
        bcc: emails, subject: _title.text.trim(), body: _message.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final docs = ref.watch(announcementsProvider);
    return ListView(padding: const EdgeInsets.all(20), children: [
      Text('Announcements', style: Theme.of(context).textTheme.titleLarge),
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
      FilledButton(onPressed: _busy ? null : _post, child: const Text('Post')),
      Wrap(spacing: 8, children: [
        TextButton.icon(
            onPressed: () => _email(null),
            icon: const Icon(Icons.email_outlined),
            label: const Text('Email all')),
        TextButton(
            onPressed: () => _email(UserRole.tenant),
            child: const Text('Email tenants')),
        TextButton(
            onPressed: () => _email(UserRole.landlord),
            child: const Text('Email landlords')),
      ]),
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
