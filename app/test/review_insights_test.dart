import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/review_insights.dart';

void main() {
  test('Копи сравнивает одинаковое число дней и учитывает темп взносов', () {
    final b = Budget();
    final card = b.account('Карта', 500000);
    b.operation('expense', card, 500, '2026-10-01', category: 'Кофе');
    b.operation('expense', card, 900, '2026-10-20', category: 'Кофе');
    b.contribute(b.goal('Отпуск', 2000), 1000, '2026-11-02');
    final notes = reviewInsights(b, DateTime(2026, 11, 5));
    expect(notes.first, contains('5 ₽ ниже'));
    expect(notes.last, contains('90 дн.'));
  });
}
