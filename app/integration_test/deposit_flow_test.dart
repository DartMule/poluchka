import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/design_system.dart';
import 'package:poluchka_app/repository.dart';
import 'package:poluchka_app/budget.dart';

class _Local extends Repository {
  _Local() : super(Directory.systemTemp) {
    session = {'budget': 'test'};
  }
  @override
  Future<void> sync() async {}
  @override
  Future<void> change(void Function(Budget) action) async {
    final copy = budget.copy();
    action(copy);
    budget = copy;
    notifyListeners();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Вклад, пополнение и снятие', (t) async {
    final repo = _Local();
    final card = repo.budget.account('Основная карта', 8000000);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: PoluchkaApp(
          repository: repo,
          initialStyle: (mode: SignalMode.original, fx: false),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> shot(String name) async {
      const tag = String.fromEnvironment('SHOTS');
      if (tag.isEmpty) return;
      await t.pumpAndSettle();
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('${Directory.systemTemp.path}/$tag-$name.png');
      await file.writeAsBytes(data!.buffer.asUint8List());
      debugPrint('DEPSHOT ${file.path}');
      image.dispose();
    }

    Future<void> tap(Finder f) async {
      await t.ensureVisible(f.last);
      await t.pumpAndSettle();
      await t.tap(f.last);
      await t.pumpAndSettle();
    }

    Finder field(String id) => find.byKey(Key(id));
    Future<void> enter(String id, String value) async {
      await t.ensureVisible(field(id));
      await t.pumpAndSettle();
      await t.enterText(field(id), value);
      await t.pumpAndSettle();
    }

    await tap(find.byTooltip('Профиль и настройки'));
    await tap(find.text('Счета'));
    await tap(find.text('Добавить счёт'));
    await enter('name', 'Отпуск');
    await shot('types');
    await tap(find.text('Вклад'));
    await shot('create');
    await tap(find.text('Сохранить'));
    final id = repo.budget.savingsAccounts.single.entity;
    await shot('accounts');
    await tap(field('deposit:$id'));
    await enter('amount', '15000');
    await shot('add');
    await tap(find.text('Пополнить'));
    expect(repo.budget.balance(id), 1500000);
    expect(repo.budget.balance(card), 6500000);
    await tap(field('withdraw:$id'));
    await tap(find.text('Вся сумма'));
    expect(find.text('15 000,00'), findsOneWidget);
    await enter('amount', '16000');
    expect(find.textContaining('Доступно только'), findsOneWidget);
    await enter('amount', '2500,50');
    await shot('withdraw');
    await tap(find.text('Снять'));
    expect(repo.budget.balance(id), 1249950);
    expect(repo.budget.balance(card), 6750050);
    expect(repo.budget.total, 8000000);
    await t.ensureVisible(field('total'));
    await t.pumpAndSettle();
    await shot('result');
    await tap(find.text('Отпуск'));
    await shot('edit');
    expect(find.text('12 499,50'), findsOneWidget);
    await tap(find.text('Отмена'));
    await tap(find.text('Добавить счёт'));
    await tap(find.text('Вклад'));
    await enter('name', 'Резерв');
    await enter('opening', '100000');
    await tap(field('interest'));
    await enter('rate', '12');
    await enter('start', '2026-11-01');
    await enter('end', '2027-02-28');
    await enter('day', '30');
    await t.ensureVisible(field('rate'));
    await shot('terms');
    await tap(find.text('Сохранить'));
    final deposit = repo.budget.savingsAccounts.last.entity;
    final report = repo.budget.interestReport(deposit, DateTime.now());
    expect(report.next, (amount: 95342, date: '2026-11-30'));
    expect(repo.budget.balance(deposit), 10000000);
    await t.ensureVisible(field('account:$deposit'));
    await shot('forecast');
    await tap(find.text('Подтвердить зачисление'));
    expect(find.text('953,42'), findsOneWidget);
    await shot('confirm');
    await tap(find.text('Сохранить'));
    expect(repo.budget.balance(deposit), 10095342);
    expect(repo.budget.income('2026-11'), 95342);
    expect(repo.budget.everydayTotal, 6750050);
    expect(
      repo.budget.interestReport(deposit, DateTime.now()).next?.date,
      '2026-12-30',
    );
    await t.ensureVisible(field('account:$deposit'));
    await shot('paid');
    await tap(field('terms:$deposit'));
    await shot('settings');
    await tap(find.text('Отмена'));
    await tap(find.text('Добавить счёт'));
    await tap(find.text('Накопительный'));
    await enter('name', 'Копилка');
    await enter('opening', '36500');
    await tap(field('interest'));
    await enter('rate', '10');
    await enter('start', '2026-11-01');
    await tap(find.text('На ежедневный остаток'));
    await tap(find.textContaining('На минимум за месяц'));
    await tap(find.textContaining('На этот счёт'));
    await tap(find.text('Основная карта'));
    await tap(field('withdraw'));
    await t.ensureVisible(field('rate'));
    await shot('savings');
    await tap(find.text('Сохранить'));
    final savings = repo.budget.savingsAccounts.last.entity;
    expect(repo.budget.interestReport(savings, DateTime.now()).next, (
      amount: 29000,
      date: '2026-11-30',
    ));
    await t.ensureVisible(field('account:$savings'));
    await shot('minimum');
    await tap(field('confirm:$savings'));
    await enter('amount', '289,98');
    await enter('date', '2026-12-01');
    await shot('adjust');
    await tap(find.text('Сохранить'));
    expect(repo.budget.balance(savings), 3650000);
    expect(repo.budget.balance(card), 6750050 + 28998);
    expect(repo.budget.income('2026-12'), 28998);
    await t.pumpWidget(const SizedBox.shrink());
    repo.dispose();
  });
}
