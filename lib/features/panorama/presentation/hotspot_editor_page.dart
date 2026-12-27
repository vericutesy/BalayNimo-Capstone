import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/panorama/domain/panorama.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_providers.dart';
import 'package:balaynimo/features/panorama/presentation/panorama_view.dart';

/// Landlord tool: tap the panorama to place a hotspot, then describe it.
class HotspotEditorPage extends ConsumerStatefulWidget {
  const HotspotEditorPage(
      {super.key, required this.propertyId, required this.sceneId});
  final String propertyId;
  final String sceneId;

  @override
  ConsumerState<HotspotEditorPage> createState() => _HotspotEditorPageState();
}

class _HotspotEditorPageState extends ConsumerState<HotspotEditorPage> {
  PanoramaViewController? _view;

  List<PanoramaScene> get _scenes =>
      ref.read(panoramaScenesProvider(widget.propertyId)).valueOrNull ??
      const [];

  PanoramaScene? get _scene {
    for (final s in _scenes) {
      if (s.id == widget.sceneId) return s;
    }
    return null;
  }

  Future<void> _onPick(double yaw, double pitch) async {
    final scene = _scene;
    if (scene == null) return;
    final draft = await showDialog<Hotspot>(
      context: context,
      builder: (_) => _HotspotDialog(
        yaw: yaw,
        pitch: pitch,
        otherScenes: _scenes.where((s) => s.id != scene.id).toList(),
      ),
    );
    if (draft == null || !mounted) return;
    final error = PanoramaRules.validateHotspot(draft,
        sceneId: scene.id, sceneIds: _scenes.map((s) => s.id).toSet());
    if (error != null) {
      showMessage(context, error, error: true);
      return;
    }
    await runGuarded(context, (_) {}, () {
      return ref.read(panoramaRepositoryProvider).saveHotspots(
          widget.propertyId, scene.id, [...scene.hotspots, draft]);
    });
  }

  Future<void> _delete(Hotspot h) async {
    final scene = _scene;
    if (scene == null) return;
    await runGuarded(context, (_) {}, () {
      return ref.read(panoramaRepositoryProvider).saveHotspots(
          widget.propertyId,
          scene.id,
          scene.hotspots.where((x) => x.id != h.id).toList());
    });
  }

  Future<void> _onView(double yaw, double pitch, double hfov) async {
    await runGuarded(context, (_) {}, () {
      return ref.read(panoramaRepositoryProvider).saveInitialView(
          widget.propertyId, widget.sceneId,
          yaw: yaw, pitch: pitch, hfov: hfov);
    });
    if (mounted) showMessage(context, 'Starting view saved.');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(panoramaScenesProvider(widget.propertyId));
    final scenes = async.valueOrNull ?? const <PanoramaScene>[];
    final scene = _scene;

    return Scaffold(
      appBar: AppBar(
        title: Text(scene?.title ?? 'Hotspots'),
        actions: [
          TextButton(
            onPressed: () => _view?.requestView(),
            child: const Text('Save view'),
          ),
        ],
      ),
      body: scene == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Expanded(
                flex: 3,
                child: PanoramaView(
                  config: PanoramaRules.viewerConfig(scenes,
                      firstSceneId: scene.id),
                  editMode: true,
                  onPick: _onPick,
                  onViewReported: _onView,
                  onController: (c) => _view = c,
                ),
              ),
              Container(
                width: double.infinity,
                color: Theme.of(context).colorScheme.primaryContainer,
                padding: const EdgeInsets.all(10),
                child: const Text(
                  'Tap anywhere on the panorama to add a hotspot. "Save view" stores where the tour starts looking.',
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                flex: 2,
                child: scene.hotspots.isEmpty
                    ? const Center(child: Text('No hotspots in this room yet.'))
                    : ListView(children: [
                        for (final h in scene.hotspots)
                          ListTile(
                            leading: Icon(switch (h.type) {
                              HotspotType.info => Icons.info_outline,
                              HotspotType.appliance => Icons.kitchen,
                              HotspotType.sceneLink =>
                                Icons.arrow_circle_right_outlined,
                            }),
                            title: Text(h.label),
                            subtitle: Text(
                                h.type == HotspotType.sceneLink
                                    ? 'Leads to ${scenes.where((s) => s.id == h.targetSceneId).map((s) => s.title).firstOrNull ?? 'a removed room'}'
                                    : (h.description.isEmpty
                                        ? h.type.label
                                        : h.description),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis),
                            trailing: IconButton(
                              tooltip: 'Delete',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _delete(h),
                            ),
                          ),
                      ]),
              ),
            ]),
    );
  }
}

class _HotspotDialog extends StatefulWidget {
  const _HotspotDialog(
      {required this.yaw, required this.pitch, required this.otherScenes});
  final double yaw;
  final double pitch;
  final List<PanoramaScene> otherScenes;

  @override
  State<_HotspotDialog> createState() => _HotspotDialogState();
}

class _HotspotDialogState extends State<_HotspotDialog> {
  final _label = TextEditingController();
  final _desc = TextEditingController();
  HotspotType _type = HotspotType.info;
  String? _target;

  @override
  void dispose() {
    _label.dispose();
    _desc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canLink = widget.otherScenes.isNotEmpty;
    return AlertDialog(
      title: const Text('New hotspot'),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<HotspotType>(
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Type'),
            items: [
              for (final t in HotspotType.values)
                if (t != HotspotType.sceneLink || canLink)
                  DropdownMenuItem(value: t, child: Text(t.label)),
            ],
            onChanged: (v) => setState(() => _type = v ?? _type),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _label,
            maxLength: PanoramaRules.maxLabelLength,
            decoration: const InputDecoration(
                labelText: 'Label (e.g. Air conditioner)'),
          ),
          if (_type == HotspotType.sceneLink)
            DropdownButtonFormField<String>(
              initialValue: _target,
              decoration: const InputDecoration(labelText: 'Leads to'),
              items: [
                for (final s in widget.otherScenes)
                  DropdownMenuItem(value: s.id, child: Text(s.title)),
              ],
              onChanged: (v) => setState(() => _target = v),
            )
          else
            TextField(
              controller: _desc,
              maxLines: 3,
              maxLength: PanoramaRules.maxDescriptionLength,
              decoration: const InputDecoration(labelText: 'Details'),
            ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            Hotspot(
              id: 'h${DateTime.now().microsecondsSinceEpoch}',
              type: _type,
              yaw: widget.yaw.clamp(-180.0, 180.0),
              pitch: widget.pitch.clamp(-90.0, 90.0),
              label: _label.text,
              description: _type == HotspotType.sceneLink ? '' : _desc.text,
              targetSceneId: _type == HotspotType.sceneLink ? _target : null,
            ),
          ),
          child: const Text('Add'),
        ),
      ],
    );
  }
}
