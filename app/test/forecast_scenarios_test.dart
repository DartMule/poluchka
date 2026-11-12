import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:poluchka_app/cash_flow_panel.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  testWidgets(
    'сценарии видны в UI, неподтверждённая премия объясняет зависимость покупки',
    (tester) async {
      final b = Budget(), source = b.incomeSource('Работа');
      b.account('Карта', 1000);
      b.plan('2026-11', 0, {});
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'quarterly',
          from: '2026-10-01',
          amount: 5000,
          payments: const {1: 10000},
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'quarterly', '2026-11'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CashFlowPanel(
                budget: b,
                today: DateTime(2026, 11, 1),
                purchaseCost: 500,
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('bonus-dependency')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('cash-scenario')));
      await tester.tap(find.byKey(const Key('cash-scenario')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Со всеми ожидаемыми премиями').last);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('50,00 ₽ · Квартальная премия · оценка'),
        findsOneWidget,
      );
      expect(b.total, 1000);
      expect(tester.takeException(), null);
    },
  );

  test(
    'сценарии премий отличаются только остатками ожиданий и не меняют бюджет',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа'),
          account = b.account('Карта', 1000);
      b.plan('2026-12', 0, {});
      b.plan('2027-01', 0, {});
      b.payment('Платёж', 2000, '2027-01-02', monthly: false);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'quarterly',
          from: '2026-10-01',
          amount: 5000,
          offset: 1,
          payments: const {1: 10000},
        ),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'annual',
          from: '2026-01-01',
          amount: 1000,
          offset: 1,
          payments: const {1: 10000},
          confirmed: true,
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'quarterly', '2026-12'));
      b.applyIncomePreview(b.incomePreview(source, 'annual', '2026-12'));
      final annual = b.expectations
          .firstWhere((e) => e.data['target'] == 'annual')
          .entity;
      b.operation('income', account, 500, '2026-12-31', expected: annual);
      final before = b.toJson().toString();
      CashForecast forecast(String scenario) => b.cashForecast(
        DateTime(2026, 12, 31),
        DateTime(2027, 1, 3),
        scenario: scenario,
        purchaseCost: 500,
      );
      expect(forecast('none').days.last.balance, -1000);
      expect(forecast('confirmed').days.last.balance, -500);
      expect(forecast('all').days.last.balance, 4500);
      expect(forecast('none').firstGap!.date, '2027-01-02');
      expect(forecast('all').firstGap, null);
      expect(b.toJson().toString(), before);
      expect(b.total, 1500);
      final quarter = b.expectations
          .firstWhere((e) => e.data['target'] == 'quarterly')
          .entity;
      b.expected(2000, '2027-01-03', id: quarter, closed: true);
      expect(
        forecast('all').days.last.balance,
        forecast('confirmed').days.last.balance,
      );
      b.expected(2000, '2026-12-30', id: quarter, closed: false);
      expect(forecast('all').problems.join(), contains('Задержано'));
      expect(forecast('all').days.last.balance, -500);
    },
  );
  test('без премий сценарии равны, покупка не вычитается дважды из плана', () {
    final b = Budget();
    b.account('Карта', 10000);
    b.plan('2026-11', 3000, {});
    for (final key in forecastScenarios.keys) {
      expect(
        b
            .cashForecast(
              DateTime(2026, 11, 29),
              DateTime(2026, 11, 30),
              scenario: key,
              purchaseCost: 1000,
            )
            .days
            .last
            .balance,
        7000,
      );
    }
    expect(b.total, 10000);
    expect(b.remaining('2026-11'), 3000);
  });
}
