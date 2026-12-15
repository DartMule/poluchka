import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/repository.dart';

class MemoryRepository extends Repository {
  MemoryRepository() : super(Directory.systemTemp);
  @override
  Future<void> change(void Function(Budget) action) async {
    final next = budget.copy();
    action(next);
    budget = next;
    notifyListeners();
  }
}

void main() {
  testWidgets('доходы связываются с ожиданием, остаток закрывается и переносится', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = MemoryRepository();
    addTearDown(repo.dispose);
    final today = DateTime.now();
    final date = dateKey(today.add(const Duration(days: 3)));
    repo.budget.account('Карта', 0);
    final expected = repo.budget.expected(20000, date);
    Future<void> page(int page) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimatedBuilder(
              animation: repo,
              builder: (context, _) => BudgetPage(repository: repo, page: page),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> save() async {
      await tester.ensureVisible(find.text('Сохранить'));
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('form-error')), findsNothing);
    }

    Future<void> choice(String key, String label) async {
      await tester.ensureVisible(find.byKey(Key(key)));
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await page(6);
    for (final amount in ['100', '50']) {
      await tester.tap(find.text('Записать доход'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), amount);
      await choice(
        'expected',
        '$date · 200,00 ₽ · ${repo.budget.expectedStatus(repo.budget.record(expected), today)}',
      );
      await save();
    }
    expect(repo.budget.total, 15000);
    await page(2);
    expect(
      find.textContaining('Получено 150 ₽ · недополучено 50 ₽'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(ValueKey('expected:$expected')));
    await tester.pumpAndSettle();
    await choice('state', 'Закрыть с текущим расхождением');
    await save();
    expect(find.textContaining('Закрыто\nПолучено'), findsOneWidget);
    expect(repo.budget.nextIncome(today), null);
    await tester.tap(find.byKey(ValueKey('expected:$expected')));
    await tester.pumpAndSettle();
    final moved = dateKey(today.add(const Duration(days: 7)));
    await tester.enterText(find.byKey(const Key('date')), moved);
    await choice('state', 'Ждать остаток');
    await save();
    expect(repo.budget.nextIncome(today), parseDate(moved));
    await page(1);
    await tester.tap(
      find.byKey(
        ValueKey(
          'history-operation:${repo.budget.records('operation').singleWhere((op) => op.data['type'] == 'income' && op.data['amount'] == 5000).entity}',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await choice('expected', 'Без связи');
    await save();
    expect(repo.budget.total, 15000);
    expect(repo.budget.received(expected), 10000);
    await page(2);
    expect(
      find.textContaining('Получено 100 ₽ · недополучено 100 ₽'),
      findsOneWidget,
    );
  });
}
