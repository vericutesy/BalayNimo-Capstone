import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/panorama/domain/panorama.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_providers.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_view.dart';

/// Full-screen 360 tour for tenants (and landlord preview).
class PanoramaViewerPage extends ConsumerWidget {
  const PanoramaViewerPage({super.key, required this.propertyId, this.title});
  final String propertyId;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(panoramaScenesProvider(propertyId));
    return Scaffold(
      appBar: AppBar(title: Text(title ?? '360° tour')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not load the tour.')),
        data: (scenes) {
          if (scenes.isEmpty) {
            return const Center(
                child: Padding(
              padding: EdgeInsets.all(32),
              child: Text('This listing has no 360° tour yet.',
                  textAlign: TextAlign.center),
            ));
          }
          return Column(children: [
            Expanded(
              child: PanoramaView(
                config: PanoramaRules.viewerConfig(scenes),
                onHotspot: (label, description, type) =>
                    _showHotspot(context, label, description, type),
              ),
            ),
            _Hint(count: scenes.length),
          ]);
        },
      ),
    );
  }

  void _showHotspot(BuildContext context, String label, String description, String type) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(type == 'appliance' ? Icons.kitchen : Icons.info_outline),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(label,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ]),
              if (description.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(description),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            'Drag to look around. Tap red dots for details'
            '${count > 1 ? ' and blue arrows to move between rooms' : ''}.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      );
}
