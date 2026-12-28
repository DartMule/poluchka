import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  test('Ориентир учитывает план, не тратит будущий доход и округляет вниз', () {
    final b = Budget()..account('Карта', 500000);
    final today = DateTime(2026, 11, 6, 21);
    expect(b.allowance(today), isNull);
    b.plan('2026-11', 10001, {});
    b.expected(20000, '2026-11-09');
    expect(b.allowance(today), (days: 3, total: 10001, daily: 3333));
    expect(b.allowance(today, cost: 3000)?.daily, 2333);
    expect(b.allowance(DateTime(2026, 11, 9)), isNull);
    expect(b.total, 500000);
  });
}
