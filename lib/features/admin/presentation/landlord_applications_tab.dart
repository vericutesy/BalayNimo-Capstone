import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:balaynimo/features/admin/data/admin_repository.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final landlordApplicationsProvider = StreamProvider.autoDispose((ref) => ref
    .watch(firestoreProvider)
    .collection('landlord_applications')
    .where('status', isEqualTo: 'pending')
    .snapshots()
    .map((s) => s.docs));

class LandlordApplicationsTab extends ConsumerWidget {
  const LandlordApplicationsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref.watch(landlordApplicationsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: SelectableText('$e')),
          data: (docs) => docs.isEmpty
              ? const Center(child: Text('Nothing here yet.'))
              : ListView(padding: const EdgeInsets.all(20), children: [
                  for (final d in docs)
                    Card(
                      child: ListTile(
                        title: Text('${d.data()['name']}'),
                        subtitle: Text(
                            '${d.data()['barangay']}, ${d.data()['city']}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) => _Details(d.id, d.data()))),
                      ),
                    ),
                ]),
        );
  }
}

class _Details extends ConsumerStatefulWidget {
  const _Details(this.uid, this.app);
  final String uid;
  final Map<String, dynamic> app;

  @override
  ConsumerState<_Details> createState() => _DetailsState();
}

class _DetailsState extends ConsumerState<_Details> {
  late final _docs =
      ref.read(adminRepositoryProvider).loadDocuments(widget.uid);
  bool _busy = false;

  Future<void> _decide(bool approve, [String? reason]) async {
    final db = ref.read(firestoreProvider);
    final admin = ref.read(currentUserProvider).valueOrNull;
    if (admin == null) return;
    final result = approve ? 'approved' : 'rejected';
    final batch = db.batch()
      ..update(db.collection('landlord_applications').doc(widget.uid), {
        'status': result,
        if (reason != null) 'reason': reason,
      })
      ..set(db.collection('audit_logs').doc(), {
        'actorId': admin.uid,
        'action': 'landlord_$result',
        'target': 'users/${widget.uid}',
        if (reason != null) 'reason': reason,
        'at': FieldValue.serverTimestamp(),
      })
      ..set(db.collection('notifications').doc(), {
        'userId': widget.uid,
        'type': 'account',
        'title': 'Landlord application $result',
        'body': approve
            ? 'You can now use your account as a landlord.'
            : 'Reason: $reason. You may apply again.',
        'data': <String, String>{},
        'read': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
    if (approve) {
      batch.update(
          db.collection('users').doc(widget.uid), {'role': 'landlord'});
    }
    setState(() => _busy = true);
    try {
      await batch.commit();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _reject() async {
    var typed = '';
    String? picked;
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        final value = picked == 'Other' ? typed.trim() : picked ?? '';
        return AlertDialog(
          title: const Text('Reason for rejection'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: picked,
              decoration: const InputDecoration(labelText: 'Select a reason'),
              items: [
                for (final r in [
                  'Incomplete property address',
                  'Cannot confirm ownership',
                  'Incorrect information',
                  'Other'
                ])
                  DropdownMenuItem(value: r, child: Text(r)),
              ],
              onChanged: (v) => set(() => picked = v),
            ),
            if (picked == 'Other')
              TextField(
                decoration:
                    const InputDecoration(labelText: 'Type the reason'),
                onChanged: (v) => set(() => typed = v),
              ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            TextButton(
                onPressed:
                    value.isEmpty ? null : () => Navigator.pop(ctx, value),
                child: const Text('Reject')),
          ],
        );
      }),
    );
    if (reason != null) await _decide(false, reason);
  }

  Widget _info(String label, Object? value) => ListTile(
      dense: true, title: Text(label), subtitle: Text('${value ?? '-'}'));

  @override
  Widget build(BuildContext context) {
    final a = widget.app;
    final user = (ref.watch(allUsersProvider).valueOrNull ?? [])
        .where((u) => u.uid == widget.uid)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text('${a['name']}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Card(
              child: Column(children: [
                _info('Email', user?.email),
                _info('Phone', user?.phoneNumber),
                _info('Verification', user?.verificationStatus.name),
                _info('Applying as', a['ownership']),
                _info('Property address', a['address']),
                _info('Barangay', a['barangay']),
                _info('City / Municipality', a['city']),
                _info('Rooms or units', a['units']),
              ]),
            ),
            FutureBuilder(
              future: _docs,
              builder: (context, snap) {
                if (snap.hasError) return Text('${snap.error}');
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                return Column(children: [
                  for (final d in snap.data!)
                    Card(
                      child: Column(children: [
                        _info('Document', d.idType ?? d.docType),
                        for (final e in (d.idInfo ?? {}).entries)
                          _info(e.key, e.value),
                        Image.network(d.url,
                            height: 260, fit: BoxFit.contain),
                        const SizedBox(height: 12),
                      ]),
                    ),
                ]);
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: _busy ? null : () => _decide(true),
                child: const Text('Approve')),
            const SizedBox(height: 8),
            OutlinedButton(
                onPressed: _busy ? null : _reject,
                child: const Text('Reject')),
          ]),
        ),
      ),
    );
  }
}