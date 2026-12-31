import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

class LandlordApplyPage extends ConsumerStatefulWidget {
  const LandlordApplyPage({super.key});

  @override
  ConsumerState<LandlordApplyPage> createState() => _State();
}

class _State extends ConsumerState<LandlordApplyPage> {
  static const _labels = [
    'Property address',
    'Barangay',
    'City / Municipality',
    'Number of rooms or units',
  ];
  final _form = GlobalKey<FormState>();
  final _fields = List.generate(4, (_) => TextEditingController());
  String _type = 'Owner';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _fields) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit(String uid, String name) async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(firestoreProvider)
          .collection('landlord_applications')
          .doc(uid)
          .set({
        'name': name,
        'ownership': _type,
        'address': _fields[0].text.trim(),
        'barangay': _fields[1].text.trim(),
        'city': _fields[2].text.trim(),
        'units': int.parse(_fields[3].text),
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not submit: $e')));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _message(String text) => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center)));

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Apply as Landlord')),
      body: user == null
          ? const Center(child: CircularProgressIndicator())
          : !user.isVerified
                            ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _message('Verify your identity first, then apply.'),
                    TextButton.icon(
                      icon: const Icon(Icons.verified_user_outlined),
                      label: const Text('Go to Identity Verification'),
                      onPressed: () => context.push('/verification'),
                    ),
                  ]),
                )
              : StreamBuilder(
                  stream: ref
                      .read(firestoreProvider)
                      .collection('landlord_applications')
                      .doc(user.uid)
                      .snapshots(),
                  builder: (context, snap) {
                    final status = snap.data?.data()?['status'];
                    if (status == 'pending') {
                      return _message('Your application is under review.');
                    }
                    if (status == 'approved') {
                      return _message('You are approved as a landlord.');
                    }
                    return Form(
                      key: _form,
                      child: ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          if (status == 'rejected')
                            const Text(
                                'Your last application was rejected. You may apply again.'),
                          DropdownButtonFormField<String>(
                            initialValue: _type,
                            decoration:
                                const InputDecoration(labelText: 'I am the'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'Owner', child: Text('Owner')),
                              DropdownMenuItem(
                                  value: 'Authorized representative',
                                  child: Text('Authorized representative')),
                            ],
                            onChanged: (v) => _type = v ?? 'Owner',
                          ),
                          for (var i = 0; i < 4; i++) ...[
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _fields[i],
                              keyboardType:
                                  i == 3 ? TextInputType.number : null,
                              decoration:
                                  InputDecoration(labelText: _labels[i]),
                              validator: (v) {
                                if ((v ?? '').trim().isEmpty) {
                                  return 'Required';
                                }
                                if (i == 3 && (int.tryParse(v!) ?? 0) < 1) {
                                  return 'Enter a number';
                                }
                                return null;
                              },
                            ),
                          ],
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: _busy
                                ? null
                                : () => _submit(user.uid, user.displayName),
                            child: const Text('Submit application'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}