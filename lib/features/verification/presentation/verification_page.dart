import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/verification/data/verification_repository.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

String _label(KycDocType t) => switch (t) {
      KycDocType.governmentId => 'Government-issued ID (Front)',
      KycDocType.governmentIdBack => 'Government-issued ID (Back)',
      KycDocType.selfie => AppStrings.selfie,
      KycDocType.ownershipProof => AppStrings.ownershipProof,
    };

class VerificationPage extends ConsumerStatefulWidget {
  const VerificationPage({super.key});

  @override
  ConsumerState<VerificationPage> createState() => _VerificationPageState();
}

class _VerificationPageState extends ConsumerState<VerificationPage> {
  final _picker = ImagePicker();
  final Map<KycDocType, Uint8List> _files = {};
  bool _busy = false;

  String? _idType;
  static const _idTypes = [
    'Philippine National ID (PhilSys)',
    'Passport',
    "Driver's License",
    'UMID',
    'PRC ID',
    "Voter's ID",
    'Postal ID',
  ];

  Future<void> _pick(KycDocType type, ImageSource source) async {
    final x = await _picker.pickImage(
      source: type == KycDocType.selfie ? ImageSource.camera : source,
      maxWidth: 1600,
      imageQuality: 80,
      preferredCameraDevice:
          type == KycDocType.selfie ? CameraDevice.front : CameraDevice.rear,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (mounted) setState(() => _files[type] = bytes);
  }

  void _chooseSource(KycDocType type) {
    if (type == KycDocType.selfie) {
      _pick(type, ImageSource.camera);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: const Text('Take a photo'),
            onTap: () {
              Navigator.pop(ctx);
              _pick(type, ImageSource.camera);
            },
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Choose from gallery'),
            onTap: () {
              Navigator.pop(ctx);
              _pick(type, ImageSource.gallery);
            },
          ),
        ]),
      ),
    );
  }

  Future<void> _submit(AppUser user) async {
    final ok = await runGuarded(context, (b) => setState(() => _busy = b), () {
      return ref
          .read(verificationRepositoryProvider)
          .submit(uid: user.uid, idType: _idType!, files: Map.of(_files));
    });
    if (ok && mounted) {
      showMessage(context, 'Submitted. An admin will review your documents.');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final required = requiredDocsFor(user.role);
    final canEdit = user.verificationStatus == VerificationStatus.unverified ||
        user.verificationStatus == VerificationStatus.rejected;
    final ready = _idType != null && required.every(_files.containsKey);

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.verification)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            VerificationChip(user.verificationStatus),
          ]),
          if (user.verificationStatus == VerificationStatus.rejected &&
              user.verificationRejectReason != null) ...[
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text('Reason: ${user.verificationRejectReason}'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            user.role == UserRole.landlord
                ? 'Landlords must verify before publishing listings. Upload clear, readable photos.'
                : 'Verify your identity to apply for rentals. Upload clear, readable photos.',
          ),
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('Before you upload'),
              subtitle: Text(
                  'Your ID must be clear and readable. Avoid glare and blur, and make sure all four corners are visible.'),
            ),
          ),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: _idType,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Type of valid ID'),
            items: [
              for (final t in _idTypes)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged:
                canEdit && !_busy ? (v) => setState(() => _idType = v) : null,
          ),
          const SizedBox(height: 14),
          for (final type in required) ...[
            _DocTile(
              label: _label(type),
              bytes: _files[type],
              enabled: canEdit && !_busy,
              onTap: () => _chooseSource(type),
            ),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 8),
          if (canEdit)
            FilledButton(
              onPressed: (ready && !_busy) ? () => _submit(user) : null,
              child: _busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                  : const Text(AppStrings.submitForReview),
            ),
        ],
      ),
    );
  }
}

class _DocTile extends StatelessWidget {
  const _DocTile({
    required this.label,
    required this.bytes,
    required this.enabled,
    required this.onTap,
  });
  final String label;
  final Uint8List? bytes;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: enabled ? onTap : null,
      child: Container(
        height: 160,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
          color: scheme.surfaceContainerHighest.withAlpha(60),
        ),
        clipBehavior: Clip.antiAlias,
        child: bytes != null
            ? Stack(fit: StackFit.expand, children: [
                Image.memory(bytes!, fit: BoxFit.cover),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: Colors.black54,
                    padding: const EdgeInsets.all(8),
                    child: Text(label,
                        style: const TextStyle(color: Colors.white)),
                  ),
                ),
              ])
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.add_a_photo_outlined,
                      size: 32, color: scheme.primary),
                  const SizedBox(height: 8),
                  Text(label),
                ],
              ),
      ),
    );
  }
}
