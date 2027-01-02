import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, FileOptions;

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/property/domain/entities/property.dart';
import 'package:balaynimo/features/property/presentation/property_providers.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

const _maxFiles = 8;

const _roles = {
  'owner': 'Owner',
  'representative': 'Representative',
  'sublessor': 'Sublessor',
};

const _needed = {
  'owner': 'Title (TCT/CCT) or tax declaration, and latest property tax receipt.',
  'representative':
      'Notarized authorization letter or SPA, and the owner\'s proof.',
  'sublessor': 'Your lease contract and the owner\'s written consent.',
};

const _checks = [
  'Name matches the landlord, or the authorization names them',
  'Address matches the listing',
  'Documents are readable and current',
];

final proofProvider = StreamProvider.autoDispose
    .family<Map<String, dynamic>?, String>((ref, propertyId) => ref
        .watch(firestoreProvider)
        .collection('property_proofs')
        .doc(propertyId)
        .snapshots()
        .map((s) => s.data()));

/// Approved, and the listing address has not changed since.
bool proofApproved(Map<String, dynamic>? d, Property p) =>
    d != null && d['status'] == 'approved' && d['address'] == p.address.oneLine;

class OwnershipProofCard extends ConsumerStatefulWidget {
  const OwnershipProofCard(
      {super.key, required this.property, required this.isAdmin});
  final Property property;
  final bool isAdmin;

  @override
  ConsumerState<OwnershipProofCard> createState() => _State();
}

class _State extends ConsumerState<OwnershipProofCard> {
  String _role = 'owner';
  bool _busy = false;
  final Set<int> _ticked = {};

  /// Chosen but not yet submitted.
  final List<Uint8List> _picked = [];

  DocumentReference<Map<String, dynamic>> get _doc => ref
      .read(firestoreProvider)
      .collection('property_proofs')
      .doc(widget.property.id);

  Future<bool> _run(Future<void> Function() action, String done) async {
    final ok = await runGuarded(context, (b) => setState(() => _busy = b),
        () async {
      try {
        await action();
      } catch (e) {
        throw Failure.from(e);
      }
    });
    if (ok && mounted) showMessage(context, done);
    return ok;
  }

  Future<void> _add(ImageSource source) async {
    final picker = ImagePicker();
    final List<XFile> files;
    if (source == ImageSource.camera) {
      final photo = await picker.pickImage(
          source: source, maxWidth: 2000, imageQuality: 85);
      files = [if (photo != null) photo];
    } else {
      files = await picker.pickMultiImage(maxWidth: 2000, imageQuality: 85);
    }
    final bytes = [for (final f in files) await f.readAsBytes()];
    if (bytes.isEmpty || !mounted) return;
    if (_picked.length + bytes.length > _maxFiles) {
      showMessage(context, 'You can submit up to $_maxFiles photos.',
          error: true);
      return;
    }
    setState(() => _picked.addAll(bytes));
  }

