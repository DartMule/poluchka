import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/income_panel.dart';
import 'package:poluchka_app/main.dart' show ConflictOption;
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
    'конфликт правил показывает различия и позволяет осознанно выбрать версию',
    (tester) async {
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      final source = repo.budget.incomeSource('Работа');
      repo.budget.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
        ),
      );
      final other = repo.budget.copy();
      repo.budget.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 12000,
        ),
      );
      other.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 15000,
        ),
      );
      repo.budget.merge(other.events);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: repo,
                builder: (_, _) => Column(
                  children: [
                    for (final version in repo.budget.conflicts)
                      ConflictOption(
                        version: version,
                        budget: repo.budget,
                        onChoose: () => repo.change(
                          (b) => b.resolve(version.entity, version.id),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('база 120,00 ₽'), findsOneWidget);
      expect(find.textContaining('база 150,00 ₽'), findsOneWidget);
      final row = find.ancestor(
        of: find.textContaining('база 150,00 ₽'),
        matching: find.byType(ListTile),
      );
      final choose = find.descendant(of: row, matching: find.text('Выбрать'));
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(repo.budget.conflicts, isEmpty);
      expect(repo.budget.records('incomeRule').single.data['amount'], 15000);
    },
  );

  testWidgets(
    'источник и правила настраиваются через интерфейс, расчёт сохраняет ручную правку',
    (tester) async {
      final repo = MemoryRepository();
      addTearDown(repo.dispose);
      repo.budget.account('Карта', 100000);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AnimatedBuilder(
                animation: repo,
                builder: (_, _) => IncomePanel(repository: repo),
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

      Future<void> fill(String key, String value) async {
        await tester.ensureVisible(find.byKey(Key(key)));
        await tester.enterText(find.byKey(Key(key)), value);
      }

      await tap('Добавить источник дохода');
      await fill('income-name', 'Работа');
      await tap('Сохранить');
      expect(repo.budget.records('incomeSource'), hasLength(1));
      await tap('Добавить правила дохода');
      await fill('rule-amount', '1000');
      await fill('rule-payments', '5=40; 20=60;');
      await tester.ensureVisible(find.byKey(const Key('rule-confirmed')));
      await tester.tap(find.byKey(const Key('rule-confirmed')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Подтверждено для горизонта покупки').last);
      await tester.pumpAndSettle();
      await tap('Сохранить');
      expect(find.byKey(const Key('form-error')), findsNothing);
      await tap('Предпросмотр доходов');
      expect(repo.budget.expectations, isEmpty);
      await tap('Применить расчёт доходов');
      expect(repo.budget.expectations, hasLength(2));
      expect(repo.budget.expectations.map((e) => e.data['amount']), [
        40000,
        60000,
      ]);
      expect(repo.budget.total, 100000);
      final first = repo.budget.expectations.first;
      await repo.change(
        (b) =>
            b.expected(45000, first.data['date'] as String, id: first.entity),
      );
      final from = dateKey(
        DateTime(DateTime.now().year, DateTime.now().month, 1),
      );
      await tap('С $from · 1000,00 ₽');
      await fill('rule-amount', '1200');
      await tap('Сохранить');
      await tap('Предпросмотр доходов');
      expect(find.textContaining('ручная правка сохранена'), findsOneWidget);
      await tap('Применить расчёт доходов');
      expect(repo.budget.expectations.map((e) => e.data['amount']), [
        45000,
        72000,
      ]);
      expect(repo.budget.total, 100000);
      expect(find.byKey(const Key('income-error')), findsNothing);
    },
  );
}
