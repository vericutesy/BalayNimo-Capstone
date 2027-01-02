import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/applications/data/applications_repository.dart';
import 'package:balaynimo/features/applications/domain/application.dart';
import 'package:balaynimo/features/applications/presentation/apply_page.dart';
import 'package:balaynimo/features/comparison/presentation/compare_providers.dart';
import 'package:balaynimo/features/favorites/presentation/favorites_providers.dart';
import 'package:balaynimo/features/map/presentation/map_widgets.dart';
import 'package:balaynimo/features/matching/presentation/match_card.dart';
import 'package:balaynimo/features/messaging/presentation/chat_page.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_manager_page.dart';
import 'package:balaynimo/features/payments/presentation/move_in_cost_card.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_viewer_page.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/domain/repositories/property_repository.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/features/property/presentation/widgets/property_widgets.dart';
import 'package:balaynimo/features/moderation/domain/moderation.dart';
import 'package:balaynimo/features/moderation/presentation/report_dialog.dart';
import 'package:balaynimo/features/reviews/presentation/review_widgets.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:balaynimo/core/widgets/app_image.dart';
import 'package:balaynimo/features/property/presentation/widgets/price_insight.dart';
import 'package:balaynimo/features/property/presentation/ownership_proof.dart';

/// Listing detail. Owners see management actions, admins see review actions,
/// everyone else sees the read-only view (tenant actions arrive in later phases).
class PropertyDetailsPage extends ConsumerStatefulWidget {
  const PropertyDetailsPage({super.key, required this.propertyId});
  final String propertyId;

  @override
  ConsumerState<PropertyDetailsPage> createState() =>
      _PropertyDetailsPageState();
}

