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
    'годовой расход копится через цель и освобождает резерв при оплате',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      final now = DateTime.now();
      final date = dateKey(DateTime(now.year + 1, now.month, 1));
      repo.budget.account('Карта', 100000);
      final goal = repo.budget.goal('Страховка', 20000);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimatedBuilder(
              animation: repo,
              builder: (context, _) => BudgetPage(repository: repo, page: 2),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(text));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      Future<void> save() async {
        await tap('Сохранить');
        expect(find.byKey(const Key('form-error')), findsNothing);
      }

      Future<void> choice(String key, String text) async {
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await tap('Добавить платёж');
      await tester.enterText(find.byKey(const Key('name')), 'Полис');
      await tester.enterText(find.byKey(const Key('amount')), '200');
      await tester.enterText(find.byKey(const Key('date')), date);
      await choice('monthly', 'Ежегодно');
      await choice('goal', 'Страховка');
      await save();
      expect(repo.budget.total, 100000);
      expect(repo.budget.reserved(now), 0);
      expect(
        find.textContaining('Резерв 0 ₽ · не хватает 200 ₽'),
        findsOneWidget,
      );
      await tap('Зарезервировать на платёж');
      await tester.enterText(find.byKey(const Key('amount')), '50');
      await save();
      expect(repo.budget.saved(goal), 5000);
      expect(repo.budget.reserved(now), 5000);
      expect(
        find.textContaining('Резерв 50 ₽ · не хватает 150 ₽'),
        findsOneWidget,
      );
      await tap('Полис');
      await tester.enterText(find.byKey(const Key('amount')), '150');
      await save();
      expect(
        find.textContaining('Резерв 50 ₽ · не хватает 100 ₽'),
        findsOneWidget,
      );
      await tap('Оплатить');
      await tester.enterText(find.byKey(const Key('amount')), '150');
      await save();
      expect(repo.budget.total, 85000);
      expect(repo.budget.saved(goal), 0);
      expect(repo.budget.records('operation'), hasLength(1));
      final next = repo.budget.duePayments(now).single;
      expect(next['yearly'], true);
      expect(next['date'], dateKey(DateTime(now.year + 2, now.month, 1)));
    },
  );
}
