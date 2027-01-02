import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:balaynimo/features/property/data/property_mapper.dart';
import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/core/widgets/glass.dart';
import 'package:balaynimo/features/admin/data/admin_repository.dart';
import 'package:balaynimo/features/admin/presentation/landlord_applications_tab.dart';
import 'package:balaynimo/features/announcements/announcements.dart';
import 'package:balaynimo/features/auth/presentation/auth_providers.dart';
import 'package:balaynimo/features/moderation/data/moderation_repository.dart';
import 'package:balaynimo/features/moderation/presentation/admin_tabs.dart';
import 'package:balaynimo/features/admin/presentation/user_history_page.dart';
import 'package:balaynimo/features/property/presentation/property_details_page.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/features/property/presentation/widgets/property_widgets.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:balaynimo/features/support/support.dart';

final _usersSeenProvider = StreamProvider.autoDispose<DateTime?>((ref) {
  final uid = ref.watch(currentUserProvider).valueOrNull?.uid;
  if (uid == null) return const Stream.empty();
  return ref
      .watch(firestoreProvider)
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((d) => (d.data()?['usersSeenAt'] as Timestamp?)?.toDate());
});

class AdminHomePage extends ConsumerWidget {
  const AdminHomePage({super.key});

  static const _menu = [
    (Icons.dashboard_outlined, 'Dashboard'),
    (Icons.verified_user_outlined, 'Verification'),
    (Icons.real_estate_agent_outlined, 'Landlords'),
    (Icons.home_work_outlined, 'Listings'),
    (Icons.people_outline, 'Users'),
    (Icons.shield_outlined, 'Moderation'),
    (Icons.receipt_long_outlined, 'Payments'),
    (Icons.campaign_outlined, 'Announcements'),
    (Icons.support_agent, 'Support'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width > 900;
    final users = ref.watch(allUsersProvider).valueOrNull ?? [];
    final seen = ref.watch(_usersSeenProvider).valueOrNull ??
        DateTime.now().subtract(const Duration(days: 7));
    final counts = [
      0, // Dashboard
      ref.watch(pendingVerificationsProvider).valueOrNull?.length ?? 0,
      ref.watch(landlordApplicationsProvider).valueOrNull?.length ?? 0,
      ref.watch(pendingListingsProvider).valueOrNull?.length ?? 0,
      users
          .where((u) =>
              u.role != UserRole.admin && (u.createdAt?.isAfter(seen) ?? false))
          .length, // new users this week
      (ref.watch(openReportsProvider).valueOrNull?.length ?? 0) +
          (ref.watch(openFlagsProvider).valueOrNull?.length ?? 0) +
          (ref.watch(openAppealsProvider).valueOrNull?.length ?? 0),
      0, // Payments
      0, // Announcements
      ref
              .watch(allTicketsProvider)
              .valueOrNull
              ?.where((t) => t.data()['status'] == 'open')
              .length ??
          0, // Support
    ];
    return DefaultTabController(
      length: 9,
      child: Builder(builder: (context) {
        final tabs = DefaultTabController.of(context);
        return Scaffold(
          body: Row(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: GlassCard(
                child: AnimatedBuilder(
                  animation: tabs,
                  builder: (_, __) => NavigationRail(
                    backgroundColor: Colors.transparent,
                    extended: wide,
                    selectedIndex: tabs.index,
                    onDestinationSelected: (i) {
                      tabs.animateTo(i);
                      final uid =
                          ref.read(currentUserProvider).valueOrNull?.uid;
                      if (i == 4 && uid != null) {
                        ref
                            .read(firestoreProvider)
                            .collection('users')
                            .doc(uid)
                            .update({'usersSeenAt': Timestamp.now()});
                      }
                    },
                    leading: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(wide ? AppStrings.appName : 'BN',
                          style: Theme.of(context).textTheme.titleLarge),
                    ),
                    trailing: TextButton.icon(
                      icon: const Icon(Icons.logout),
                      label: const Text('Log out'),
                      onPressed: () async {
                        if (await confirmLogout(context)) {
                          ref.read(authRepositoryProvider).signOut();
                        }
                      },
                    ),
                    destinations: [
                      for (var i = 0; i < _menu.length; i++)
                        NavigationRailDestination(
                          icon: Badge(
                            isLabelVisible: counts[i] > 0,
                            label: Text('${counts[i]}'),
                            child: Icon(_menu[i].$1),
                          ),
                          label: Text(_menu[i].$2),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const Expanded(
              child: TabBarView(
                physics: NeverScrollableScrollPhysics(),
                children: [
                  AdminOverviewTab(),
                  _PendingTab(),
                  LandlordApplicationsTab(),
                  _ListingsTab(),
                  _UsersTab(),
                  AdminModerationTab(),
                  AdminPaymentsTab(),
                  AdminAnnouncementsTab(),
                  AdminSupportTab(),
                ],
              ),
            ),
          ]),
        );
      }),
    );
  }
}

class _PendingTab extends ConsumerWidget {
  const _PendingTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(pendingVerificationsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: SelectableText('$e')),
          data: (users) => users.isEmpty
              ? const Center(child: Text('Nothing here yet.'))
              : ListView(padding: const EdgeInsets.all(20), children: [
                  for (final u in users)
                    Card(
                      child: ListTile(
                        title: Text(u.displayName),
                        subtitle: Text('${u.role.name} · ${u.email}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => _ReviewPage(user: u))),
                      ),
                    ),
                ]),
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
    const reasons = [
      'Unclear or blurry images',
      'Expired ID',
      'Missing information',
      'Information does not match the ID',
      'Selfie does not match the ID',
      'Other',
    ];
    String? picked;
    var typed = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setDialog) {
        final reason = picked == 'Other' ? typed.trim() : picked ?? '';
        return AlertDialog(
          title: const Text(AppStrings.rejectReason),
          content: SizedBox(
            width: 400,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: picked,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Select a reason'),
                items: [
                  for (final r in reasons)
                    DropdownMenuItem(value: r, child: Text(r)),
                ],
                onChanged: (v) => setDialog(() => picked = v),
              ),
              if (picked == 'Other') ...[
                const SizedBox(height: 12),
                TextField(
                  maxLines: 3,
                  autofocus: true,
                  decoration:
                      const InputDecoration(labelText: 'Type the reason'),
                  onChanged: (v) => setDialog(() => typed = v),
                ),
              ],
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text(AppStrings.cancel)),
            FilledButton(
              style: FilledButton.styleFrom(
                  minimumSize: const Size(110, 44)), // ← add this
              onPressed:
                  reason.isEmpty ? null : () => Navigator.pop(ctx, reason),
              child: const Text(AppStrings.reject),
            ),
          ],
        );
      }),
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
                          'Mobile: ${d.idInfo!['mobile'] ?? '-'}\n'
                          'Email: ${d.idInfo!['email'] ?? '-'}\n'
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

class _UsersTab extends ConsumerStatefulWidget {
  const _UsersTab();

  @override
  ConsumerState<_UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends ConsumerState<_UsersTab> {
  String _filter = 'All';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(allUsersProvider);
    final me = ref.watch(currentUserProvider).valueOrNull;
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => const Center(child: Text(AppStrings.genericError)),
      data: (all) {
        List<AppUser> pick(Set<VerificationStatus> s, {bool reviewed = false}) {
          DateTime date(AppUser u) =>
              (reviewed ? u.verificationReviewedAt : u.createdAt) ??
              DateTime(0);
          return all
              .where((u) =>
                  u.role != UserRole.admin &&
                  s.contains(u.verificationStatus) &&
                  '${u.displayName} ${u.email}'
                      .toLowerCase()
                      .contains(_query.toLowerCase()))
              .toList()
            ..sort((a, b) => date(b).compareTo(date(a)));
        }

        Widget tile(AppUser u) {
          final reviewedAt = u.verificationReviewedAt;
          final joined = u.createdAt;
          final isNew = u.verificationStatus == VerificationStatus.unverified &&
              joined != null &&
              DateTime.now().difference(joined).inDays < 7;
          return ListTile(
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (ctx) => UserHistoryPage(
                      user: u,
                      onReview:
                          u.verificationStatus == VerificationStatus.pending
                              ? () => Navigator.of(ctx).pushReplacement(
                                  MaterialPageRoute<void>(
                                      builder: (_) => _ReviewPage(user: u)))
                              : null,
                    ))),
            leading: CircleAvatar(child: Text(_initial(u))),
            title: Text(isNew ? '${u.displayName}  • NEW' : u.displayName),
            subtitle: Text([
              '${u.role.name} · ${u.email}',
              if (u.verificationStatus == VerificationStatus.rejected)
                'Reason: ${u.verificationRejectReason ?? '-'}',
              if (reviewedAt != null)
                'Reviewed: ${DateFormat.MMMd().add_jm().format(reviewedAt)}',
            ].join('\n')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IgnorePointer(child: VerificationChip(u.verificationStatus)),
              if (u.uid != me?.uid)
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
        }

        final sections = <String, List<AppUser>>{
          if (_filter == 'All' || _filter == 'Pending')
            'PENDING': pick({VerificationStatus.pending}),
          if (_filter == 'All')
            'RECENTLY REVIEWED': pick(
                {VerificationStatus.verified, VerificationStatus.rejected},
                reviewed: true),
          if (_filter == 'Approved')
            'APPROVED': pick({VerificationStatus.verified}, reviewed: true),
          if (_filter == 'Rejected')
            'REJECTED': pick({VerificationStatus.rejected}, reviewed: true),
          if (_filter == 'All' || _filter == 'Not verified')
            'NOT VERIFIED': pick({VerificationStatus.unverified}),
        }..removeWhere((_, users) => users.isEmpty);

        return Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: TextField(
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search name or email'),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: DropdownButtonFormField<String>(
              initialValue: _filter,
              decoration: const InputDecoration(labelText: 'Filter'),
              items: [
                for (final f in const [
                  'All',
                  'Pending',
                  'Approved',
                  'Rejected',
                  'Not verified'
                ])
                  DropdownMenuItem(value: f, child: Text(f)),
              ],
              onChanged: (v) => setState(() => _filter = v ?? 'All'),
            ),
          ),
          Expanded(
            child: sections.isEmpty
                ? const Center(child: Text(AppStrings.nothingHere))
                : ListView(children: [
                    for (final s in sections.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                        child: Text(s.key,
                            style: Theme.of(context).textTheme.titleSmall),
                      ),
                      ...s.value.map((u) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: GlassCard(child: tile(u)),
                          )),
                    ],
                  ]),
          ),
        ]);
      },
    );
  }
}

final _listingsByStatusProvider =
    StreamProvider.autoDispose.family((ref, String filter) {
  // Approved listings can later become rented or inactive
  final statuses = filter == 'active'
      ? ['active', 'rented', 'inactive']
      : [filter];
  return FirebaseFirestore.instance
      .collection('properties')
      .where('status', whereIn: statuses)
      .snapshots()
      .map((s) => s.docs
          .map((d) => PropertyMapper.fromMap(d.id, d.data()))
          .toList());
});

class _ListingsTab extends ConsumerStatefulWidget {
  const _ListingsTab();

  @override
  ConsumerState<_ListingsTab> createState() => _ListingsTabState();
}

class _ListingsTabState extends ConsumerState<_ListingsTab> {
  String _filter = 'pending_review';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_listingsByStatusProvider(_filter));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'pending_review', label: Text('Pending')),
              ButtonSegment(value: 'active', label: Text('Approved')),
              ButtonSegment(value: 'rejected', label: Text('Rejected')),
            ],
            selected: {_filter},
            onSelectionChanged: (v) => setState(() => _filter = v.first),
          ),
        ),
        Expanded(
          child: async.when(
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
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => PropertyDetailsPage(
                                  propertyId: items[i].id))),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
