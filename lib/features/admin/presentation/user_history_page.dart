import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class UserHistoryPage extends ConsumerWidget {
  const UserHistoryPage({super.key, required this.user, this.onReview});
  final AppUser user;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fmt = DateFormat.yMMMd().add_jm();
    return Scaffold(
      appBar: AppBar(title: Text(user.displayName)),
      body: StreamBuilder(
        stream: ref
            .read(firestoreProvider)
            .collection('audit_logs')
            .where('target', isEqualTo: 'users/${user.uid}')
            .snapshots(),
        builder: (context, snap) {
          DateTime date(Map<String, dynamic> m) =>
              (m['at'] as Timestamp?)?.toDate() ?? DateTime.now();
          final items = [...?snap.data?.docs.map((d) => d.data())]
            ..sort((a, b) => date(b).compareTo(date(a)));
          final rejected =
              items.where((m) => m['action'] == 'verification_rejected').length;
                    Widget info(IconData icon, String label, String value) => ListTile(
              dense: true,
              leading: Icon(icon),
              title: Text(label),
              subtitle: Text(value.isEmpty ? '-' : value));

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 700),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(children: [
                        CircleAvatar(
                          radius: 44,
                          foregroundImage: user.photoUrl == null
                              ? null
                              : NetworkImage(user.photoUrl!),
                          child: const Icon(Icons.person, size: 44),
                        ),
                        const SizedBox(height: 10),
                        Text(user.displayName,
                            style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        VerificationChip(user.verificationStatus),
                      ]),
                    ),
                  ),
                  Card(
                    child: Column(children: [
                      info(Icons.email_outlined, 'Email', user.email),
                      info(Icons.phone_outlined, 'Phone', user.phoneNumber),
                      info(Icons.badge_outlined, 'Role', user.role.name),
                      info(Icons.lock_outline, 'Account',
                          user.accountStatus.name),
                      info(
                          Icons.calendar_today_outlined,
                          'Joined',
                          user.createdAt == null
                              ? ''
                              : fmt.format(user.createdAt!)),
                    ]),
                  ),
                  if (onReview != null)
                    FilledButton(
                        onPressed: onReview,
                        child: const Text('Review documents')),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text('History · rejected $rejected time(s)',
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  if (snap.hasError) Text('Error: ${snap.error}'),
                  if (items.isEmpty) const Text('No admin actions yet.'),
                  for (final m in items)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          m['action'] == 'verification_approved'
                              ? Icons.check_circle
                              : m['action'] == 'verification_rejected'
                                  ? Icons.cancel
                                  : Icons.info,
                          color: m['action'] == 'verification_approved'
                              ? Colors.green
                              : m['action'] == 'verification_rejected'
                                  ? Colors.red
                                  : Colors.blueGrey,
                        ),
                        title: Text('${m['action']}'.replaceAll('_', ' ')),
                        subtitle: Text([
                          fmt.format(date(m)),
                          if (m['action'] == 'verification_rejected')
                            'Reason: ${m['reason'] ?? 'Not recorded'}',
                        ].join('\n')),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