class _PropertyDetailsPageState extends ConsumerState<PropertyDetailsPage> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action,
      {String? done, bool pop = false}) async {
    final ok =
        await runGuarded(context, (b) => setState(() => _busy = b), action);
    if (!mounted || !ok) return;
    if (done != null) showMessage(context, done);
    if (pop) Navigator.of(context).pop();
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
    final async = ref.watch(propertyProvider(widget.propertyId));
    final me = ref.watch(currentUserProvider).valueOrNull;
    final repo = ref.read(propertyRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.listingDetails),
        actions: _tenantActions(async.valueOrNull, me),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text(AppStrings.genericError)),
        data: (p) {
          if (p == null) {
            return const Center(child: Text(AppStrings.nothingHere));
          }
          final isOwner = me != null && me.uid == p.landlordId;
          final isAdmin = me?.role == UserRole.admin;
          return ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              _Gallery(images: p.images),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 8, children: [
                      PropertyStatusChip(p.status),
                      if (p.isVerifiedListing)
                        const Chip(
                          avatar: Icon(Icons.verified,
                              size: 18, color: Colors.green),
                          label: Text(AppStrings.verifiedListing),
                          visualDensity: VisualDensity.compact,
                        ),
                    ]),
                    const SizedBox(height: 8),
                    Text(p.title,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(p.address.oneLine),
                    const SizedBox(height: 12),
                    Text('${Money.peso(p.priceCentavos)} / month',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    PriceInsight(property: p),
                    const SizedBox(height: 16),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      _Fact(Icons.bed_outlined, '${p.bedrooms} bedrooms'),
                      _Fact(Icons.bathtub_outlined, '${p.bathrooms} baths'),
                      _Fact(Icons.square_foot, '${p.floorAreaSqm} sqm'),
                      _Fact(Icons.people_outline, 'Up to ${p.maxOccupants}'),
                      _Fact(Icons.chair_outlined, p.furnishing.label),
                      _Fact(Icons.pets, p.petsAllowed ? 'Pets OK' : 'No pets'),
                      _Fact(Icons.smoking_rooms,
                          p.smokingAllowed ? 'Smoking OK' : 'No smoking'),
                    ]),
                    const SizedBox(height: 20),
                    Text(p.description),
                    const SizedBox(height: 20),
                    if (p.hasPanorama) ...[
                      FilledButton.icon(
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => PanoramaViewerPage(
                                    propertyId: p.id, title: p.title))),
                        icon: const Icon(Icons.threed_rotation),
                        label:
                            Text('View 360° tour (${p.panoramaSceneCount} room'
                                '${p.panoramaSceneCount == 1 ? '' : 's'})'),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (isOwner) ...[
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    PanoramaManagerPage(propertyId: p.id))),
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text(p.hasPanorama
                            ? 'Manage 360° tour'
                            : 'Add 360° tour'),
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (me != null &&
                        me.role == UserRole.tenant &&
                        p.status == PropertyStatus.active) ...[
                      MatchCard(property: p, tenant: me),
                      const SizedBox(height: 12),
                      LandlordRatingCard(
                          landlordId: p.landlordId,
                          landlordName: p.landlordName),
                      const SizedBox(height: 12),
                      MoveInCostCard(property: p),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => openChat(
                          context,
                          ref,
                          tenantId: me.uid,
                          tenantName: me.displayName,
                          landlordId: p.landlordId,
                          landlordName: p.landlordName,
                          propertyId: p.id,
                          propertyTitle: p.title,
                        ),
                        icon: const Icon(Icons.send_outlined),
                        label: const Text('Message the landlord'),
                      ),
                      const SizedBox(height: 10),
                      _applyButton(p, me),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => showReportDialog(context, ref,
                              type: ReportTarget.property,
                              targetId: p.id,
                              targetTitle: p.title),
                          icon: const Icon(Icons.flag_outlined),
                          label: const Text('Report this listing'),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Text('Location',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    PropertyMiniMap(lat: p.location.lat, lng: p.location.lng),
                    const SizedBox(height: 20),
                    _kv('Type', p.type.label),
                    _kv('Lease',
                        '${p.minLeaseMonths}–${p.maxLeaseMonths} months'),
                    _kv('Deposit / advance',
                        '${p.depositMonths} / ${p.advanceMonths} month(s)'),
                    _kv('Available from', Dates.short(p.availableFrom)),
                    _kv('Listed by', p.landlordName),
                    if (p.amenities.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(AppStrings.amenities,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, children: [
                        for (final a in p.amenities) Chip(label: Text(a)),
                      ]),
                    ],
                    if (p.houseRules.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text('House rules',
                          style: Theme.of(context).textTheme.titleMedium),
                      for (final r in p.houseRules) Text('• $r'),
                    ],
                    if (p.status == PropertyStatus.rejected &&
                        p.rejectReason != null &&
                        isOwner) ...[
                      const SizedBox(height: 16),
                      Card(
                        color: Theme.of(context).colorScheme.errorContainer,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Text('Rejected: ${p.rejectReason}'),
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    if (isOwner || isAdmin) ...[
                      OwnershipProofCard(property: p, isAdmin: isAdmin),
                      const SizedBox(height: 16),
                    ],
                    if (isOwner) ..._ownerActions(p, repo),
                    if (isAdmin && p.status == PropertyStatus.pendingReview)
                      ..._adminActions(p, repo, me!),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _applyButton(Property p, AppUser me) {
    final apps = ref.watch(myApplicationsProvider).valueOrNull ?? const [];
    final id = RentalApplication.idFor(me.uid, p.id);
    final existing = apps.where((a) => a.id == id).firstOrNull;
    if (existing != null &&
        !ApplicationRules.tenantCanReapply(existing.status)) {
      return OutlinedButton.icon(
        onPressed: () => context.push('/applications/$id'),
        icon: const Icon(Icons.assignment_turned_in_outlined),
        label: Text('Your application: ${existing.status.label}'),
      );
    }
    if (!me.isVerified) {
      return OutlinedButton.icon(
        onPressed: () => context.push('/verification'),
        icon: const Icon(Icons.shield_outlined),
        label: const Text('Verify your account to apply'),
      );
    }
    return FilledButton.icon(
      onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => ApplyPage(property: p))),
      icon: const Icon(Icons.send_outlined),
      label: const Text('Apply to rent'),
    );
  }

  /// Heart + compare buttons for tenants viewing an active listing.
  List<Widget> _tenantActions(Property? p, AppUser? me) {
    if (p == null || me == null || me.role != UserRole.tenant) return const [];
    if (p.status != PropertyStatus.active) return const [];
    final isFav = ref.watch(favoriteIdsProvider).contains(p.id);
    final inCompare = ref.watch(compareProvider).contains(p.id);
    return [
      IconButton(
        tooltip: inCompare ? 'Remove from compare' : 'Add to compare',
        icon: Icon(inCompare ? Icons.check_circle : Icons.compare_arrows,
            color: inCompare ? Colors.green : null),
        onPressed: () {
          final ok = ref.read(compareProvider.notifier).toggle(p.id);
          if (!ok) {
            showMessage(context, 'You can compare up to 3 homes.', error: true);
          }
        },
      ),
      IconButton(
        tooltip: isFav ? 'Remove from saved' : 'Save',
        icon: Icon(isFav ? Icons.favorite : Icons.favorite_border,
            color: isFav ? Colors.red : null),
        onPressed: () => _run(() => ref
            .read(favoritesRepositoryProvider)
            .toggle(me.uid, p, isFavorite: isFav)),
      ),
    ];
  }

  List<Widget> _ownerActions(Property p, PropertyRepository repo) {
    const gap = SizedBox(height: 10);
    Widget edit() => OutlinedButton.icon(
          onPressed:
              _busy ? null : () => context.push('/listings/${p.id}/edit'),
          icon: const Icon(Icons.edit_outlined),
          label: const Text(AppStrings.editListing),
        );
    switch (p.status) {
      case PropertyStatus.draft:
      case PropertyStatus.rejected:
        return [
          FilledButton(
            onPressed:
                _busy ? null : () => context.push('/listings/${p.id}/edit'),
            child: const Text('Edit and submit for review'),
          ),
          gap,
          if (p.status == PropertyStatus.draft)
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _run(() => repo.deleteDraft(p), pop: true),
              child: const Text(AppStrings.deleteDraft),
            ),
        ];
      case PropertyStatus.pendingReview:
        return [edit()];
      case PropertyStatus.active:
        return [
          edit(),
          gap,
          OutlinedButton(
            onPressed: _busy
                ? null
                : () =>
                    _run(() => repo.setStatus(p.id, PropertyStatus.inactive)),
            child: const Text(AppStrings.deactivate),
          ),
          gap,
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _run(() => repo.setStatus(p.id, PropertyStatus.rented)),
            child: const Text(AppStrings.markRented),
          ),
        ];
      case PropertyStatus.inactive:
      case PropertyStatus.rented:
        return [
          edit(),
          gap,
          if (p.verification == ListingVerification.verified)
            FilledButton(
              onPressed: _busy
                  ? null
                  : () =>
                      _run(() => repo.setStatus(p.id, PropertyStatus.active)),
              child: const Text(AppStrings.reactivateListing),
            ),
        ];
      case PropertyStatus.removed:
        return const [];
    }
  }

  List<Widget> _adminActions(
          Property p, PropertyRepository repo, AppUser admin) =>
      [
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final reason = await _askReason();
                      if (reason == null) return;
                      await _run(
                        () => repo.review(
                            propertyId: p.id,
                            adminUid: admin.uid,
                            approve: false,
                            reason: reason),
                        pop: true,
                      );
                    },
              child: const Text(AppStrings.reject),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: _busy ||
                      !proofApproved(
                          ref.watch(proofProvider(p.id)).valueOrNull, p)
                  ? null
                  : () => _run(
                        () => repo.review(
                            propertyId: p.id,
                            adminUid: admin.uid,
                            approve: true),
                        pop: true,
                      ),
              child: const Text(AppStrings.approve),
            ),
          ),
        ]),
      ];

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 140,
              child: Text(k, style: Theme.of(context).textTheme.bodySmall)),
          Expanded(child: Text(v)),
        ]),
      );
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Chip(
        avatar: Icon(icon, size: 18),
        label: Text(text),
        visualDensity: VisualDensity.compact,
      );
}

class _Gallery extends StatefulWidget {
  const _Gallery({required this.images});
  final List<PropertyImage> images;

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.images.isEmpty) {
      return AspectRatio(
        aspectRatio: 4 / 3,
        child: Container(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: const Icon(Icons.home_outlined, size: 64),
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Stack(children: [
        PageView.builder(
            itemCount: widget.images.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (_, i) => AppImage(widget.images[i].url)),
        Positioned(
          right: 12,
          bottom: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
                color: Colors.black54, borderRadius: BorderRadius.circular(14)),
            child: Text('${_page + 1} / ${widget.images.length}',
                style: const TextStyle(color: Colors.white)),
          ),
        ),
      ]),
    );
  }
}