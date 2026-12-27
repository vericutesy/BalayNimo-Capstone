import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/features/property/presentation/widgets/property_widgets.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class MyListingsPage extends ConsumerWidget {
  const MyListingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    final listings = ref.watch(myListingsProvider);
    final canCreate = user?.isVerified ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.myListings)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: canCreate
            ? () => context.push('/listings/new')
            : () => context.push('/verification'),
        icon: Icon(canCreate ? Icons.add : Icons.shield_outlined),
        label: Text(
            canCreate ? AppStrings.newListing : AppStrings.verifyFirstToList),
      ),
      body: listings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => const Center(child: Text(AppStrings.genericError)),
        data: (items) => items.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child:
                      Text(AppStrings.noListings, textAlign: TextAlign.center),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (context, i) => PropertyCard(
                  property: items[i],
                  showStatus: true,
                  onTap: () => context.push('/listings/${items[i].id}'),
                ),
              ),
      ),
    );
  }
}
