import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/dashboard.dart';
import 'package:poluchka_app/design_system.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/plan_dialog.dart';
import 'package:poluchka_app/repository.dart';

class MemoryRepository extends Repository {
  MemoryRepository() : super(Directory.systemTemp) {
    session = {};
  }
  @override
  Future<void> sync() async {}
  @override
  Future<void> change(void Function(Budget) action) async {
    final next = budget.copy();
    action(next);
    budget = next;
    notifyListeners();
  }
}

void main() {
  for (final width in [375.0, 1280.0]) {
    testWidgets('SC-02: новый бюджет пустой на ширине $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      await tester.pumpWidget(PoluchkaApp(repository: repo));
      await tester.pumpAndSettle();
      expect(repo.budget.events, isEmpty);
      expect(find.text('На счетах 0 ₽'), findsOneWidget);
      expect(find.text('Начните со счёта'), findsOneWidget);
      expect(find.text('Записать расход'), findsNothing);
      expect(find.byType(SpendingChart), findsNothing);
      expect(find.text('Добавить счёт'), findsOneWidget);
      await tester.tap(find.text('Добавить счёт'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('name')), findsOneWidget);
      expect(repo.budget.events, isEmpty);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(repo.budget.events, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
  final now = DateTime(2026, 11, 12);
  Budget fixture() {
    final b = Budget();
    final card = b.account('Основная карта', 10000000);
    b.plan('2026-11', 5000000, {'Продукты': 2000000, 'Кафе': 500000});
    b.expected(4800000, '2026-11-25');
    b.operation('expense', card, 125000, '2026-11-12', category: 'Продукты');
    b.operation('expense', card, 29000, '2026-11-12', category: 'Кафе');
    b.confirmFresh(now);
    return b;
  }

  for (final width in [375.0, 1280.0]) {
    testWidgets('главная меняет компоновку при ширине $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = MemoryRepository()..budget = fixture();
      addTearDown(repo.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          home: Scaffold(body: BudgetPage(repository: repo, page: 0)),
        ),
      );
      await tester.pumpAndSettle();
      final balance = tester.getRect(
        find.byKey(const Key('dashboard-balance')),
      );
      final spending = tester.getRect(
        find.byKey(const Key('dashboard-spending')),
      );
      final budgets = tester.getRect(
        find.byKey(const Key('dashboard-budgets')),
      );
      final transactions = tester.getRect(
        find.byKey(const Key('dashboard-transactions')),
      );
      if (width >= 1280) {
        expect(budgets.left, greaterThan(balance.right));
        expect(transactions.top, balance.top);
        expect(budgets.top, greaterThan(transactions.bottom));
        expect(spending.left, balance.left);
        expect(transactions.left, budgets.left);
        expect(find.text('Последние операции').hitTestable(), findsOneWidget);
      } else {
        expect(budgets.left, balance.left);
        expect(transactions.top, greaterThan(spending.bottom));
        expect(budgets.top, greaterThan(transactions.bottom));
      }
      expect(find.text('Записать расход'), findsOneWidget);
      await tester.tap(find.text('Записать расход'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('amount')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('общая доступность использует расчёт покупки без лимита категории', () {
    final b = fixture();
    expect(
      b.spendingCapacity(now).available,
      b.purchase(1, 'Без отдельного лимита', now).available,
    );
    expect(
      b.spendingCapacity(now).available,
      greaterThan(b.purchase(1, 'Кафе', now).available!),
    );
    b.operation(
      'expense',
      b.records('account').single.entity,
      10000,
      '2026-11-12',
      category: 'Кафе',
    );
    expect(b.spendingCapacity(now).fresh, isFalse);
    expect(Budget().spendingCapacity(now).available, isNull);
  });

  test(
    'график учитывает даты, отмены и возвраты, исключает обязательные платежи',
    () {
      final b = fixture();
      final account = b.records('account').single.entity;
      final expense = b.records('operation').first.entity;
      b.operation(
        'refund',
        account,
        25000,
        '2026-11-13',
        allocations: {expense: 25000},
      );
      final cancelled = b.operation(
        'expense',
        account,
        50000,
        '2026-11-14',
        category: 'Продукты',
      );
      b.cancelOperation(cancelled);
      b.operation(
        'expense',
        account,
        80000,
        '2026-11-14',
        category: 'Связь',
        payment: 'payment:2026-11-14',
      );
      expect(b.planExpensesThrough(DateTime(2026, 11, 11)), 0);
      expect(b.planExpensesThrough(now), 154000);
      expect(b.planExpensesThrough(DateTime(2026, 11, 13)), 129000);
      expect(
        b.planExpensesThrough(DateTime(2026, 11, 30)),
        b.planExpenses('2026-11'),
      );
      expect(b.expenses('2026-11'), 209000);
    },
  );

  testWidgets(
    'главный экран показывает бюджет, категории и график без демонстрационных чисел',
    (tester) async {
      final b = fixture();
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: BudgetDashboard(
                budget: b,
                now: now,
                month: '2026-11',
                onMonth: (_) {},
                onNavigate: (_) {},
                onOperation: (_) {},
                onAccount: () {},
                operationLabels: operationLabels,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(dashboardMoney(b.spendingCapacity(now).available!)),
        findsOneWidget,
      );
      expect(find.text('На счетах ${dashboardMoney(b.total)}'), findsOneWidget);
      expect(find.text('до получки 25 ноября'), findsOneWidget);
      expect(find.text('1 540 ₽'), findsOneWidget);
      expect(
        find.text(
          '${dashboardMoney(b.remaining('2026-11', 'Продукты'))} осталось',
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<SpendingChart>(find.byType(SpendingChart)).points.last,
        154000,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('выбор месяца меняет расходы, сохраняя текущую доступность', (
    tester,
  ) async {
    final b = fixture();
    b.plan('2026-10', 1000000, {'Продукты': 500000});
    b.operation(
      'expense',
      b.records('account').single.entity,
      10000,
      '2026-10-05',
      category: 'Продукты',
    );
    var selected = '2026-11';
    await tester.pumpWidget(
      MaterialApp(
        theme: SignalMode.original.theme,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => SingleChildScrollView(
              child: BudgetDashboard(
                budget: b,
                now: now,
                month: selected,
                onMonth: (value) => setState(() => selected = value),
                onNavigate: (_) {},
                onOperation: (_) {},
                onAccount: () {},
                operationLabels: operationLabels,
              ),
            ),
          ),
        ),
      ),
    );
    final capacity = tester
        .widget<Text>(find.byKey(const Key('spending-capacity')))
        .data;
    await tester.tap(find.byTooltip('Выбрать месяц обзора'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Октябрь 2026'));
    await tester.pumpAndSettle();
    expect(find.text('100 ₽'), findsOneWidget);
    expect(find.text('4 900 ₽ осталось'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('spending-capacity'))).data,
      capacity,
    );
    expect(
      tester.widget<SpendingChart>(find.byType(SpendingChart)).points.length,
      32,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets('с главной можно заполнить план, доход и первый расход', (
    tester,
  ) async {
    final repo = MemoryRepository();
    addTearDown(repo.dispose);
    repo.budget.account('Карта', 100000);
    await tester.pumpWidget(PoluchkaApp(repository: repo));
    await tester.pumpAndSettle();
    for (final action in ['Задать план месяца', 'Указать доход']) {
      await tester.ensureVisible(find.text(action));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
      expect(
        find.byType(action == 'Задать план месяца' ? PlanDialog : EntryDialog),
        findsOneWidget,
      );
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Записать расход'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Продукты'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Продукты'));
    await tester.enterText(find.byKey(const Key('amount')), '100');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(repo.budget.total, 90000);
    expect(
      repo.budget.records('operation').single.data['category'],
      'Продукты',
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'быстрый расход сохраняет счёт, дату и заметку после сворачивания',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      repo.budget.account('Карта', 100000);
      final cash = repo.budget.account('Кошелёк', 30000, cash: true);
      await tester.pumpWidget(PoluchkaApp(repository: repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Записать расход'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
      await tester.enterText(find.byKey(const Key('amount')), '35,90');
      await tester.tap(find.text('Кафе'));
      Future<void> tapKey(String key) async {
        final field = find.byKey(Key(key));
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.pumpAndSettle();
      }

      await tapKey('entry-details');
      await tapKey('account');
      await tester.tap(find.text('Кошелёк').last);
      await tester.pumpAndSettle();
      final date = dateKey(DateTime.now().subtract(const Duration(days: 1)));
      await tester.ensureVisible(find.text('Вчера'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Вчера'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('note')), 'Чай');
      await tapKey('entry-details');
      expect(find.textContaining('Кошелёк · Вчера'), findsOneWidget);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      final op = repo.budget.records('operation').single.data;
      expect(op['account'], cash);
      expect(op['note'], 'Чай');
      expect(op['date'], date);
      expect(op['category'], 'Кафе');
      expect(repo.budget.balance(cash), 26410);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('запись расхода обновляет главный экран и сохраняет операцию', (
    tester,
  ) async {
    final repo = MemoryRepository();
    addTearDown(repo.dispose);
    final today = DateTime.now();
    repo.budget.account('Карта', 1000000);
    repo.budget.plan(monthKey(today), 500000, {'Еда': 200000});
    repo.budget.expected(1000000, dateKey(today));
    await tester.pumpWidget(PoluchkaApp(repository: repo));
    await tester.pumpAndSettle();
    expect(find.byType(SignalChannel), findsNWidgets(4));
    await tester.tap(find.text('Записать расход'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount')), '125,50');
    await tester.enterText(find.byKey(const Key('category')), 'Еда');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(repo.budget.total, 987450);
    expect(find.text('На счетах 9 874,50 ₽'), findsOneWidget);
    expect(find.text('125,50 ₽'), findsOneWidget);
    expect(find.text('1 874,50 ₽ осталось'), findsOneWidget);
    await tester.tap(find.byTooltip('Профиль и настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Счета'));
    await tester.pumpAndSettle();
    expect(find.text('ВАШИ СЧЕТА'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'повтор расхода создаёт отдельную запись только после подтверждения',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 812));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      final now = DateTime.now();
      final card = repo.budget.account('Карта', 100000);
      final original = repo.budget.operation(
        'expense',
        card,
        12550,
        dateKey(DateTime(now.year, now.month, 1)),
        category: 'Кафе',
        note: 'Вчерашняя встреча',
      );
      final other = repo.budget.account('Наличные', 0);
      repo.budget.operation('income', other, 3000, dateKey(now));
      repo.budget.operation(
        'expense',
        other,
        1000,
        dateKey(now),
        category: 'Связь',
        payment: 'phone',
      );
      await tester.pumpWidget(PoluchkaApp(repository: repo));
      await tester.pumpAndSettle();
      final repeat = find.byKey(ValueKey('repeat:$original'));
      expect(find.byTooltip('Повторить расход'), findsOneWidget);
      await tester.ensureVisible(repeat);
      await tester.pumpAndSettle();
      await tester.tap(repeat);
      await tester.pumpAndSettle();
      String value(String key) =>
          tester.widget<TextField>(find.byKey(Key(key))).controller!.text;
      expect(value('amount'), '125.50');
      expect(value('category'), 'Кафе');
      expect(find.textContaining('Карта · Сегодня'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(repo.budget.records('operation'), hasLength(3));
      await tester.tap(repeat);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '90,10');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      final copy = repo.budget.records('operation').last;
      expect(copy.entity, isNot(original));
      expect(copy.data['account'], card);
      expect(copy.data['date'], dateKey(now));
      expect(copy.data['note'], '');
      expect(repo.budget.balance(card), 78440);
      expect(find.text('Отменить').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Отменить'));
      await tester.pumpAndSettle();
      expect(repo.budget.record(copy.entity).data['cancelled'], true);
      expect(repo.budget.record(original).data['amount'], 12550);
      expect(repo.budget.balance(card), 87450);
      expect(find.text('Отменить'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('изменённый расход нельзя отменить устаревшей кнопкой', (
    tester,
  ) async {
    final repo = MemoryRepository();
    addTearDown(repo.dispose);
    repo.budget.account('Карта', 100000);
    await tester.pumpWidget(PoluchkaApp(repository: repo));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать расход'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount')), '50');
    await tester.tap(find.text('Кафе'));
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Отменить'), findsOneWidget);
    final id = repo.budget.records('operation').single.entity;
    await repo.change((b) => b.editOperation(id, amount: 9000));
    await tester.pumpAndSettle();
    expect(find.text('Отменить'), findsNothing);
    expect(repo.budget.total, 91000);
    await tester.pumpWidget(const SizedBox());
  });
}
