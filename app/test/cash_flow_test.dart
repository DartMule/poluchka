import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:poluchka_app/cash_flow_panel.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  test('Задержка и отпуск меняют только прогноз', () {
    final b = Budget()
      ..account('Карта', 1000)
      ..plan('2026-11', 0, {})
      ..expected(2000, '2026-11-02');
    final start = DateTime(2026, 11);
    final forecast = b.cashForecast(
      start,
      DateTime(2026, 11, 5),
      delayDays: 3,
      extraCost: 1500,
    );
    expect(forecast.days.first.balance, -500);
    expect(forecast.days.last.incoming, 2000);
    expect(b.total, 1000);
    expect(b.nextIncome(start), DateTime(2026, 11, 2));
  });
  testWidgets('календарь показывает дату нехватки и раскрывает дни', (
    tester,
  ) async {
    final b = Budget();
    b.account('Карта', 1000);
    b.plan('2026-11', 0, {});
    b.payment('Квартира', 2000, '2026-11-05', monthly: false);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: CashFlowPanel(budget: b, today: DateTime(2026, 11, 1)),
          ),
        ),
      ),
    );
    expect(
      find.textContaining('Первый кассовый разрыв 5 ноября'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Показать дни прогноза'));
    await tester.tap(find.text('Показать дни прогноза'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('cash-day:2026-11-05')),
        matching: find.text('−10 ₽'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), null);
  });

  test('положительный итог месяца скрывает кассовый разрыв до дохода', () {
    final b = Budget();
    b.account('Карта', 1000);
    b.plan('2026-11', 0, {});
    b.payment('Квартира', 2000, '2026-11-05', monthly: false);
    b.expected(10000, '2026-11-20');
    final f = b.cashForecast(DateTime(2026, 11, 1), DateTime(2026, 11, 30));
    expect(f.firstGap!.date, '2026-11-05');
    expect(f.firstGap!.available, -1000);
    expect(f.days.last.balance, 9000);
    expect(b.total, 1000);
  });
  test(
    'частичные поступления, задержка, порядок одного дня и оплата резерва',
    () {
      final b = Budget(),
          account = b.account('Карта', 1000),
          goal = b.goal('Связь', 1000);
      b.contribute(goal, 1000, '2026-11-01');
      b.plan('2026-11', 0, {});
      b.payment('Связь', 1000, '2026-11-02', monthly: false, goal: goal);
      final id = b.expected(2000, '2026-11-02');
      b.operation('income', account, 500, '2026-11-01', expected: id);
      var f = b.cashForecast(DateTime(2026, 11, 2), DateTime(2026, 11, 3));
      expect(f.days.first.balance, 2000);
      expect(f.days.first.available, 2000);
      expect(f.firstGap, null);
      b.pay(
        b.duePayments(DateTime(2026, 11, 2)).single,
        account,
        1000,
        '2026-11-02',
      );
      f = b.cashForecast(DateTime(2026, 11, 2), DateTime(2026, 11, 3));
      expect(f.days.first.balance, 2000);
      b.expected(2000, '2026-11-01', id: id);
      f = b.cashForecast(DateTime(2026, 11, 2), DateTime(2026, 11, 3));
      expect(f.days.first.balance, 500);
      expect(f.problems.single, contains('Задержано'));
    },
  );
  test('ранние отпускные, ежедневный план и отсутствующий следующий месяц', () {
    final b = Budget(), source = b.incomeSource('Работа');
    b.account('Карта', 0);
    b.plan('2026-12', 3100, {});
    b.incomeAbsence(
      source,
      'vacation',
      '2027-01-01',
      '2027-01-05',
      benefit: const AbsenceBenefit(
        date: '2026-12-30',
        amount: 10000,
        confirmed: true,
      ),
    );
    final f = b.cashForecast(DateTime(2026, 12, 30), DateTime(2027, 1, 2));
    expect(f.days[0].balance, 8450);
    expect(f.days[1].balance, 6900);
    expect(f.days[2].balance, null);
    expect(f.problems, contains('Нет месячного плана на 2027-01'));
    expect(f.days[0].reasons.join(), contains('2027-01-01 — 2027-01-05'));
  });
}
