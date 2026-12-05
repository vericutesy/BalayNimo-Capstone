import 'package:intl/intl.dart';

class Money {
  const Money._();

  /// Formats integer centavos as pesos, e.g. 1250000 -> "₱12,500".
  static String peso(int centavos) {
    final whole = centavos % 100 == 0;
    return NumberFormat.currency(
      locale: 'en_PH',
      symbol: '₱',
      decimalDigits: whole ? 0 : 2,
    ).format(centavos / 100);
  }

  /// Parses a user-typed peso amount ("12,500" or "12500.50") to centavos.
  /// Returns null when the text is not a valid non-negative amount.
  static int? parsePesos(String? text) {
    if (text == null) return null;
    final cleaned = text.replaceAll(RegExp(r'[,\s₱]'), '');
    final v = double.tryParse(cleaned);
    if (v == null || v < 0 || v.isNaN || v.isInfinite) return null;
    return (v * 100).round();
  }
}

class Dates {
  const Dates._();
  static String short(DateTime d) => DateFormat.yMMMd().format(d);
}
