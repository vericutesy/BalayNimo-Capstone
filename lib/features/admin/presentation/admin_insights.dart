import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:balaynimo/features/admin/data/admin_repository.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

typedef _Rows = List<Map<String, dynamic>>;

Stream<_Rows> _rows(Query<Map<String, dynamic>> q) =>
    q.snapshots().map((s) => s.docs.map((d) => d.data()).toList());

final _applications = StreamProvider.autoDispose<_Rows>(
    (ref) => _rows(ref.watch(firestoreProvider).collection('applications')));
final _properties = StreamProvider.autoDispose<_Rows>(
    (ref) => _rows(ref.watch(firestoreProvider).collection('properties')));
final _paid = StreamProvider.autoDispose<_Rows>((ref) => _rows(ref
    .watch(firestoreProvider)
    .collection('payments')
    .where('status', isEqualTo: 'paid')));

class AdminInsights extends ConsumerWidget {
  const AdminInsights({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apps = ref.watch(_applications).valueOrNull ?? [];
    final users = ref.watch(allUsersProvider).valueOrNull ?? [];

    int inStatus(List<String> s) =>
        apps.where((a) => s.contains(a['status'])).length;

    Map<String, int> tally(Iterable<String> keys) {
      final m = <String, int>{};
      for (final k in keys) {
        m[k] = (m[k] ?? 0) + 1;
      }
      final sorted = m.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return Map.fromEntries(sorted.take(5));
    }
    final places = tally((ref.watch(_properties).valueOrNull ?? []).map((p) {
      final a = p['address'] as Map? ?? {};
      return '${a['barangay'] ?? '-'}, ${a['city'] ?? '-'}';
    }));

    final now = DateTime.now();
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i)
    ];
    final pesos = [
      for (final month in months)
        (ref.watch(_paid).valueOrNull ?? []).where((p) {
          final d = (p['paidAt'] as Timestamp?)?.toDate();
          return d != null && d.year == month.year && d.month == month.month;
        }).fold<double>(
            0, (t, p) => t + ((p['amountCentavos'] as num?) ?? 0) / 100)
    ];

    return Wrap(spacing: 10, runSpacing: 10, children: [
      _bars(context, 'Rental funnel', {
        'Applications': apps.length,
        'Approved': inStatus(['approved', 'leased']),
        'Leased': inStatus(['leased']),
      }),
      _bars(context, 'Listings by area', places),
      _bars(context, 'Users by role', {
        'Tenants': users.where((u) => u.role == UserRole.tenant).length,
        'Landlords': users.where((u) => u.role == UserRole.landlord).length,
      }),
      _panel(context, 'Monthly payments', [
        Text('Highest: ₱${NumberFormat('#,##0').format(pesos.reduce(max))}'),
        const SizedBox(height: 12),
        SizedBox(
          height: 120,
          width: double.infinity,
          child: CustomPaint(painter: _Line(pesos)),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (final m in months) Text(DateFormat.MMM().format(m))
        ]),
      ]),
    ]);
  }

  Widget _bars(BuildContext context, String title, Map<String, int> data) {
    final top = data.values.fold(1, max);
    return _panel(context, title, [
      if (data.isEmpty) const Text('No data yet.'),
      for (final e in data.entries) ...[
        Text('${e.key}: ${e.value}'),
        const SizedBox(height: 6),
        LinearProgressIndicator(
            value: e.value / top,
            minHeight: 10,
            borderRadius: BorderRadius.circular(8)),
        const SizedBox(height: 14),
      ],
    ]);
  }

  Widget _panel(BuildContext context, String title, List<Widget> children) =>
      SizedBox(
        width: 360,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              ...children,
            ]),
          ),
        ),
      );
}

class _Line extends CustomPainter {
  _Line(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    final top = values.fold<double>(1, max);
    final path = Path();
    final paint = Paint()
      ..color = const Color(0xFF4F6BED)
      ..strokeWidth = 3;
    for (var i = 0; i < values.length; i++) {
      final point = Offset(size.width * i / (values.length - 1),
          size.height - 6 - (size.height - 12) * values[i] / top);
      i == 0
          ? path.moveTo(point.dx, point.dy)
          : path.lineTo(point.dx, point.dy);
      canvas.drawCircle(point, 4, paint);
    }
    canvas.drawPath(path, paint..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(_Line old) => true;
}
