import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:balaynimo/core/l10n/app_strings.dart';
import 'package:balaynimo/core/utils/validators.dart';
import 'package:balaynimo/core/widgets/ui_helpers.dart';
import 'package:balaynimo/features/profile/profile_repository.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, FileOptions;

class EditProfilePage extends ConsumerWidget {
  const EditProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.editProfile)),
      body: user == null
          ? const Center(child: CircularProgressIndicator())
          : _ProfileForm(user: user),
    );
  }
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm({required this.user});
  final AppUser user;

  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.displayName);
  late final _city = TextEditingController(text: widget.user.city);
  late final _barangay = TextEditingController(text: widget.user.barangay);
  late final _ecName =
      TextEditingController(text: widget.user.emergencyContact.name);
  late final _ecRel =
      TextEditingController(text: widget.user.emergencyContact.relationship);
  late final _phone =
      TextEditingController(text: _local(widget.user.phoneNumber));
  late final _ecPhone =
      TextEditingController(text: _local(widget.user.emergencyContact.phone));

  String _local(String p) => p.replaceFirst('+63', '0');

  String? _phone09(String? v) => RegExp(r'^09\d{9}$').hasMatch(v ?? '')
      ? null
      : 'Enter 11 digits starting with 09';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _city,
      _barangay,
      _ecName,
      _ecRel,
      _ecPhone
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _optionalPhone(String? v) =>
      (v == null || v.isEmpty) ? null : _phone09(v);

  Future<void> _changePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (source == null) return;
    final x = await ImagePicker()
        .pickImage(source: source, maxWidth: 600, imageQuality: 80);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    if (!mounted) return;
    await runGuarded(context, (b) => setState(() => _busy = b), () async {
      final path = '${widget.user.uid}/avatar.jpg';
      final bucket = Supabase.instance.client.storage.from('avatars');
      await bucket.uploadBinary(path, bytes,
          fileOptions:
              const FileOptions(contentType: 'image/jpeg', upsert: true));
      final url = '${bucket.getPublicUrl(path)}'
          '?v=${DateTime.now().millisecondsSinceEpoch}';
      await ref
          .read(firestoreProvider)
          .collection('users')
          .doc(widget.user.uid)
          .update({'photoUrl': url});
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final ok = await runGuarded(context, (b) => setState(() => _busy = b), () {
      return ref.read(profileRepositoryProvider).updateProfile(
            uid: widget.user.uid,
            displayName: _name.text,
            phoneNumber: Validators.normalizePhone(_phone.text),
            city: _city.text,
            barangay: _barangay.text,
            emergencyContact: EmergencyContact(
              name: _ecName.text.trim(),
              relationship: _ecRel.text.trim(),
              phone: _ecPhone.text.trim().isEmpty
                  ? ''
                  : Validators.normalizePhone(_ecPhone.text),
            ),
          );
    });
    if (ok && mounted) {
      showMessage(context, 'Profile updated.');
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: CircleAvatar(
              radius: 48,
              foregroundImage: widget.user.photoUrl == null
                  ? null
                  : NetworkImage(widget.user.photoUrl!),
              child: const Icon(Icons.person, size: 48),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _changePhoto,
            child: const Text('Change photo'),
          ),
          TextFormField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: AppStrings.fullName),
            validator: Validators.required,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
            decoration: const InputDecoration(labelText: AppStrings.phone),
            validator: _phone09,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _city,
            decoration: const InputDecoration(labelText: AppStrings.city),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _barangay,
            decoration: const InputDecoration(labelText: AppStrings.barangay),
          ),
          const SizedBox(height: 28),
          Text(AppStrings.emergencyContact, style: title),
          const SizedBox(height: 12),
          TextFormField(
            controller: _ecName,
            decoration:
                const InputDecoration(labelText: AppStrings.contactName),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _ecRel,
            decoration:
                const InputDecoration(labelText: AppStrings.relationship),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _ecPhone,
            keyboardType: TextInputType.phone,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(11),
            ],
            decoration: const InputDecoration(labelText: AppStrings.phone),
            validator: _optionalPhone,
          ),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text(AppStrings.save),
          ),
        ],
      ),
    );
  }
}
