import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  test('частичные возвраты на другой счёт не являются заработком', () {
    final b = Budget(),
        card = b.account('Карта', 100000),
        cash = b.account('Наличные', 0);
    final expense = b.operation(
      'expense',
      card,
      20000,
      '2026-11-01',
      category: 'Одежда',
    );
    final source = b.record(expense).id;
    b.operation(
      'refund',
      cash,
      7000,
      '2026-11-12',
      allocations: {expense: 7000},
    );
    b.operation(
      'refund',
      cash,
      3000,
      '2026-11-13',
      allocations: {expense: 3000},
    );
    expect(b.balance(card), 80000);
    expect(b.balance(cash), 10000);
    expect(b.total, 90000);
    expect(b.expenses('2026-11', 'Одежда'), 10000);
    expect(b.income('2026-11'), 0);
    expect(b.receiptTotal('2026-11', 'refund'), 10000);
    expect(b.credited(expense), 10000);
    expect(b.record(expense).id, source);
  });

  test('возврат прошлого месяца уменьшает расходы месяца поступления', () {
    final b = Budget(), account = b.account('Карта', 100000);
    b.plan('2026-11', 10000, {'Одежда': 10000});
    b.plan('2026-12', 12000, {'Одежда': 5000});
    final expense = b.operation(
      'expense',
      account,
      10000,
      '2026-11-01',
      category: 'Одежда',
    );
    b.operation(
      'refund',
      account,
      4000,
      '2026-12-02',
      allocations: {expense: 4000},
    );
    expect(b.expenses('2026-11'), 10000);
    expect(b.remaining('2026-11'), 0);
    expect(b.expenses('2026-12'), -4000);
    expect(b.remaining('2026-12'), 16000);
    expect(b.remaining('2026-12', 'Одежда'), 9000);
    expect(b.total, 94000);
  });

  test(
    'возмещение нескольких расходов распределяется по исходным категориям',
    () {
      final b = Budget(), account = b.account('Карта', 100000);
      final health = b.operation(
        'expense',
        account,
        6000,
        '2026-11-01',
        category: 'Здоровье',
      );
      final transport = b.operation(
        'expense',
        account,
        4000,
        '2026-11-02',
        category: 'Транспорт',
      );
      b.operation(
        'reimbursement',
        account,
        4000,
        '2026-11-12',
        note: 'Работодатель',
        allocations: {health: 3000, transport: 1000},
      );
      expect(b.expenses('2026-11'), 6000);
      expect(b.expenses('2026-11', 'Здоровье'), 3000);
      expect(b.expenses('2026-11', 'Транспорт'), 3000);
      expect(b.income('2026-11'), 0);
      expect(b.receiptTotal('2026-11', 'refund'), 0);
      expect(b.receiptTotal('2026-11', 'reimbursement'), 4000);
      expect(b.total, 94000);
    },
  );

  test(
    'возвраты и компенсации сверяются с ожиданием без повторного зачисления',
    () {
      final b = Budget(), account = b.account('Карта', 100000);
      final expense = b.operation(
        'expense',
        account,
        6000,
        '2026-11-01',
        category: 'Здоровье',
      );
      final expected = b.expected(4000, '2026-11-15');
      expect(b.total, 94000);
      final refund = b.operation(
        'refund',
        account,
        2000,
        '2026-11-12',
        allocations: {expense: 2000},
        expected: expected,
      );
      final compensation = b.operation(
        'reimbursement',
        account,
        2000,
        '2026-11-13',
        allocations: {expense: 2000},
        expected: expected,
      );
      expect(b.received(expected), 4000);
      expect(b.nextIncome(DateTime(2026, 11, 14)), null);
      b.editOperation(refund, date: '2026-11-14', note: 'Продавец');
      expect(b.credited(expense), 4000);
      expect(b.total, 98000);
      b.linkIncome(refund, null);
      expect(b.received(expected), 2000);
      expect(b.total, 98000);
      b.cancelOperation(compensation);
      expect(b.received(expected), 0);
      expect(b.total, 96000);
      expect(b.nextIncome(DateTime(2026, 11, 14)), DateTime(2026, 11, 15));
    },
  );

  test('ошибочные связи, превышение и отмена исходного расхода защищены', () {
    final b = Budget(), account = b.account('Карта', 100000);
    final expense = b.operation(
      'expense',
      account,
      6000,
      '2026-11-01',
      category: 'Одежда',
    );
    final income = b.operation('income', account, 1000, '2026-11-01');
    final refund = b.operation(
      'refund',
      account,
      4000,
      '2026-11-12',
      allocations: {expense: 4000},
    );
    final count = b.events.length;
    expect(
      () => b.operation(
        'refund',
        account,
        2001,
        '2026-11-12',
        allocations: {expense: 2001},
      ),
      throwsFormatException,
    );
    expect(
      () => b.operation(
        'refund',
        account,
        1000,
        '2026-11-12',
        allocations: {income: 1000},
      ),
      throwsFormatException,
    );
    expect(
      () => b.operation(
        'refund',
        account,
        1000,
        '2026-11-12',
        allocations: {expense: 999},
      ),
      throwsFormatException,
    );
    expect(() => b.editOperation(expense, amount: 3000), throwsFormatException);
    expect(() => b.cancelOperation(expense), throwsFormatException);
    expect(b.events.length, count);
    b.editOperation(expense, category: 'Покупки');
    expect(b.expenses('2026-11', 'Одежда'), 0);
    expect(b.expenses('2026-11', 'Покупки'), 2000);
    b.cancelOperation(refund);
    b.cancelOperation(expense);
    expect(b.total, 101000);
    expect(b.records('operation'), hasLength(1));
    expect(b.records('operation', includeCancelled: true), hasLength(3));
    b.cancelOperation(expense, cancelled: false);
    b.cancelOperation(refund, cancelled: false);
    expect(b.expenses('2026-11'), 2000);
    expect(b.total, 99000);
  });

  test('две автономные записи превышения видны и требуют исправления', () {
    final base = Budget(), account = base.account('Карта', 100000);
    base.plan('2026-11', 40000, {});
    base.expected(50000, '2026-11-20');
    final expense = base.operation(
      'expense',
      account,
      6000,
      '2026-11-01',
      category: 'Одежда',
    );
    final a = base.copy(), b = base.copy();
    a.operation(
      'refund',
      account,
      4000,
      '2026-11-12',
      allocations: {expense: 4000},
    );
    final second = b.operation(
      'refund',
      account,
      4000,
      '2026-11-13',
      allocations: {expense: 4000},
    );
    a.merge(b.events);
    b.merge(a.events);
    expect(a.receiptProblems, hasLength(1));
    expect(a.purchase(100, 'Одежда', DateTime(2026, 11, 14)).available, null);
    b.operation(
      'refund',
      account,
      2000,
      '2026-11-13',
      id: second,
      allocations: {expense: 2000},
    );
    a.merge(b.events);
    a.merge(b.events);
    final restored = Budget.fromJson(a.export('test', null)['events'] as List);
    expect(restored.receiptProblems, isEmpty);
    expect(restored.credited(expense), 6000);
    expect(restored.total, 100000);
    expect(restored.expenses('2026-11'), 0);
    expect(restored.records('operation'), hasLength(3));
  });

  test(
    'автономная отмена исходного расхода не скрывает поступивший возврат',
    () {
      final base = Budget(), account = base.account('Карта', 100000);
      final expense = base.operation(
        'expense',
        account,
        6000,
        '2026-11-01',
        category: 'Одежда',
      );
      final a = base.copy(), b = base.copy();
      a.cancelOperation(expense);
      final refund = b.operation(
        'refund',
        account,
        4000,
        '2026-11-12',
        allocations: {expense: 4000},
      );
      a.merge(b.events);
      expect(a.total, 104000);
      expect(a.receiptProblems, isNotEmpty);
      a.cancelOperation(refund);
      expect(a.receiptProblems, isEmpty);
      expect(a.total, 100000);
    },
  );

  test(
    'возврат оплаченного обязательства не увеличивает повседневный лимит, отмена обратима',
    () {
      final b = Budget(), now = DateTime(2026, 11, 12);
      final account = b.account('Карта', 100000);
      final goal = b.goal('Страховка', 20000);
      b.contribute(goal, 10000, '2026-11-12');
      b.expected(50000, '2026-11-20');
      b.payment('Страховка', 20000, '2026-11-15', monthly: false, goal: goal);
      b.pay(b.duePayments(now).single, account, 20000, '2026-11-15');
      final expense = b.records('operation').single.entity;
      final refund = b.operation(
        'refund',
        account,
        5000,
        '2026-11-16',
        allocations: {expense: 5000},
      );
      expect(b.expenses('2026-11'), 15000);
      expect(b.planExpenses('2026-11'), 0);
      expect(b.saved(goal), 0);
      b.cancelOperation(refund);
      b.cancelOperation(expense);
      expect(b.total, 100000);
      expect(b.saved(goal), 10000);
      expect(b.reserved(now), 20000);
      b.pay(b.duePayments(now).single, account, 20000, '2026-11-15');
      expect(b.total, 80000);
      expect(b.saved(goal), 0);
      expect(b.reserved(now), 0);
      expect(b.records('operation'), hasLength(1));
    },
  );
}
