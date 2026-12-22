import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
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
              child: const Icon(Icons.chat_bubble_outline),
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
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Hello, ${user.displayName}',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Align(
              alignment: Alignment.centerLeft,
              child: VerificationChip(user.verificationStatus)),
          const SizedBox(height: 20),
          if (!isLandlord)
            Card(
              child: ListTile(
                leading: const Icon(Icons.apartment),
                title: const Text('Become a Landlord'),
                subtitle: const Text('Apply to list your property'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/landlord-apply'),
              ),
            ),
          if (!user.isVerified)
            Card(
              child: ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: const Text(AppStrings.verification),
                subtitle: Text(switch (user.verificationStatus) {
                  VerificationStatus.pending =>
                    'Your documents are being reviewed.',
                  VerificationStatus.rejected =>
                    'Your submission was rejected. Tap to resubmit.',
                  _ => isLandlord
                      ? 'Verify to publish listings.'
                      : 'Verify to apply for rentals.',
                }),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/verification'),
              ),
            ),
          if (isLandlord)
            Card(
              child: ListTile(
                leading: const Icon(Icons.apartment),
                title: const Text(AppStrings.myListings),
                subtitle: Text(user.isVerified
                    ? 'Create and manage your rental listings.'
                    : AppStrings.verifyFirstToList),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/listings'),
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.assignment_outlined),
              title: Text(
                  isLandlord ? 'Applications received' : 'My applications'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/applications'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(isLandlord ? 'Leases' : 'My lease'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/leases'),
            ),
          ),
          if (isLandlord)
            Card(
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
          Card(
            child: ListTile(
              leading: const Icon(Icons.star_outline),
              title: const Text('My reputation'),
              subtitle: const Text('Trust score and reviews'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/reputation'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.build_outlined),
              title: Text(isLandlord ? 'Maintenance requests' : 'Maintenance'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/maintenance'),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: Text(isLandlord ? 'Payments received' : 'Payment history'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/payments'),
            ),
          ),
          if (!isLandlord)
            Card(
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
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text(AppStrings.editProfile),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.push('/profile/edit'),
            ),
          ),
        ],
      ),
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
    return Card(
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
