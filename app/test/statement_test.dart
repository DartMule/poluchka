import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/statement.dart';

void main() {
  test('CSV с кавычками, копейками, совпадениями и разными счетами', () {
    final rows = parseStatement(
      '\ufeffДата;Описание;Сумма\r\n15.11.2026;"Кофе; ""А""";-12,50\n2026-11-15;Аванс;+100\n15.11.2026;Ещё;-12,50',
    );
    expect(rows.first.note, 'Кофе; "А"');
    expect(rows.first.amount, -1250);
    final b = Budget();
    final a = b.account('А', 0);
    b.operation('expense', a, 1250, '2026-11-15', category: 'Кофе');
    expect(newRows(b, a, rows).single.amount, 10000);
    expect(newRows(b, b.account('Б', 0), rows), hasLength(2));
  });
  test('Неверные выписки отклоняются целиком', () {
    for (final row in [
      '2026-02-29,100,RUB',
      '2026-01-01,100,USD',
      '2026-01-01,0,RUB',
      '2026-01-01,"100,RUB',
    ]) {
      expect(
        () => parseStatement('Дата,Сумма,Валюта\n$row'),
        throwsFormatException,
      );
    }
  });
}
