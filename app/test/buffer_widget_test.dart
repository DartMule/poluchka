import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/repository.dart';
import 'package:poluchka_app/budget.dart';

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
  testWidgets('подушка включается, показывает нехватку и отключается', (
    tester,
  ) async {
    final repo = MemoryRepository();
    addTearDown(repo.dispose);
    repo.budget.account('Карта', 10000);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AnimatedBuilder(
              animation: repo,
              builder: (_, _) => BufferPanel(repository: repo),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Настроить подушку'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('buffer-target')), '200');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Защищено 200,00 ₽ · обеспечено 100,00 ₽ · не хватает 100,00 ₽',
      ),
      findsOneWidget,
    );
    expect(repo.budget.total, 10000);
    await tester.tap(find.text('Прогноз подушки по дням'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Нет месячного плана'), findsWidgets);
    await tester.ensureVisible(find.text('Настроить подушку'));
    await tester.tap(find.text('Настроить подушку'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('buffer-target')), '0');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Защищённый минимум отключён'), findsOneWidget);
    expect(repo.budget.total, 10000);
  });
}
