import 'dart:convert';
import 'budget.dart';

typedef StatementRow = ({
  String date,
  int amount,
  String category,
  String note,
});

List<String> _fields(String line, String separator) {
  final fields = <String>[];
  final field = StringBuffer();
  bool quoted = false, closed = false;
  for (int i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quoted) {
      if (ch != '"') {
        field.write(ch);
      } else if (i + 1 < line.length && line[i + 1] == '"') {
        field.write('"');
        i++;
      } else {
        quoted = false;
        closed = true;
      }
    } else if (ch == separator) {
      fields.add(field.toString().trim());
      field.clear();
      closed = false;
    } else if (ch == '"' && field.isEmpty && !closed) {
      quoted = true;
    } else if (closed || ch == '"') {
      throw const FormatException('Проверьте кавычки');
    } else {
      field.write(ch);
    }
  }
  if (quoted) throw const FormatException('Незакрытые кавычки');
  return [...fields, field.toString().trim()];
}

List<StatementRow> parseStatement(String csv) {
  final lines = const LineSplitter().convert(csv.replaceFirst('\ufeff', ''));
  if (lines.length < 2 || lines.length > 501) {
    throw const FormatException('Нужны заголовок и от 1 до 500 строк');
  }
  final sep = lines.first.contains(';') ? ';' : ',';
  final header = _fields(lines.first.toLowerCase(), sep);
  if (!header.contains('дата') ||
      !header.contains('сумма') ||
      header.toSet().length != header.length ||
      header.any(
        (key) => !const [
          'дата',
          'сумма',
          'категория',
          'описание',
          'валюта',
        ].contains(key),
      )) {
    throw const FormatException(
      'Нужны Дата и Сумма. Допустимы Категория, Описание и Валюта.',
    );
  }
  final rows = <StatementRow>[];
  for (final (i, line) in lines.skip(1).indexed) {
    try {
      final values = _fields(line, sep);
      if (values.length != header.length) {
        throw const FormatException('Проверьте столбцы');
      }
      final d = Map.fromIterables(header, values);
      if (!['RUB', 'RUR', '₽'].contains(d['валюта']?.toUpperCase() ?? 'RUB')) {
        throw const FormatException('Допустимы только рубли');
      }
      final date = d['дата']!.split('.').reversed.join('-');
      parseDate(date);
      final amount = money(d['сумма']!.replaceFirst(RegExp(r'^\+(?=\d)'), ''));
      final category = d['категория'] ?? '';
      final note = d['описание'] ?? '';
      if (amount == 0 ||
          amount.abs() > maxMoney ||
          utf8.encode(category).length > 4000 ||
          utf8.encode(note).length > 4000) {
        throw const FormatException('Проверьте сумму и длину текста');
      }
      rows.add((
        date: date,
        amount: amount,
        category: category.isEmpty ? 'Без категории' : category,
        note: note,
      ));
    } on FormatException catch (e) {
      throw FormatException('Строка ${i + 2}. ${e.message}');
    }
  }
  return rows;
}

// Совпадения не проводим повторно, даже если изменились категория или описание.
List<StatementRow> newRows(
  Budget b,
  String account,
  Iterable<StatementRow> rows,
) {
  final seen = {
    for (final op in b.records('operation'))
      if (op.data['account'] == account &&
          ['expense', 'income'].contains(op.data['type']))
        (
          op.data['date'] as String,
          (op.data['amount'] as int) * (op.data['type'] == 'expense' ? -1 : 1),
        ),
  };
  return rows.where((r) => seen.add((r.date, r.amount))).toList();
}
