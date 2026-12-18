import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/design_system.dart';
import 'package:poluchka_app/dashboard.dart' show monthNames;
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/reminders.dart';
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

class _Reminders extends Reminders {
  bool allowed = false;
  @override
  Future<bool> requestPermission() async => allowed;
}

void main() {
  _MemoryRepository fixture() {
    final repo = _MemoryRepository();
    final now = DateTime.now(), b = repo.budget;
    b.settings({'animations': false});
    final card = b.account('Основная карта', 13495000);
    b.plan(monthKey(now), 5000000, {'Продукты': 2000000, 'Кафе': 600000});
    b.operation('expense', card, 125000, dateKey(now), category: 'Продукты');
    b.operation('income', card, 150000, dateKey(now));
    b.expected(4800000, dateKey(now.add(const Duration(days: 3))));
    b.payment(
      'Связь',
      80000,
      dateKey(now.add(const Duration(days: 2))),
      monthly: false,
    );
    b.payment(
      'Связь',
      70000,
      dateKey(now.add(const Duration(days: 2))),
      monthly: false,
    );
    b.goal('Отпуск', 12000000);
    b.configureBuffer(5000000);
    return repo;
  }

  for (final size in [const Size(320, 740), const Size(1280, 900)]) {
    testWidgets('все разделы с данными на $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = fixture();
      addTearDown(repo.dispose);
      final reminders = _Reminders();
      for (final page in [1, 2, 3, 4, 5, 6]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: SignalMode.original.theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(size.width < 400 ? 2 : 1),
              ),
              child: child!,
            ),
            home: Scaffold(
              body: BudgetPage(
                key: ValueKey(page),
                repository: repo,
                page: page,
                reminders: reminders,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final keys = switch (page) {
          1 => ('history-summary', 'history-journal'),
          2 => ('plan-budget', 'plan-obligations'),
          3 => ('purchase-input', 'purchase-assessment'),
          4 => ('review-summary', 'review-operations'),
          5 => ('settings-preferences', 'settings-data'),
          _ => ('accounts-summary', 'accounts-list'),
        };
        if (find.byKey(ValueKey(keys.$1)).evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            find.byKey(ValueKey(keys.$1)),
            240,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
        }
        final primary = tester.getRect(find.byKey(ValueKey(keys.$1)));
        final secondary = tester.getRect(find.byKey(ValueKey(keys.$2)));
        if (size.width > 1000) {
          expect(secondary.left, greaterThan(primary.right));
        } else {
          expect(secondary.top, greaterThan(primary.bottom));
        }
        expect(tester.takeException(), isNull, reason: 'Раздел $page');
      }
    });
  }
  testWidgets('выбор месяца и переход через границу года', (tester) async {
    final repo = fixture();
    addTearDown(repo.dispose);
    final now = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: BudgetPage(repository: repo, page: 1)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Сегодня'), findsOneWidget);
    await tester.tap(find.text('${monthNames[now.month - 1]} ${now.year}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Дек'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Следующий месяц'));
    await tester.pumpAndSettle();
    expect(find.text('Январь ${now.year + 1}'), findsOneWidget);
    await tester.tap(find.byTooltip('Предыдущий месяц'));
    await tester.pumpAndSettle();
    expect(find.text('Декабрь ${now.year}'), findsOneWidget);
  });

  testWidgets(
    'из проверки открывается заполненный расход, списание только после сохранения',
    (tester) async {
      final repo = fixture();
      addTearDown(repo.dispose);
      final total = repo.budget.total;
      repo.budget.expected(500000, dateKey(DateTime.now()));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: BudgetPage(repository: repo, page: 3)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Результат проверки'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('purchase-amount')),
        '100,25',
      );
      await tester.tap(find.text('Кафе'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Проверить покупку'));
      await tester.pumpAndSettle();
      final record = find.text('Записать расход');
      await tester.ensureVisible(record);
      await tester.pumpAndSettle();
      await tester.tap(record);
      await tester.pumpAndSettle();
      expect(repo.budget.total, total);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(repo.budget.total, total - 10025);
      expect(repo.budget.records('operation').last.data['category'], 'Кафе');
      expect(find.byKey(const Key('purchase-result')), findsNothing);
    },
  );

  testWidgets(
    'проверка покупки не записывает расход, изменение ввода убирает старый результат',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = fixture();
      addTearDown(repo.dispose);
      final before = repo.budget.toJson().toString();
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          home: Scaffold(body: BudgetPage(repository: repo, page: 3)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('purchase-amount')), '100');
      await tester.enterText(
        find.byKey(const Key('purchase-category')),
        'Продукты',
      );
      await tester.tap(find.text('Проверить покупку'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('purchase-result')), findsOneWidget);
      expect(repo.budget.toJson().toString(), before);
      await tester.enterText(find.byKey(const Key('purchase-amount')), 'abc');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('purchase-result')), findsNothing);
      await tester.tap(find.text('Проверить покупку'));
      await tester.pumpAndSettle();
      expect(find.text('Проверьте ввод'), findsOneWidget);
      expect(repo.budget.toJson().toString(), before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'покупка предлагает перенос лимита и применяет его только после подтверждения',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = fixture();
      addTearDown(repo.dispose);
      final month = monthKey(DateTime.now());
      repo.budget.plan(month, 5000000, {'Продукты': 10000, 'Кафе': 2000000});
      final total = repo.budget.total;
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: repo,
              builder: (_, _) => BudgetPage(repository: repo, page: 3),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('purchase-amount')), '200');
      await tester.enterText(
        find.byKey(const Key('purchase-category')),
        'Продукты',
      );
      await tester.tap(find.text('Проверить покупку'));
      await tester.pumpAndSettle();
      final proposal = find.textContaining('Из «Кафе»');
      await tester.ensureVisible(proposal);
      await tester.pumpAndSettle();
      await tester.tap(proposal);
      await tester.pumpAndSettle();
      expect(repo.budget.limits(month)['Продукты'], 10000);
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(repo.budget.limits(month)['Продукты'], 145000);
      expect(repo.budget.total, total);
      expect(find.text('В рамках текущего плана'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'обзор подтверждает актуальность и завершает неделю без изменения денег',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = fixture();
      addTearDown(repo.dispose);
      final total = repo.budget.total;
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: repo,
              builder: (_, _) => BudgetPage(repository: repo, page: 4),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Всё внесено на сегодня'));
      await tester.pumpAndSettle();
      expect(repo.budget.freshDate, dateKey(DateTime.now()));
      await tester.tap(find.text('Завершить обзор'));
      await tester.pumpAndSettle();
      expect(repo.budget.records('review'), hasLength(1));
      expect(find.text('Обзор этой недели завершён'), findsOneWidget);
      expect(repo.budget.total, total);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'настройки сохраняют анимации и соблюдают разрешение напоминаний',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = fixture();
      addTearDown(repo.dispose);
      final reminders = _Reminders();
      repo.budget.settings({'animations': true});
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: repo,
              builder: (_, _) =>
                  BudgetPage(repository: repo, page: 5, reminders: reminders),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Анимации'));
      await tester.pumpAndSettle();
      expect(repo.budget.preferences['animations'], false);
      await tester.tap(find.text('Вечернее напоминание'));
      await tester.pumpAndSettle();
      expect(repo.budget.preferences['evening'], isNot(true));
      expect(
        find.text('Уведомления отключены в системных настройках'),
        findsOneWidget,
      );
      reminders.allowed = true;
      await tester.tap(find.text('Вечернее напоминание'));
      await tester.pumpAndSettle();
      expect(repo.budget.preferences['evening'], true);
      expect(find.text('Всё в порядке — конфликтов нет'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
