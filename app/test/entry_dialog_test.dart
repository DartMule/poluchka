import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/design_system.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/repository.dart';

class _MemoryRepository extends Repository {
  _MemoryRepository() : super(Directory.systemTemp);
  @override
  Future<void> change(void Function(Budget) action) async {
    final next = budget.copy();
    action(next);
    budget = next;
    notifyListeners();
  }
}

void main() {
  for (final width in [320.0, 1280.0]) {
    for (final title in ['Расход', 'Доход', 'Новый счёт']) {
      testWidgets('$title: узкое окно с клавиатурой и десктоп, ширина $width', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            theme: PoluchkaTheme.light,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(width < 400 ? 2 : 1),
                viewInsets: EdgeInsets.only(bottom: width < 400 ? 240 : 0),
              ),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => edit(
                    context,
                    title,
                    const [
                      FieldSpec(
                        'amount',
                        'Сумма, ₽',
                        value: '12345.67',
                        numeric: true,
                        prominent: true,
                      ),
                      FieldSpec(
                        'category',
                        'Категория',
                        value: 'Продукты',
                        suggestions: ['Продукты', 'Кафе'],
                      ),
                      FieldSpec(
                        'account',
                        'Счёт',
                        value: 'card',
                        choices: {'card': 'Основная карта'},
                      ),
                      FieldSpec(
                        'date',
                        'Дата, ГГГГ-ММ-ДД',
                        value: '2026-11-12',
                      ),
                      FieldSpec('note', 'Заметка'),
                    ],
                    (_) async {},
                    description: 'Запишите сумму и выберите счёт.',
                  ),
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Открыть'));
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text('Сохранить').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Отмена'));
        await tester.pumpAndSettle();
        expect(find.byType(EntryDialog), findsNothing);
      });
    }
  }

  testWidgets(
    'ошибка очищается при правке, сохранение не запускается повторно',
    (tester) async {
      final completion = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: PoluchkaTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => edit(
                  context,
                  'Расход',
                  const [
                    FieldSpec(
                      'amount',
                      'Сумма, ₽',
                      numeric: true,
                      prominent: true,
                    ),
                  ],
                  (values) async {
                    if (values['amount'] != '10') {
                      throw const FormatException('Укажите сумму');
                    }
                    calls++;
                    await completion.future;
                  },
                ),
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Открыть'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('form-error')), findsOneWidget);
      expect(find.text('Укажите сумму'), findsOneWidget);
      expect(find.textContaining('FormatException'), findsNothing);
      await tester.enterText(find.byKey(const Key('amount')), '10');
      await tester.pump();
      expect(find.byKey(const Key('form-error')), findsNothing);
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      await tester.tap(find.text('Сохранить'));
      expect(calls, 1);
      expect(find.byType(EntryDialog), findsOneWidget);
      completion.complete();
      await tester.pumpAndSettle();
      expect(find.byType(EntryDialog), findsNothing);
    },
  );

  testWidgets(
    'счёт, расход и доход сохраняются и редактируются через новые диалоги',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _MemoryRepository();
      addTearDown(repo.dispose);
      Future<void> page(int value) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: PoluchkaTheme.light,
            home: Scaffold(
              body: ListenableBuilder(
                listenable: repo,
                builder: (_, _) => BudgetPage(repository: repo, page: value),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> save() async {
        await tester.tap(find.text('Сохранить'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('form-error')), findsNothing);
      }

      await page(6);
      await tester.tap(find.text('Добавить счёт'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Карта');
      await tester.enterText(find.byKey(const Key('opening')), '1000,01');
      await save();
      expect(repo.budget.total, 100001);
      final account = repo.budget.records('account').single.entity;
      await tester.tap(find.text('Записать доход'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '250,15');
      await save();
      expect(repo.budget.total, 125016);
      final income = repo.budget.records('operation').single.entity;
      await tester.tap(find.text('Записать расход'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '125,50');
      await tester.enterText(find.byKey(const Key('category')), 'Продукты');
      await save();
      expect(repo.budget.total, 112466);
      final expense = repo.budget
          .records('operation')
          .singleWhere((e) => e.data['type'] == 'expense')
          .entity;
      await page(1);
      await tester.tap(find.byKey(ValueKey('history-operation:$expense')));
      await tester.pumpAndSettle();
      expect(find.text('Изменить расход'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('amount')), '25,50');
      await save();
      expect(repo.budget.total, 122466);
      await tester.tap(find.byKey(ValueKey('history-operation:$income')));
      await tester.pumpAndSettle();
      expect(find.text('Изменить доход'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('amount')), '300');
      await save();
      expect(repo.budget.total, 127451);
      expect(repo.budget.records('operation'), hasLength(2));
      await page(6);
      await tester.tap(find.byKey(ValueKey('account:$account')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('actual')), '1500');
      await save();
      expect(repo.budget.total, 150000);
      expect(repo.budget.records('account'), hasLength(1));
    },
  );
}
