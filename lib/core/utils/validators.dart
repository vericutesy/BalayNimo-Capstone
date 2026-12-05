import 'package:balaynimo/core/l10n/app_strings.dart';

class Validators {
  const Validators._();

  static String? required(String? v) =>
      (v == null || v.trim().isEmpty) ? AppStrings.required : null;

  static String? email(String? v) {
    if (v == null || v.trim().isEmpty) return AppStrings.required;
    final ok = RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$').hasMatch(v.trim());
    return ok ? null : AppStrings.invalidEmail;
  }

  /// Accepts 09XXXXXXXXX, +639XXXXXXXXX or 639XXXXXXXXX.
  static String? phPhone(String? v) {
    if (v == null || v.trim().isEmpty) return AppStrings.required;
    final cleaned = v.replaceAll(RegExp(r'[\s-]'), '');
    return RegExp(r'^(09|\+639|639)\d{9}$').hasMatch(cleaned)
        ? null
        : AppStrings.invalidPhone;
  }

  static String? password(String? v) {
    if (v == null || v.isEmpty) return AppStrings.required;
    final ok = v.length >= 8 &&
        RegExp(r'[A-Za-z]').hasMatch(v) &&
        RegExp(r'\d').hasMatch(v);
    return ok ? null : AppStrings.passwordShort;
  }

  static String? Function(String?) matches(String Function() other) =>
      (v) => v == other() ? null : AppStrings.passwordMismatch;

  /// Normalizes to +63 format for storage.
  static String normalizePhone(String v) {
    final c = v.replaceAll(RegExp(r'[\s-]'), '');
    if (c.startsWith('+63')) return c;
    if (c.startsWith('63')) return '+$c';
    return '+63${c.substring(1)}';
  }
}
