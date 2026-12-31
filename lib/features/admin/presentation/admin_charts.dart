import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:balaynimo/features/admin/data/admin_repository.dart';
import 'package:balaynimo/features/admin/presentation/admin_insights.dart';
import 'package:balaynimo/features/moderation/domain/moderation.dart';
import 'package:balaynimo/shared/domain/app_user.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final _recentLogs = StreamProvider.autoDispose<List<Map<String, dynamic>>>(
    (ref) => ref
        .watch(firestoreProvider)
        .collection('audit_logs')
        .orderBy('at', descending: true)
        .limit(6)
        .snapshots()
        .map((s) => s.docs.map((d) => d.data()).toList()));

class AdminCharts extends ConsumerWidget {
  const AdminCharts(this.stats, {super.key});
  final SystemStats stats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = (ref.watch(allUsersProvider).valueOrNull ?? [])
        .where((u) => u.role != UserRole.admin);
    int count(VerificationStatus s) =>
        users.where((u) => u.verificationStatus == s).length;

    final status = [
      ('Verified', count(VerificationStatus.verified), const Color(0xFF4F6BED)),
      ('Pending', count(VerificationStatus.pending), const Color(0xFF6EC1F5)),
      ('Rejected', count(VerificationStatus.rejected), const Color(0xFFE75AAE)),
      (
        'Not verified',
        count(VerificationStatus.unverified),
        const Color(0xFF8B6CEF)
      ),
    ];
    final activity = [
      ('Active listings', stats.activeListings),
      ('Pending listings', stats.pendingListings),
      ('Active leases', stats.activeLeases),
      ('Open reports', stats.openReports),
    ];
    final top = activity.map((a) => a.$2).fold(1, max);

    final today = DateUtils.dateOnly(DateTime.now());
    final week = [
      for (var i = 6; i >= 0; i--)
        DateTime(today.year, today.month, today.day - i)
    ];
    final joined = [
      for (final d in week)
        users
            .where((u) =>
                u.createdAt != null && DateUtils.isSameDay(u.createdAt, d))
            .length
    ];
    final most = joined.fold(1, max);
    final newest = users.toList()
      ..sort((a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    final names = {for (final u in users) 'users/${u.uid}': u.displayName};
    final logs = ref.watch(_recentLogs).valueOrNull ?? [];

    return Wrap(spacing: 10, runSpacing: 10, children: [
      _panel(context, 'Users by status', [
        SizedBox(
          height: 160,
          child: Center(
            child: CustomPaint(
              size: const Size(150, 150),
              painter: _Donut([for (final s in status) (s.$2, s.$3)]),
            ),
          ),
        ),
        for (final s in status)
          Row(children: [
            Icon(Icons.circle, size: 12, color: s.$3),
            const SizedBox(width: 8),
            Expanded(child: Text(s.$1)),
            Text('${s.$2}'),
          ]),
      ]),
      _panel(context, 'Activity', [
        for (final a in activity) ...[
          Text('${a.$1}: ${a.$2}'),
          const SizedBox(height: 6),
          LinearProgressIndicator(
              value: a.$2 / top,
              minHeight: 10,
              borderRadius: BorderRadius.circular(8)),
          const SizedBox(height: 16),
        ],
      ]),
      _panel(context, 'New users (last 7 days)', [
        SizedBox(
          height: 160,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child:
                    Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text('${joined[i]}'),
                  Container(
                    height: 4 + 110 * joined[i] / most,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4F6BED),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  Text(DateFormat.E().format(week[i])),
                ]),
              ),
          ]),
        ),
      ]),
      _panel(context, 'Newest users', [
        for (final u in newest.take(5))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(u.displayName),
            subtitle: Text('${u.role.name} · ${u.verificationStatus.name}'),
          ),
      ]),
      _panel(context, 'Recent admin activity', [
        if (logs.isEmpty) const Text('No activity yet.'),
        for (final m in logs)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${m['action']}'.replaceAll('_', ' ')),
            subtitle: Text([
              if (names[m['target']] != null) names[m['target']]!,
              if (m['at'] != null)
                DateFormat.MMMd()
                    .add_jm()
                    .format((m['at'] as Timestamp).toDate()),
            ].join(' · ')),
          ),
      ]),
      const AdminInsights(),
    ]);
  }

    Widget _panel(BuildContext context, String title, List<Widget> children) =>
      SizedBox(
        width: 360,
        height: 330,
        child: Card(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 16),
                  ...children,
                ]),
          ),
        ),
      );
}

class _Donut extends CustomPainter {
  _Donut(this.parts);
  final List<(int, Color)> parts;

  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold(0, (t, p) => t + p.$1);
    var start = -pi / 2;
    for (final p in parts) {
      final sweep = total == 0 ? 0.0 : p.$1 / total * 2 * pi;
      canvas.drawArc(
          (Offset.zero & size).deflate(14),
          start,
          sweep,
          false,
          Paint()
            ..color = p.$2
            ..style = PaintingStyle.stroke
            ..strokeWidth = 28);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_Donut old) => true;
}
