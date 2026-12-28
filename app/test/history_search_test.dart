import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/budget_views.dart';

void main() {
  test('Поиск по дате, категории, заметке и точной сумме', () {
    final b = Budget();
    final op = b.record(
      b.operation(
        'expense',
        b.account('Счёт', 200000),
        123456,
        '2026-03-15',
        category: 'Кафе',
        note: 'Обед',
      ),
    );
    for (final q in ['15.03', '2026-03', 'кафе', 'ОБЕД', '1 234,56']) {
      expect(matchesHistory(op, q), isTrue);
    }
    expect(matchesHistory(op, '1234,57'), isFalse);
  });
}
