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
  testWidgets(
    'возмещение распределяется между расходами, связывается с ожиданием и отменяется',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      final date = dateKey(DateTime.now()),
          future = dateKey(DateTime.now().add(const Duration(days: 3)));
      final card = repo.budget.account('Карта', 100000);
      final cash = repo.budget.account('Наличные', 0);
      final food = repo.budget.operation(
        'expense',
        card,
        10000,
        date,
        category: 'Еда',
      );
      final health = repo.budget.operation(
        'expense',
        card,
        6000,
        date,
        category: 'Здоровье',
      );
      final expected = repo.budget.expected(10000, future);
      Future<void> page(int value) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AnimatedBuilder(
                animation: repo,
                builder: (context, _) =>
                    BudgetPage(repository: repo, page: value),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      Future<void> choice(String key, String text) async {
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await page(6);
      await tap('Записать возмещение');
      await choice('source-expense', '$date · Еда · 100,00 ₽');
      await tap('Добавить расход');
      await tester.enterText(find.byKey(Key('allocation:$food')), '40');
      await choice('source-expense', '$date · Здоровье · 60,00 ₽');
      await tap('Добавить расход');
      await tester.enterText(find.byKey(Key('allocation:$health')), '60');
      await choice('receipt-account', 'Наличные');
      await choice('receipt-expected', '$future · 100,00 ₽');
      await tap('Сохранить');
      expect(find.byKey(const Key('receipt-error')), findsNothing);
      expect(repo.budget.balance(cash), 10000);
      expect(repo.budget.received(expected), 10000);
      expect(repo.budget.expenses(monthKey(DateTime.now()), 'Еда'), 6000);
      expect(repo.budget.income(monthKey(DateTime.now())), 0);
      await page(1);
      await tap('Возмещение');
      await tap('Отменить запись');
      expect(repo.budget.balance(cash), 0);
      expect(repo.budget.received(expected), 0);
      expect(find.text('Отменено'), findsOneWidget);
      await tap('Возмещение');
      await tap('Сохранить');
      expect(repo.budget.balance(cash), 10000);
      expect(repo.budget.received(expected), 10000);
    },
  );
}
