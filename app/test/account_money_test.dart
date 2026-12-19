import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/money_input.dart';

void main() {
  test('Вклады не скрывают дефицит и не увеличивают доступный остаток', () {
    final b = Budget();
    final card = b.account('Карта', 10000);
    final cash = b.account('Кошелёк', 2000, cash: true);
    final deposit = b.account('Банк', 50000, type: AccountType.deposit);
    b.account('Накопления', 30000, type: AccountType.savings);
    final now = DateTime(2026, 11, 1);
    b.expected(10000, '2026-11-15');
    b.plan('2026-11', 12000, {});
    expect(b.spendingCapacity(now).available, 12000);
    b.operation('transfer', card, 5000, dateKey(now), to: deposit);
    expect(b.total, 92000);
    expect(b.savingsTotal, 85000);
    expect(b.everydayTotal, 7000);
    expect(b.spendingCapacity(now).available, 2625);
    expect(b.expenses('2026-11'), 0);
    expect(b.income('2026-11'), 0);
    expect(
      () => b.operation('expense', deposit, 20, dateKey(now), category: 'Еда'),
      throwsFormatException,
    );
    b.plan('2026-11', 0, {});
    b.payment('Связь', 8000, '2026-11-02', monthly: false);
    expect(
      b.cashForecast(now, DateTime(2026, 11, 10)).firstGap!.available,
      -1000,
    );
    b.operation('transfer', deposit, 2000, dateKey(now), to: cash);
    expect(b.copy().everydayTotal, 9000);
    expect(b.copy().record(cash).accountType, AccountType.cash);
    expect(b.copy().record(deposit).accountType, AccountType.deposit);
  });
  test('Смена типа сохраняет историю и остаток', () {
    final b = Budget();
    final id = b.account('Банк', 5000);
    final op = b.operation('expense', id, 500, '2026-11-02', category: 'Еда');
    b.changeAccountType(id, AccountType.savings);
    b.editOperation(op, note: 'Обед');
    expect(b.everydayTotal, 0);
    expect(b.savingsTotal, 4500);
    b.changeAccountType(id, AccountType.account);
    expect(b.record(id).data.containsKey('savingType'), false);
    expect(b.everydayTotal, 4500);
    expect(b.expenses('2026-11'), 500);
  });
  test('Суммы с копейками, вставка, позиция курсора и ошибочные значения', () {
    const formatter = MoneyInputFormatter();
    TextEditingValue format(String s, int end) => formatter.formatEditUpdate(
      TextEditingValue.empty,
      TextEditingValue(
        text: s,
        selection: TextSelection.collapsed(offset: end),
      ),
    );
    expect(format('12345.60', 3).selection.baseOffset, 4);
    expect(format('12345.60', 8).text, '12 345,60');
    expect(format(',5', 2).text, '0,5');
    expect(format('12\u202f345,67 ₽', 10).text, '12 345,67');
    expect(() => percentage('10 ₽'), throwsFormatException);
    expect(percentage('10,50'), 1050);
    expect(money('−12\u00a0345,67 ₽'), -1234567);
    for (final invalid in ['1.001', '1 20', '12,3,4', '99 ₽ 1']) {
      expect(
        () => money(format(invalid, invalid.length).text),
        throwsFormatException,
      );
    }
  });
}
