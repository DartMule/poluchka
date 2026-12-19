import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/design_system.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/plan_dialog.dart';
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
  for (final mode in [SignalMode.modern, SignalMode.mono]) {
    testWidgets('$mode — настройка процентов с выплатой в конце срока', (
      tester,
    ) async {
      final repo = _MemoryRepository();
      addTearDown(repo.dispose);
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final id = repo.budget.account(
        'Резерв',
        1000000,
        type: AccountType.deposit,
      );
      await tester.pumpWidget(
        SignalScreen(
          style: (mode: mode, fx: false),
          onChanged: (_) {},
          child: MaterialApp(
            theme: mode.theme,
            home: Scaffold(body: BudgetPage(repository: repo, page: 6)),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(ValueKey('terms:$id')));
      await tester.enterText(find.byKey(const Key('rate')), '8,5');
      await tester.enterText(find.byKey(const Key('start')), '2026-01-01');
      await tester.enterText(find.byKey(const Key('end')), '2026-02-01');
      await tap(find.byKey(const Key('frequency')));
      await tap(find.text('В конце срока').last);
      expect(find.byKey(const Key('day')), findsNothing);
      await tap(find.text('Сохранить'));
      expect(repo.budget.record(id).terms?.payout, Payout.maturity);
      expect(repo.budget.record(id).terms?.rate, 850);
    });
    testWidgets('$mode — пополнение со второго счёта на узком экране', (
      tester,
    ) async {
      final repo = _MemoryRepository();
      addTearDown(repo.dispose);
      await tester.binding.setSurfaceSize(const Size(360, 760));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      repo.budget.account('Карта', 100);
      final cash = repo.budget.account('Кошелёк', 200000, cash: true);
      final id = repo.budget.account(
        'Отпуск',
        50000,
        type: AccountType.deposit,
      );
      await tester.pumpWidget(
        SignalScreen(
          style: (mode: mode, fx: false),
          onChanged: (_) {},
          child: MaterialApp(
            theme: mode.theme,
            home: Scaffold(body: BudgetPage(repository: repo, page: 6)),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(ValueKey('deposit:$id')));
      await tap(find.byType(DropdownButtonFormField<String>));
      await tap(find.text('Кошелёк').last);
      await tester.enterText(find.byKey(const Key('amount')), '1 234,56');
      await tester.pumpAndSettle();
      expect(find.text('1 734,56 ₽'), findsOneWidget);
      await tap(find.text('Пополнить').last);
      expect(repo.budget.balance(id), 173456);
      expect(repo.budget.balance(cash), 76544);
    });
  }

  testWidgets(
    'Снятие со вклада меняет направление перевода и сохраняет общий баланс',
    (tester) async {
      final repo = _MemoryRepository();
      addTearDown(repo.dispose);
      repo.budget.account('Карта', 1000);
      repo.budget.account('Банк', 500000, type: AccountType.deposit);
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BudgetPage(repository: repo, page: 6)),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Перевести между счетами'));
      await tester.enterText(find.byKey(const Key('amount')), '1 234,56 ₽');
      await tap(find.byKey(const Key('account')));
      await tap(find.text('Банк · Вклад').last);
      await tap(find.text('Сохранить'));
      expect(repo.budget.everydayTotal, 124456);
      expect(repo.budget.total, 501000);
    },
  );
  testWidgets(
    'Вклад можно создать и перевести в обычные счета без корректировки',
    (tester) async {
      final repo = _MemoryRepository();
      addTearDown(repo.dispose);
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: repo,
              builder: (_, _) => BudgetPage(repository: repo, page: 6),
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Добавить счёт'));
      await tester.enterText(find.byKey(const Key('name')), 'Банк');
      await tester.enterText(find.byKey(const Key('opening')), '12345.60');
      expect(find.text('12 345,60'), findsOneWidget);
      await tap(find.text('Вклад').last);
      await tap(find.text('Сохранить'));
      expect(repo.budget.savingsTotal, 1234560);
      expect(find.text('Накопления и вклады'), findsOneWidget);
      final id = repo.budget.savingsAccounts.single.entity;
      await tap(find.byKey(ValueKey('account:$id')));
      await tap(find.text('Обычный счёт').last);
      await tap(find.text('Сохранить'));
      expect(repo.budget.everydayTotal, 1234560);
      expect(repo.budget.records('operation'), isEmpty);
    },
  );

  testWidgets(
    'Original: выбор счёта можно отменить без потери введённой суммы',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Map<String, String>? saved;
      await tester.pumpWidget(
        SignalScreen(
          style: (mode: SignalMode.original, fx: false),
          onChanged: (_) {},
          child: MaterialApp(
            theme: SignalMode.original.theme,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => edit(
                    context,
                    'Перевод',
                    const [
                      FieldSpec(
                        'amount',
                        'Сумма, ₽',
                        numeric: true,
                        prominent: true,
                      ),
                      FieldSpec(
                        'account',
                        'Счёт',
                        value: 'card',
                        choices: {'card': 'Карта', 'wallet': 'Кошелёк'},
                      ),
                    ],
                    (data) async {
                      saved = data;
                    },
                  ),
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String text) async {
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      await tap('Открыть');
      expect(find.byType(SignalDialog), findsOneWidget);
      await tester.enterText(find.byKey(const Key('amount')), '50');
      await tap('Карта');
      await tap('Отмена');
      await tap('Карта');
      await tap('Кошелёк');
      await tap('Сохранить');
      expect(saved, {'account': 'wallet', 'amount': '50'});
    },
  );

  testWidgets('лимиты проверяются до сохранения, строки можно удалять', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(375, 812));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _MemoryRepository();
    addTearDown(repo.dispose);
    final month = monthKey(DateTime.now());
    repo.budget.plan(month, 500000, {'Кафе': 100000});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BudgetPage(repository: repo, page: 2)),
      ),
    );
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Настроить месячный план'));
    await tap(find.text('Добавить категорию'));
    await tester.enterText(find.byKey(const Key('limit-name-1')), ' Кафе ');
    await tester.enterText(find.byKey(const Key('limit-amount-1')), '4500,25');
    await tap(find.text('Сохранить'));
    expect(find.textContaining('уже есть'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('limit-name-1')), 'Еда');
    await tap(find.text('Сохранить'));
    expect(find.textContaining('Сверх плана'), findsOneWidget);
    expect(repo.budget.limits(month), {'Кафе': 100000});
    await tap(find.byTooltip('Убрать лимит').first);
    await tap(find.text('Сохранить'));
    expect(repo.budget.limits(month), {'Еда': 450025});
  });

  testWidgets('подсказки дохода не содержат категории расходов', (
    tester,
  ) async {
    final repo = _MemoryRepository();
    addTearDown(repo.dispose);
    final card = repo.budget.account('Карта', 100000);
    repo.budget.operation(
      'expense',
      card,
      1000,
      dateKey(DateTime.now()),
      category: 'Кафе',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BudgetPage(repository: repo, page: 6)),
      ),
    );
    await tester.ensureVisible(find.text('Записать доход'));
    await tester.tap(find.text('Записать доход'));
    await tester.pumpAndSettle();
    expect(find.text('Кафе'), findsNothing);
    await tester.tap(find.text('Зарплата'));
    await tester.enterText(find.byKey(const Key('amount')), '500,10');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(repo.budget.total, 149010);
    expect(repo.budget.records('operation').last.data['category'], 'Зарплата');
  });
  testWidgets('лимиты на узком экране с клавиатурой и крупным текстом', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _MemoryRepository();
    addTearDown(repo.dispose);
    final month = monthKey(DateTime.now());
    repo.budget.plan(month, 500000, {'Кафе': 100000});
    await tester.pumpWidget(
      MaterialApp(
        theme: SignalMode.original.theme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(2),
            viewInsets: const EdgeInsets.only(bottom: 240),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: PlanDialog(month: month, repository: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byKey(const Key('limit-amount-0'))).dy,
      greaterThan(
        tester.getBottomLeft(find.byKey(const Key('limit-name-0'))).dy,
      ),
    );
    expect(find.text('Сохранить').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  for (final width in [320.0, 1280.0]) {
    for (final title in ['Расход', 'Доход', 'Новый счёт']) {
      testWidgets('$title: узкое окно с клавиатурой и десктоп, ширина $width', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 740));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            theme: SignalMode.original.theme,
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
          theme: SignalMode.original.theme,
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
            theme: SignalMode.original.theme,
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
