import 'package:flutter/services.dart';

class KzPhoneFormatter extends TextInputFormatter {
  static String digitsOf(String text) {
    var d = text.replaceAll(RegExp(r'\D'), '');
    final pasted =
        text.trimLeft().startsWith('+') || text.trimLeft().startsWith('8');
    if (pasted && d.length >= 11) d = d.substring(1);
    return d.length > 10 ? d.substring(0, 10) : d;
  }

  static String format(String d) {
    String part(int a, int b) =>
        d.length > a ? d.substring(a, d.length < b ? d.length : b) : '';
    final p = [part(0, 3), part(3, 6), part(6, 8), part(8, 10)];
    var out = '';
    if (p[0].isNotEmpty) out += '(${p[0]}';
    if (p[0].length == 3) out += ')';
    if (p[1].isNotEmpty) out += ' ${p[1]}';
    if (p[2].isNotEmpty) out += '-${p[2]}';
    if (p[3].isNotEmpty) out += '-${p[3]}';
    return out;
  }

  static String pretty(String e164) {
    final d = e164.replaceAll(RegExp(r'\D'), '');
    final local = d.length >= 11 ? d.substring(1) : d;
    return '+7 ${format(local)}';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final oldDigits = digitsOf(oldValue.text);
    if (oldDigits.length == 10 &&
        newValue.text.length > oldValue.text.length &&
        !newValue.text.startsWith('+')) {
      return oldValue;
    }
    var d = digitsOf(newValue.text);
    if (newValue.text.length < oldValue.text.length &&
        d.length == oldDigits.length &&
        d.isNotEmpty) {
      d = d.substring(0, d.length - 1);
    }
    final f = format(d);
    return TextEditingValue(
      text: f,
      selection: TextSelection.collapsed(offset: f.length),
    );
  }
}