  Future<void> _submit() async {
    final p = widget.property;
    final ok = await _run(() async {
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final paths = <String>[];
      for (var i = 0; i < _picked.length; i++) {
        final path = 'kyc/${p.landlordId}/property_${p.id}_${stamp}_$i.jpg';
        await Supabase.instance.client.storage
            .from('verification-docs')
            .uploadBinary(path, _picked[i],
                fileOptions: const FileOptions(contentType: 'image/jpeg'));
        paths.add(path);
      }
      await _doc.set({
        'landlordId': p.landlordId,
        'role': _role,
        'address': p.address.oneLine,
        'paths': paths,
        'status': 'pending',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }, 'Documents sent for review.');
    if (ok && mounted) setState(_picked.clear);
  }

  Future<void> _approve() => _run(
        () => _doc.update({
          'status': 'approved',
          'rejectReason': FieldValue.delete(),
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        'Proof approved. You can now approve the listing.',
      );

  Future<void> _reject() async {
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reason for rejecting'),
        content: TextField(controller: c, maxLines: 3, autofocus: true),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
            },
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) return;

    final admin = ref.read(currentUserProvider).valueOrNull;
    final listings = ref.read(propertyRepositoryProvider);
    final pending = widget.property.status == PropertyStatus.pendingReview;
    await _run(() async {
      await _doc.update({
        'status': 'rejected',
        'rejectReason': reason,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      // Rejected documents also reject a listing that is waiting for review.
      if (pending && admin != null) {
        await listings.review(
            propertyId: widget.property.id,
            adminUid: admin.uid,
            approve: false,
            reason: 'Property documents: $reason');
      }
    }, pending ? 'Documents and listing rejected.' : 'Documents rejected.');
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(proofProvider(widget.property.id));
    final d = async.valueOrNull;
    final theme = Theme.of(context);
    final changed =
        d != null && d['address'] != widget.property.address.oneLine;
    final status = d == null
        ? 'Not submitted'
        : changed
            ? 'Address changed, upload again'
            : switch (d['status']) {
                'approved' => 'Approved',
                'rejected' => 'Rejected: ${d['rejectReason'] ?? ''}',
                _ => 'Waiting for admin review',
              };
    final paths = List<String>.from((d?['paths'] as List?) ?? const []);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Proof of right to rent', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(async.hasError ? 'Could not load the proof.' : status),
          if (d != null) ...[
            Text('Landlord is: ${_roles[d['role']] ?? '-'}'),
            Text('${paths.length} document(s) submitted'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final path in paths) _ProofImage(key: ValueKey(path), path),
            ]),
          ],
          if (!widget.isAdmin) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'I am the'),
              items: [
                for (final e in _roles.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _role = v ?? _role),
            ),
            const SizedBox(height: 8),
            Text(_needed[_role]!, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _add(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Add from gallery'),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _add(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take photo'),
              ),
            ]),
            if (_picked.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Ready to submit: ${_picked.length}'),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < _picked.length; i++)
                  Stack(children: [
                    Image.memory(_picked[i],
                        width: 90, height: 90, fit: BoxFit.cover),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: _busy
                            ? null
                            : () => setState(() => _picked.removeAt(i)),
                        child: const CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.black87,
                          child: Icon(Icons.close,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ]),
              ]),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _busy ? null : _submit,
                icon: const Icon(Icons.send_outlined),
                label: Text(_busy ? 'Sending...' : 'Submit for review'),
              ),
              if (d != null)
                Text('This replaces the documents you sent before.',
                    style: theme.textTheme.bodySmall),
            ],
          ],
          if (widget.isAdmin &&
              d != null &&
              !changed &&
              d['status'] == 'pending') ...[
            for (var i = 0; i < _checks.length; i++)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _ticked.contains(i),
                title: Text(_checks[i]),
                onChanged: (v) => setState(
                    () => v == true ? _ticked.add(i) : _ticked.remove(i)),
              ),
            Wrap(spacing: 8, children: [
              OutlinedButton(
                onPressed: _busy ? null : _reject,
                child: const Text('Reject documents'),
              ),
              FilledButton(
                onPressed: _busy || _ticked.length < _checks.length
                    ? null
                    : _approve,
                child: const Text('Approve documents'),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _ProofImage extends StatefulWidget {
  const _ProofImage(this.path, {super.key});
  final String path;

  @override
  State<_ProofImage> createState() => _ProofImageState();
}

class _ProofImageState extends State<_ProofImage> {
  late final _bytes = Supabase.instance.client.storage
      .from('verification-docs')
      .download(widget.path);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 90,
      height: 90,
      child: FutureBuilder(
        future: _bytes,
        builder: (context, snap) {
          if (snap.hasError) return const Icon(Icons.broken_image_outlined);
          final bytes = snap.data;
          if (bytes == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return GestureDetector(
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  Dialog(child: InteractiveViewer(child: Image.memory(bytes))),
            ),
            child: Image.memory(bytes, fit: BoxFit.cover),
          );
        },
      ),
    );
  }
}