import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/leases/data/leases_repository.dart';
import 'package:balaynimo/features/leases/domain/lease.dart';
import 'package:balaynimo/features/maintenance/data/maintenance_repository.dart';
import 'package:balaynimo/features/maintenance/domain/maintenance.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Tenant reports a problem with the rented home, optionally with photos.
class NewRequestPage extends ConsumerStatefulWidget {
  const NewRequestPage({super.key});

  @override
  ConsumerState<NewRequestPage> createState() => _NewRequestPageState();
}

class _NewRequestPageState extends ConsumerState<NewRequestPage> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  MaintenanceCategory _category = MaintenanceCategory.plumbing;
  MaintenancePriority _priority = MaintenancePriority.medium;
  final List<Uint8List> _photos = [];
  String? _leaseId;
  XFile? _video;
  bool _busy = false;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final room = MaintenanceRules.maxPhotos - _photos.length;
    if (room <= 0) return;
    final picked = await ImagePicker()
        .pickMultiImage(maxWidth: 1600, imageQuality: 75, limit: room);
    final bytes = <Uint8List>[];
    for (final x in picked.take(room)) {
      bytes.add(await x.readAsBytes());
    }
    if (mounted) setState(() => _photos.addAll(bytes));
  }

  Future<void> _addVideo() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.videocam),
              title: const Text('Record video'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.video_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final x = await ImagePicker()
        .pickVideo(source: source, maxDuration: const Duration(seconds: 20));
    if (x == null) return;
    final size = await x.length();
    if (!mounted) return;
    if (size > 50 * 1024 * 1024) {
      showMessage(context, 'Video is over 50 MB. Choose a shorter one.',
          error: true);
      return;
    }
    setState(() => _video = x);
  }

  Future<void> _submit(List<Lease> leases) async {
    final me = ref.read(currentUserProvider).valueOrNull;
    if (me == null) return;
    final lease = leases
        .where((l) => l.id == (_leaseId ?? leases.firstOrNull?.id))
        .firstOrNull;
    final err = MaintenanceRules.validateNew(
      title: _title.text,
      description: _desc.text,
      photoCount: _photos.length,
      leaseAllows: lease != null,
    );
    if (err != null) {
      showMessage(context, err, error: true);
      return;
    }
        final ok = await runGuarded(context, (b) => setState(() => _busy = b),
        () async {
      String? videoUrl;
      final video = _video;
      if (video != null) {
        final mov = video.name.toLowerCase().endsWith('.mov');
        final path =
            '${me.uid}/${DateTime.now().millisecondsSinceEpoch}.${mov ? 'mov' : 'mp4'}';
        final bucket = Supabase.instance.client.storage.from('repair-videos');
        await bucket.uploadBinary(path, await video.readAsBytes(),
            fileOptions: FileOptions(
                contentType: mov ? 'video/quicktime' : 'video/mp4'));
        videoUrl = bucket.getPublicUrl(path);
      }
      final draft = MaintenanceRequest(
        id: '',
        leaseId: lease!.id,
        propertyId: lease.propertyId,
        propertyTitle: lease.propertyTitle,
        tenantId: me.uid,
        tenantName: me.displayName,
        landlordId: lease.landlordId,
        category: _category,
        priority: _priority,
        title: _title.text,
        description: _desc.text,
        videoUrl: videoUrl,
      );
      await ref.read(maintenanceRepositoryProvider).create(draft, _photos);
    });
    if (ok && mounted) {
      showMessage(context, 'Request sent to your landlord.');
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final leasesAsync = ref.watch(myLeasesProvider);
    final leases = (leasesAsync.valueOrNull ?? const <Lease>[])
        .where((l) => MaintenanceRules.leaseAllowsRequests(l.status.key))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Report an issue')),
      body: leasesAsync.isLoading
          ? const Center(child: CircularProgressIndicator())
          : leases.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                        'You can report issues once you have an active lease.',
                        textAlign: TextAlign.center),
                  ),
                )
              : ListView(padding: const EdgeInsets.all(20), children: [
                  if (leases.length > 1) ...[
                    DropdownButtonFormField<String>(
                      initialValue: _leaseId ?? leases.first.id,
                      decoration: const InputDecoration(labelText: 'Home'),
                      items: [
                        for (final l in leases)
                          DropdownMenuItem(
                              value: l.id, child: Text(l.propertyTitle)),
                      ],
                      onChanged: (v) => setState(() => _leaseId = v),
                    ),
                    const SizedBox(height: 16),
                  ] else
                    Text(leases.first.propertyTitle,
                        style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    for (final c in MaintenanceCategory.values)
                      ChoiceChip(
                        label: Text(c.label),
                        selected: _category == c,
                        onSelected: (_) => setState(() => _category = c),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  Text('How urgent is it?',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  SegmentedButton<MaintenancePriority>(
                    segments: [
                      for (final p in MaintenancePriority.values)
                        ButtonSegment(value: p, label: Text(p.label)),
                    ],
                    selected: {_priority},
                    onSelectionChanged: (s) =>
                        setState(() => _priority = s.first),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _title,
                    maxLength: MaintenanceRules.maxTitle,
                    decoration: const InputDecoration(labelText: 'Short title'),
                  ),
                  TextField(
                    controller: _desc,
                    maxLines: 4,
                    maxLength: MaintenanceRules.maxText,
                    decoration: const InputDecoration(
                        labelText: 'What is wrong?', alignLabelWithHint: true),
                  ),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (var i = 0; i < _photos.length; i++)
                      Stack(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(_photos[i],
                              width: 88, height: 88, fit: BoxFit.cover),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: InkWell(
                            onTap: () => setState(() => _photos.removeAt(i)),
                            child: const CircleAvatar(
                                radius: 11,
                                backgroundColor: Colors.black54,
                                child: Icon(Icons.close,
                                    size: 14, color: Colors.white)),
                          ),
                        ),
                      ]),
                    if (_photos.length < MaintenanceRules.maxPhotos)
                      OutlinedButton.icon(
                        onPressed: _addPhotos,
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text(
                            'Photos (${_photos.length}/${MaintenanceRules.maxPhotos})'),
                      ),
                  ]),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _addVideo,
                    icon: const Icon(Icons.video_call_outlined),
                    label: Text(_video == null
                        ? 'Add video (max 20 seconds)'
                        : 'Video added. Tap to change'),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : () => _submit(leases),
                    child: _busy
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Send request'),
                  ),
                ]),
    );
  }
}
