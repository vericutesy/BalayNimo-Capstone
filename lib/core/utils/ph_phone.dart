import 'package:flutter/services.dart';

class PhMobileFormatter extends TextInputFormatter {
  const PhMobileFormatter();

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var t = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (!t.startsWith('09')) {
      t = oldValue.text.startsWith('09') ? oldValue.text : '09';
    }
    if (t.length > 11) t = t.substring(0, 11);
    return t == newValue.text
        ? newValue
        : TextEditingValue(
            text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

String? phMobile(String? v) => RegExp(r'^09\d{9}$').hasMatch(v ?? '')
    ? null
    : 'Enter 11 digits starting with 09';