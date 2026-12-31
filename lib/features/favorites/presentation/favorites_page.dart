import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/widgets/inbox_actions.dart';
import 'package:balaynimo/core/utils/formatters.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/favorites/presentation/favorites_providers.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class FavoritesPage extends ConsumerWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(favoritesProvider);
    final user = ref.watch(currentUserProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(
          title: const Text('Saved homes'), actions: const [InboxActions()]),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load your saved homes.')),
        data: (items) => items.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Tap the heart on a listing to save it here.',
                      textAlign: TextAlign.center),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final f = items[i];
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(10),
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: f.coverUrl == null
                              ? const Icon(Icons.home_outlined)
                              : Image.network(f.coverUrl!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) =>
                                      const Icon(Icons.home_outlined)),
                        ),
                      ),
                      title: Text(f.title,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          '${Money.peso(f.priceCentavos)} / month\n${f.city}'),
                      isThreeLine: true,
                      trailing: IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.favorite, color: Colors.red),
                        onPressed: user == null
                            ? null
                            : () => runGuarded(context, (_) {}, () {
                                  return ref
                                      .read(favoritesRepositoryProvider)
                                      .remove(user.uid, f.propertyId);
                                }),
                      ),
                      onTap: () => context.push('/property/${f.propertyId}'),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
