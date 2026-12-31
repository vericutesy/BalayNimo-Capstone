import 'package:flutter/material.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/shared/domain/app_user.dart';

void showMessage(BuildContext context, String message, {bool error = false}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? scheme.error : null,
    ));
}

/// Runs [action], toggling loading via [setBusy], and reports failures.
Future<bool> runGuarded(
  BuildContext context,
  void Function(bool) setBusy,
  Future<void> Function() action,
) async {
  setBusy(true);
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) {
      showMessage(context, Failure.from(e).message, error: true);
    }
    return false;
  } finally {
    setBusy(false);
  }
}

class VerificationChip extends StatelessWidget {
  const VerificationChip(this.status, {super.key});
  final VerificationStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      VerificationStatus.verified => ('Verified', Icons.verified, Colors.green),
      VerificationStatus.pending => (
          'Under review',
          Icons.hourglass_top,
          Colors.orange
        ),
      VerificationStatus.rejected => (
          'Rejected',
          Icons.error_outline,
          Colors.red
        ),
      VerificationStatus.unverified => (
          'Not verified',
          Icons.shield_outlined,
          Colors.grey
        ),
    };
    return Chip(
      avatar: Icon(icon, size: 18, color: color),
      label: Text(label),
      visualDensity: VisualDensity.compact,
    );
  }
}

Future<bool> confirmLogout(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Log out?'),
      content: const Text('Are you sure you want to log out?'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel')),
        FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out')),
      ],
    ),
  );
  return ok ?? false;
}
