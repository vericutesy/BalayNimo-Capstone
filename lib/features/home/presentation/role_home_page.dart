import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/widgets/glass.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/auth/presentation/auth_providers.dart';
import 'package:balaynimo/features/home/presentation/tenant_shell.dart';
import 'package:balaynimo/features/messaging/data/messaging_repository.dart';
import 'package:balaynimo/features/notifications/data/notifications_repository.dart';
import 'package:balaynimo/features/notifications/data/push_service.dart';
import 'package:balaynimo/features/predictive/data/alerts_repository.dart';
import 'package:balaynimo/features/predictive/domain/maintenance_alert.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class _TileIcon extends ConsumerWidget {
  const _TileIcon(this.icon, this.types);
  final IconData icon;
  final Set<String> types;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref
            .watch(myNotificationsProvider)
            .valueOrNull
            ?.where((n) => !n.read && types.contains(n.type))
            .length ??
        0;
    return Badge(
      isLabelVisible: count > 0,
      label: Text('$count'),
      child: Icon(icon),
    );
  }
}

void _markSeen(WidgetRef ref, Set<String> types) {
  final items = ref.read(myNotificationsProvider).valueOrNull ?? [];
  ref.read(notificationsRepositoryProvider).markAllRead([
    for (final n in items)
      if (!n.read && types.contains(n.type)) n.id
  ]);
}

/// Account hub (profile, verification, listings entry, logout). Later phases add the discovery,
/// listings, applications and other role features alongside these entries.
class AccountScaffold extends ConsumerWidget {
  const AccountScaffold({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final isLandlord = user.role == UserRole.landlord;
    return Scaffold(
      appBar: AppBar(
        title: Text(isLandlord ? 'Landlord dashboard' : 'Find a home'),
        actions: [
          IconButton(
            tooltip: 'Messages',
            icon: Badge(
              isLabelVisible: ref.watch(unreadConversationsProvider) > 0,
              label: Text('${ref.watch(unreadConversationsProvider)}'),
              child: const Icon(Icons.send_outlined),
            ),
            onPressed: () => context.push('/messages'),
          ),
          IconButton(
            tooltip: 'Notifications',
            icon: Badge(
              isLabelVisible: ref.watch(unreadNotificationsProvider) > 0,
              label: Text('${ref.watch(unreadNotificationsProvider)}'),
              child: const Icon(Icons.notifications_none),
            ),
            onPressed: () => context.push('/notifications'),
          ),
          IconButton(
            tooltip: AppStrings.logout,
            icon: const Icon(Icons.logout),
            onPressed: () async {
              if (await confirmLogout(context)) {
                ref.read(authRepositoryProvider).signOut();
              }
            },
          ),
        ],
      ),
      body: GlassBackground(
          child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Hello, ${user.displayName}',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          GlassCard(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text(AppStrings.editProfile),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/profile/edit'),
            ),
          ),
          if (!isLandlord)
            GlassCard(
              child: ListTile(
                leading: const Icon(Icons.apartment),
                title: const Text('Become a Landlord'),
                subtitle: const Text('Apply to list your property'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/landlord-apply'),
              ),
            ),
          if (!user.isVerified)
            GlassCard(
              child: ListTile(
                leading:
                    const _TileIcon(Icons.shield_outlined, {'verification'}),
                title: const Text(AppStrings.verification),
                subtitle: const Text('Tap to view your verification.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  _markSeen(ref, {'verification'});
                  context.push('/verification');
                },
              ),
            ),
          if (isLandlord)
            GlassCard(
              child: ListTile(
                leading: const _TileIcon(Icons.apartment, {'listing'}),
                title: const Text(AppStrings.myListings),
                subtitle: Text(user.isVerified
                    ? 'Create and manage your rental listings.'
                    : AppStrings.verifyFirstToList),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  _markSeen(ref, {'listing'});
                  context.push('/listings');
                },
              ),
            ),
          GlassCard(
            child: ListTile(
              leading: const _TileIcon(
                  Icons.assignment_outlined, {'application', 'visit'}),
              title: Text(
                  isLandlord ? 'Applications received' : 'My applications'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                _markSeen(ref, {'application', 'visit'});
                context.push('/applications');
              },
            ),
          ),
          GlassCard(
            child: ListTile(
              leading: const _TileIcon(Icons.description_outlined, {'lease'}),
              title: Text(isLandlord ? 'Leases' : 'My lease'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                _markSeen(ref, {'lease'});
                context.push('/leases');
              },
            ),
          ),
          if (isLandlord)
            GlassCard(
              child: ListTile(
                leading: const Icon(Icons.insights_outlined),
                title: const Text('Analytics'),
                subtitle:
                    const Text('Income, occupancy, repairs and listing funnel'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/analytics'),
              ),
            ),
          if (isLandlord) const _InsightsTile(),
          GlassCard(
            child: ListTile(
              leading: const Icon(Icons.star_outline),
              title: const Text('My reputation'),
              subtitle: const Text('Trust score and reviews'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/reputation'),
            ),
          ),
          GlassCard(
            child: ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: const Text('Document Center'),
              subtitle: const Text('Leases, receipts and ID'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/documents'),
            ),
          ),
          GlassCard(
            child: ListTile(
              leading: const Icon(Icons.support_agent),
              title: const Text('Help and Support'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/support'),
            ),
          ),
          GlassCard(
            child: ListTile(
              leading: const _TileIcon(Icons.build_outlined, {'maintenance'}),
              title: Text(isLandlord ? 'Maintenance requests' : 'Maintenance'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                _markSeen(ref, {'maintenance'});
                context.push('/maintenance');
              },
            ),
          ),
          GlassCard(
            child: ListTile(
              leading: const _TileIcon(Icons.receipt_long_outlined,
                  {'payment_received', 'rent_reminder', 'rent_overdue'}),
              title: Text(isLandlord ? 'Payments received' : 'Payment history'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                _markSeen(
                    ref, {'payment_received', 'rent_reminder', 'rent_overdue'});
                context.push('/payments');
              },
            ),
          ),
          GlassCard(
            child: ListTile(
              leading: const Icon(Icons.tune),
              title: const Text('My preferences'),
              subtitle: Text(user.tenantPreferences.isEmpty
                  ? 'Set your budget and needs to see match scores.'
                  : 'Used to score how well homes fit you.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/preferences'),
            ),
          ),
        ],
      )),
    );
  }
}

