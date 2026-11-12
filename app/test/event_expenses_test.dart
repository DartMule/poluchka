import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:poluchka_app/event_expenses_panel.dart';
import 'income_panel_test.dart' show MemoryRepository;
import 'package:poluchka_app/budget.dart';

void main() {
  testWidgets(
    'расход и компенсация события задаются в интерфейсе без реальных операций',
    (tester) async {
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      final source = repo.budget.incomeSource('Работа');
      repo.budget.incomeAbsence(source, 'sick', '2026-11-01', '2026-11-03');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: repo,
                builder: (_, _) => EventExpensesPanel(repository: repo),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tap('Добавить плановый расход события');
      await tester.enterText(find.byKey(const Key('event-name')), 'Лекарства');
      await tester.enterText(find.byKey(const Key('event-amount')), '100');
      await tap('Сохранить');
      expect(repo.budget.records('payment'), hasLength(1));
      expect(repo.budget.records('eventLink'), hasLength(1));
      await tap('Добавить компенсацию события');
      await tester.enterText(find.byKey(const Key('event-payer')), 'Страховая');
      await tester.enterText(find.byKey(const Key('event-amount')), '50');
      await tap('Сохранить');
      expect(repo.budget.expectations.single.data['confirmed'], false);
      expect(repo.budget.total, 0);
      expect(repo.budget.records('operation'), isEmpty);
      expect(tester.takeException(), null);
    },
  );

  test(
    'предоплата, расход в другом месяце и частичное возмещение связаны без двойного учёта',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа'),
          account = b.account('Карта', 20000),
          goal = b.goal('Поездка', 10000);
      final event = b.incomeAbsence(
        source,
        'vacation',
        '2026-12-20',
        '2027-01-03',
        benefit: const AbsenceBenefit(date: '2026-12-15', amount: 5000),
      );
      b.contribute(goal, 10000, '2026-11-01');
      final payment = b.payment(
        'Билеты',
        10000,
        '2026-11-20',
        monthly: false,
        goal: goal,
      );
      b.linkEvent(payment, event);
      var c = b.eventCosts(event, DateTime(2026, 11, 1));
      expect(c.plan, 10000);
      expect(c.actual, 0);
      expect(c.reserves, 10000);
      b.pay(
        b.duePayments(DateTime(2026, 11, 20)).single,
        account,
        10000,
        '2026-11-20',
      );
      final expense = b.operation(
        'expense',
        account,
        2000,
        '2027-01-01',
        category: 'Лекарства',
      );
      final before = b.total;
      b.linkEvent(expense, event);
      expect(b.total, before);
      b.editOperation(expense, note: 'Аптека');
      expect(b.eventForRecord(expense), event);
      final compensation = b.expected(3000, '2027-01-15', confirmed: false);
      b.linkEvent(compensation, event, label: 'Страховая');
      c = b.eventCosts(event, DateTime(2027, 1, 1));
      expect(c.actual, 12000);
      expect(c.remaining, 0);
      expect(c.reserves, 0);
      expect(c.compensationReceived, 0);
      b.operation(
        'reimbursement',
        account,
        1000,
        '2027-01-16',
        allocations: {expense: 1000},
        expected: compensation,
      );
      c = b.eventCosts(event, DateTime(2027, 1, 17));
      expect(c.refunded, 1000);
      expect(c.compensationReceived, 0);
      expect(b.received(compensation), 1000);
      expect(b.income('2027-01'), 0);
      expect(
        b.expectedStatus(b.record(compensation), DateTime(2027, 1, 17)),
        contains('Задержано'),
      );
      b.expected(3000, '2027-02-01', id: compensation, closed: true);
      b.incomeAbsence(
        source,
        'vacation',
        '2026-12-20',
        '2027-01-03',
        id: event,
        cancelled: true,
      );
      final restored = Budget.fromJson(b.toJson());
      restored.merge(b.events);
      expect(restored.eventCosts(event, DateTime(2027, 1, 17)).actual, 12000);
      expect(restored.total, 9000);
      expect(restored.record('absencepay:$event:0').data['suppressed'], true);
    },
  );
}
