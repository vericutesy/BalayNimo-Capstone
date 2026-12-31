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
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('User details')),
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
          final address = [user.barangay, user.city]
              .where((s) => s.isNotEmpty)
              .join(', ');
          final contact = user.emergencyContact;

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(children: [
                        CircleAvatar(
                          radius: 52,
                          foregroundImage: user.photoUrl == null
                              ? null
                              : NetworkImage(user.photoUrl!),
                          child: const Icon(Icons.person, size: 52),
                        ),
                        const SizedBox(height: 12),
                        Text(user.displayName,
                            textAlign: TextAlign.center,
                            style: theme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 10),
                        Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.center,
                            children: [
                              Chip(label: Text(user.role.name.toUpperCase())),
                              VerificationChip(user.verificationStatus),
                              Chip(label: Text(user.accountStatus.name)),
                            ]),
                        if (onReview != null) ...[
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: onReview,
                            icon: const Icon(Icons.fact_check_outlined),
                            label: const Text('Review documents'),
                          ),
                        ],
                      ]),
                    ),
                  ),
                  const SizedBox(height: 8),
                  LayoutBuilder(builder: (context, box) {
                    final width = box.maxWidth > 600
                        ? (box.maxWidth - 8) / 2
                        : box.maxWidth;
                    Widget info(IconData icon, String label, String value) =>
                        SizedBox(
                          width: width,
                          child: Card(
                            child: ListTile(
                              leading: CircleAvatar(child: Icon(icon)),
                              title: Text(label, style: theme.bodySmall),
                              subtitle: Text(value.isEmpty ? '-' : value,
                                  style: theme.titleSmall),
                            ),
                          ),
                        );
                    return Wrap(spacing: 8, children: [
                      info(Icons.email_outlined, 'Email', user.email),
                      info(Icons.phone_outlined, 'Phone', user.phoneNumber),
                      info(Icons.place_outlined, 'Address', address),
                      info(
                          Icons.calendar_today_outlined,
                          'Joined',
                          user.createdAt == null
                              ? ''
                              : fmt.format(user.createdAt!)),
                      info(
                          Icons.contact_emergency_outlined,
                          'Emergency contact',
                          [contact.name, contact.relationship, contact.phone]
                              .where((s) => s.isNotEmpty)
                              .join(' · ')),
                    ]);
                  }),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('History', style: theme.titleLarge),
                  ),
                  if (snap.hasError) Text('Error: ${snap.error}'),
                  if (items.isEmpty) const Text('No admin actions yet.'),
                  for (final m in items) _entry(context, m, fmt.format(date(m))),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _entry(BuildContext context, Map<String, dynamic> m, String when) {
    final action = '${m['action']}';
    final rejected = action.endsWith('_rejected');
    final (icon, color) = rejected
        ? (Icons.cancel, Colors.red)
        : action.endsWith('_approved')
            ? (Icons.check_circle, Colors.green)
            : (Icons.info, Colors.blueGrey);
    final words = action.replaceAll('_', ' ');
    return Card(
      child: ListTile(
        leading: Icon(icon, color: color, size: 32),
        title: Text(words.isEmpty
            ? words
            : words[0].toUpperCase() + words.substring(1)),
        subtitle: Text([
          when,
          if (rejected) 'Reason: ${m['reason'] ?? 'Not recorded'}',
        ].join('\n')),
      ),
    );
  }
}