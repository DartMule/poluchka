import 'package:flutter/services.dart';

final _spaces = RegExp(r'[ \u00a0\u202f]');
final _groups = RegExp(r'(\d)(?=(\d{3})+$)');

String moneyInputText(String source) {
  if (source.length > 32) return source;
  final text = source
      .trim()
      .replaceFirst(RegExp(r'\s*₽$'), '')
      .replaceFirst('−', '-')
      .replaceAll('.', ',')
      .replaceAll(_spaces, '');
  if (!RegExp(r'^-?\d*(,\d*)?$').hasMatch(text)) return source;
  final parts = text.split(',');
  if (parts.length == 2 && (parts.first == '' || parts.first == '-')) {
    parts[0] += '0';
  }
  parts[0] = parts.first.replaceAllMapped(_groups, (m) => '${m[1]} ');
  return parts.join(',');
}

class MoneyInputFormatter extends TextInputFormatter {
  const MoneyInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed || newValue.text.length > 32) {
      return newValue;
    }
    final raw = newValue.text;
    // Не объединяем несколько чисел при вставке из буфера.
    final selected = oldValue.selection.end - oldValue.selection.start;
    final inserted = raw.length - oldValue.text.length + selected;
    if ((inserted > 1 || moneyInputText(oldValue.text) != oldValue.text) &&
        _spaces.hasMatch(raw.trim().replaceFirst(RegExp(r'\s*₽$'), '')) &&
        !RegExp(
          r'^[-−]?\d{1,3}([ \u00a0\u202f]\d{3})+([.,]\d*)?\s*₽?$',
        ).hasMatch(raw.trim())) {
      return newValue;
    }
    final text = moneyInputText(raw);
    if (text == raw) return newValue;
    int offset(int end) {
      if (end < 0) return text.length;
      final prefix = raw.substring(0, end).replaceAll(_spaces, '');
      var count = prefix.length;
      if (RegExp(r'^[-−]?[.,]').hasMatch(prefix)) count++;
      var pos = 0;
      while (pos < text.length && count > 0) {
        if (text[pos++] != ' ') count--;
      }
      return pos;
    }

    return TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: offset(newValue.selection.baseOffset),
        extentOffset: offset(newValue.selection.extentOffset),
      ),
    );
  }
}