/// Landlord entry to predictive maintenance, with the number of active alerts.
class _InsightsTile extends ConsumerWidget {
  const _InsightsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled =
        ref.watch(currentUserProvider).valueOrNull?.predictiveMaintenance ??
            false;
    final alerts = enabled ? ref.watch(myAlertsProvider).valueOrNull : null;
    final active = alerts == null ? 0 : AlertRules.activeCount(alerts);
    return GlassCard(
      child: ListTile(
        leading: Badge(
          isLabelVisible: active > 0,
          label: Text('$active'),
          child: const Icon(Icons.insights_outlined),
        ),
        title: const Text('Maintenance insights'),
        subtitle: Text(enabled
            ? (active == 0
                ? 'No risks detected.'
                : '$active property risk${active == 1 ? '' : 's'} to review.')
            : 'Optional: predict repairs before they happen.'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/insights'),
      ),
    );
  }
}

class BlockedPage extends ConsumerWidget {
  const BlockedPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.block, size: 56),
              const SizedBox(height: 16),
              const Text(AppStrings.accountSuspended,
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: () => ref.read(authRepositoryProvider).signOut(),
                child: const Text(AppStrings.logout),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// `/home`: tenants get the bottom-nav shell, landlords the account hub.
class RoleHomePage extends ConsumerWidget {
  const RoleHomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    ref.watch(
        pushSetupProvider); // registers this device for push notifications
    return user.role == UserRole.tenant
        ? const TenantShell(account: AccountScaffold())
        : const AccountScaffold();
  }
}
