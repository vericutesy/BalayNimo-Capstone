import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/admin/data/admin_repository.dart';
import 'package:balaynimo/features/auth/presentation/auth_providers.dart';
import 'package:balaynimo/features/moderation/presentation/admin_tabs.dart';
import 'package:balaynimo/features/property/presentation/property_details_page.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/features/property/presentation/widgets/property_widgets.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class AdminHomePage extends ConsumerWidget {
  const AdminHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 6,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('${AppStrings.appName} · ${AppStrings.admin}'),
          actions: [
            IconButton(
              tooltip: AppStrings.logout,
              icon: const Icon(Icons.logout),
              onPressed: () => ref.read(authRepositoryProvider).signOut(),
            ),
          ],
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(icon: Icon(Icons.dashboard_outlined), text: 'Overview'),
            Tab(
                icon: Icon(Icons.verified_user_outlined),
                text: AppStrings.userVerification),
            Tab(
                icon: Icon(Icons.home_work_outlined),
                text: AppStrings.listingsReview),
            Tab(
                icon: Icon(Icons.people_outline),
                text: AppStrings.userManagement),
            Tab(icon: Icon(Icons.shield_outlined), text: 'Moderation'),
            Tab(icon: Icon(Icons.receipt_long_outlined), text: 'Payments'),
          ]),
        ),
        body: const TabBarView(children: [
          AdminOverviewTab(),
          _PendingTab(),
          _ListingsTab(),
          _UsersTab(),
          AdminModerationTab(),
          AdminPaymentsTab(),
        ]),
      ),
    );
  }
}

class _PendingTab extends ConsumerWidget {
  const _PendingTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pendingVerificationsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => const Center(child: Text(AppStrings.genericError)),
      data: (users) => users.isEmpty
          ? const Center(child: Text(AppStrings.nothingHere))
          : ListView.separated(
              itemCount: users.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final u = users[i];
                return ListTile(
                  leading: CircleAvatar(child: Text(_initial(u))),
                  title: Text(u.displayName),
                  subtitle: Text('${u.role.name} · ${u.email}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => _ReviewPage(user: u))),
                );
              },
            ),
    );
  }
}

String _initial(AppUser u) =>
    u.displayName.isEmpty ? '?' : u.displayName[0].toUpperCase();

class _ReviewPage extends ConsumerStatefulWidget {
  const _ReviewPage({required this.user});
  final AppUser user;

  @override
  ConsumerState<_ReviewPage> createState() => _ReviewPageState();
}

class _ReviewPageState extends ConsumerState<_ReviewPage> {
  late final Future<List<KycDocument>> _docs =
      ref.read(adminRepositoryProvider).loadDocuments(widget.user.uid);
  bool _busy = false;

  Future<void> _decide(bool approve) async {
    String? reason;
    if (!approve) {
      reason = await _askReason();
      if (reason == null) return;
    }
    final admin = ref.read(currentUserProvider).valueOrNull;
    if (admin == null) return;
    if (!mounted) return;
    final ok = await runGuarded(context, (b) => setState(() => _busy = b), () {
      return ref.read(adminRepositoryProvider).reviewVerification(
            uid: widget.user.uid,
            adminUid: admin.uid,
            approve: approve,
            reason: reason,
          );
    });
    if (ok && mounted) Navigator.of(context).pop();
  }

  Future<String?> _askReason() {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(AppStrings.rejectReason),
        content: TextField(controller: c, maxLines: 3, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(AppStrings.cancel)),
          FilledButton(
            onPressed: () {
              if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
            },
            child: const Text(AppStrings.reject),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.user;
    return Scaffold(
      appBar: AppBar(title: Text(u.displayName)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('${u.role.name.toUpperCase()} · ${u.email}\n${u.phoneNumber}'),
          const SizedBox(height: 16),
          FutureBuilder<List<KycDocument>>(
            future: _docs,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError || (snap.data ?? []).isEmpty) {
                return const Text(AppStrings.genericError);
              }
              return Column(children: [
                for (final d in snap.data!)
                  if (d.idInfo != null)
                    Card(
                      child: ListTile(
                        title: Text(d.idType ?? 'ID'),
                        subtitle: SelectableText(
                          'Name: ${d.idInfo!['name'] ?? '-'}\n'
                          'ID number: ${d.idInfo!['idNumber'] ?? '-'}\n'
                          'Birthdate: ${d.idInfo!['birthdate'] ?? '-'}\n'
                          'Address: ${d.idInfo!['address'] ?? '-'}\n'
                          'Expiry: ${d.idInfo!['expiry'] ?? '-'}',
                        ),
                      ),
                    ),
                for (final d in snap.data!) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      switch (d.docType) {
                        'government_id' => 'Valid ID (Front)',
                        'government_id_back' => 'Valid ID (Back)',
                        'selfie' => 'Selfie with ID',
                        _ => 'Proof of ownership',
                      },
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (ctx) => Dialog.fullscreen(
                          child: Stack(children: [
                            Positioned.fill(
                              child: InteractiveViewer(
                                maxScale: 6,
                                child:
                                    Image.network(d.url, fit: BoxFit.contain),
                              ),
                            ),
                            Positioned(
                              top: 12,
                              right: 12,
                              child: IconButton.filled(
                                onPressed: () => Navigator.pop(ctx),
                                icon: const Icon(Icons.close),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(d.url,
                            width: 320, height: 200, fit: BoxFit.cover),
                      ),
                    ),
                  ),
                ],
              ]);
            },
          ),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : () => _decide(false),
                child: const Text(AppStrings.reject),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _busy ? null : () => _decide(true),
                child: const Text(AppStrings.approve),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _UsersTab extends ConsumerWidget {
  const _UsersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allUsersProvider);
    final me = ref.watch(currentUserProvider).valueOrNull;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => const Center(child: Text(AppStrings.genericError)),
      data: (users) => ListView.separated(
        itemCount: users.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          final u = users[i];
          final isMe = u.uid == me?.uid;
          return ListTile(
            leading: CircleAvatar(child: Text(_initial(u))),
            title: Text(u.displayName),
            subtitle: Text('${u.role.name} · ${u.email}'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              VerificationChip(u.verificationStatus),
              if (!isMe && u.role != UserRole.admin)
                PopupMenuButton<AccountStatus>(
                  onSelected: (s) => runGuarded(context, (_) {}, () {
                    return ref
                        .read(adminRepositoryProvider)
                        .setAccountStatus(u.uid, s);
                  }),
                  itemBuilder: (_) => [
                    if (u.accountStatus == AccountStatus.active)
                      const PopupMenuItem(
                          value: AccountStatus.suspended,
                          child: Text(AppStrings.suspend))
                    else
                      const PopupMenuItem(
                          value: AccountStatus.active,
                          child: Text(AppStrings.reactivate)),
                  ],
                ),
            ]),
          );
        },
      ),
    );
  }
}

class _ListingsTab extends ConsumerWidget {
  const _ListingsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pendingListingsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => const Center(child: Text(AppStrings.genericError)),
      data: (items) => items.isEmpty
          ? const Center(child: Text(AppStrings.nothingHere))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, i) => PropertyCard(
                property: items[i],
                showStatus: true,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) =>
                        PropertyDetailsPage(propertyId: items[i].id))),
              ),
            ),
    );
  }
}
