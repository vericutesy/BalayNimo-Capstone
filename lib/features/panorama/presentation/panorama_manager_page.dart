import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/panorama/domain/panorama.dart';
import 'package:balaynimo/features/panorama/presentation/hotspot_editor_page.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_providers.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_viewer_page.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';

const kRoomTypes = [
  'Living room',
  'Bedroom',
  'Kitchen',
  'Bathroom',
  'Dining area',
  'Balcony',
  'Exterior',
  'Other',
];

/// Landlord tool: upload 360 photos (rooms) and configure hotspots.
class PanoramaManagerPage extends ConsumerStatefulWidget {
  const PanoramaManagerPage({super.key, required this.propertyId});
  final String propertyId;

  @override
  ConsumerState<PanoramaManagerPage> createState() =>
      _PanoramaManagerPageState();
}

class _PanoramaManagerPageState extends ConsumerState<PanoramaManagerPage> {
  bool _busy = false;

  Future<void> _add() async {
        final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              subtitle: const Text('Use panorama mode if your camera has it'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose 360° photo from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
        if (source == null || !mounted) return;
    if (source == ImageSource.camera) {
      final ready = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Take a panorama'),
          content: const Text(
              '1. Leave this app and open your phone camera.\n'
              '2. Choose Panorama mode.\n'
              '3. Stand in the middle of the room and turn slowly.\n'
              '4. Come back here and tap Choose photo.'),
          actions: [
                        if (!kIsWeb)
              TextButton(
                onPressed: () => const AndroidIntent(
                  action: 'android.media.action.STILL_IMAGE_CAMERA',
                  flags: [Flag.FLAG_ACTIVITY_NEW_TASK],
                ).launch(),
                child: const Text('Open camera'),
              ),
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Choose photo')),
          ],
        ),
      );
      if (ready != true) return;
    }
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 8192,
      imageQuality: 90,
    );
    if (x == null) return;
    final Uint8List bytes = await x.readAsBytes();

    // Warn when the image is not 2:1 (a true 360 equirectangular photo).
    ui.Image? img;
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      img = (await codec.getNextFrame()).image;
    } catch (_) {}
    if (!mounted) return;
    if (img != null &&
        !PanoramaRules.isEquirectangular(img.width, img.height)) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('This may not be a 360° photo'),
          content: Text(
              'A 360° panorama has a 2:1 ratio. This image is ${img!.width}×${img.height}. '
              'It will look stretched in the viewer.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Choose another')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Use anyway')),
          ],
        ),
      );
      if (proceed != true) return;
    }
    if (!mounted) return;
    final info = await _askInfo();
    if (info == null || !mounted) return;
    await runGuarded(context, (b) => setState(() => _busy = b), () async {
      await ref.read(panoramaRepositoryProvider).addScene(widget.propertyId,
          jpegBytes: bytes, title: info.$1, roomType: info.$2);
    });
  }

  Future<(String, String)?> _askInfo({PanoramaScene? existing}) {
    final title = TextEditingController(text: existing?.title ?? '');
    var room = kRoomTypes.contains(existing?.roomType)
        ? existing!.roomType
        : kRoomTypes.first;
    return showDialog<(String, String)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'Name this room' : 'Edit room'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Room name')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: room,
              decoration: const InputDecoration(labelText: 'Room type'),
              items: [
                for (final r in kRoomTypes)
                  DropdownMenuItem(value: r, child: Text(r))
              ],
              onChanged: (v) => setS(() => room = v ?? room),
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (title.text.trim().isNotEmpty) {
                  Navigator.pop(ctx, (title.text.trim(), room));
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(panoramaScenesProvider(widget.propertyId));
    final repo = ref.read(panoramaRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('360° tour'),
        actions: [
          if ((async.valueOrNull ?? const []).isNotEmpty)
            TextButton(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                      builder: (_) =>
                          PanoramaViewerPage(propertyId: widget.propertyId))),
              child: const Text('Preview'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _add,
        icon: _busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.add_a_photo_outlined),
        label: Text(_busy ? 'Uploading...' : 'Add room'),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const Center(child: Text('Could not load rooms.')),
        data: (scenes) => scenes.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'Add a 360° photo for each room. Use an equirectangular (2:1) image from a 360 camera or a phone panorama app.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: scenes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final s = scenes[i];
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [
                      AspectRatio(
                        aspectRatio: 2,
                        child: Image.network(s.imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Center(
                                child: Icon(Icons.broken_image_outlined))),
                      ),
                      ListTile(
                        title: Text(s.title),
                        subtitle: Text([
                          if (s.roomType.isNotEmpty) s.roomType,
                          '${s.hotspots.length} hotspot(s)',
                          if (s.isDefault) 'Starting room',
                        ].join(' · ')),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            switch (v) {
                              case 'hotspots':
                                Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                        builder: (_) => HotspotEditorPage(
                                            propertyId: widget.propertyId,
                                            sceneId: s.id)));
                              case 'rename':
                                final info = await _askInfo(existing: s);
                                if (info != null && context.mounted) {
                                  await runGuarded(
                                      context,
                                      (_) {},
                                      () => repo.updateSceneInfo(
                                          widget.propertyId, s.id,
                                          title: info.$1, roomType: info.$2));
                                }
                              case 'default':
                                await runGuarded(
                                    context,
                                    (_) {},
                                    () => repo.setDefault(
                                        widget.propertyId, s.id));
                              case 'delete':
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Delete this room?'),
                                    content: const Text(
                                        'Its photo and hotspots are removed, and links from other rooms are deleted.'),
                                    actions: [
                                      TextButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, false),
                                          child: const Text('Cancel')),
                                      FilledButton(
                                          onPressed: () =>
                                              Navigator.pop(ctx, true),
                                          child: const Text('Delete')),
                                    ],
                                  ),
                                );
                                if (ok == true && context.mounted) {
                                  await runGuarded(
                                      context,
                                      (_) {},
                                      () => repo.deleteScene(
                                          widget.propertyId, s));
                                }
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                                value: 'hotspots',
                                child: Text('Edit hotspots')),
                            const PopupMenuItem(
                                value: 'rename', child: Text('Rename')),
                            if (!s.isDefault)
                              const PopupMenuItem(
                                  value: 'default',
                                  child: Text('Set as starting room')),
                            const PopupMenuItem(
                                value: 'delete', child: Text('Delete')),
                          ],
                        ),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => HotspotEditorPage(
                                    propertyId: widget.propertyId,
                                    sceneId: s.id))),
                      ),
                    ]),
                  );
                },
              ),
      ),
    );
  }
}
