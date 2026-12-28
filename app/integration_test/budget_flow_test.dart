import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/repository.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/reminders.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'два устройства: Telegram, автономный ввод, перезапуск, синхронизация и конфликт',
    (tester) async {
      Future<void> tapVisible(Finder target) async {
        await tester.pumpAndSettle();
        if (target.hitTestable().evaluate().isEmpty) {
          await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
          await tester.pumpAndSettle();
        }
        await tester.tap(target);
      }

      debugPrint('Подготовка тестового бюджета');
      final base = await getApplicationSupportDirectory();
      final dir = await Directory(
        '${base.path}/integration-${newId()}',
      ).create(recursive: true);
      final a = Repository(Directory('${dir.path}/a')),
          c = Repository(Directory('${dir.path}/c'));
      final server = Platform.isAndroid
          ? 'http://10.0.2.2:18080'
          : 'http://127.0.0.1:18080';
      final api = Api(Uri.parse(server));
      final telegramId = DateTime.now().millisecondsSinceEpoch;
      Future<void> openSection(String label) async {
        if (['Счета', 'Настройки', 'Проверить покупку'].contains(label)) {
          await tapVisible(find.byTooltip('Профиль и настройки'));
          await tester.pumpAndSettle();
        }
        await tapVisible(find.text(label).last);
        await tester.pumpAndSettle();
      }

      Future<void> login(Repository repo) async {
        await repo.directory.create(recursive: true);
        await tester.pumpWidget(PoluchkaApp(repository: repo));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Настройки сервера'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tapVisible(find.text('Настройки сервера'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('server')), server);
        final mail = await api.post('/test-telegram-code', {
          'telegramId': telegramId,
        });
        await tester.enterText(
          find.byKey(const Key('code')),
          mail['code'] as String,
        );
        await tester.scrollUntilVisible(
          find.text('Войти'),
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tapVisible(find.text('Войти'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('spending-capacity')), findsOneWidget);
      }

      debugPrint('Вход первого клиента');
      await login(a);
      await tapVisible(find.text('Добавить счёт'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Карта');
      await tester.enterText(find.byKey(const Key('opening')), '1000,01');
      await tapVisible(find.text('Сохранить'));
      await tester.pumpAndSettle();
      await a.sync();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      debugPrint('Вход второго клиента');
      await login(c);
      expect(c.budget.total, 100001);
      await openSection('Счета');
      await api.post('/test-network', {'offline': true});
      await tapVisible(find.text('Добавить счёт'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Кошелёк');
      await tapVisible(find.text('Наличные').last);
      await tester.pumpAndSettle();
      await tapVisible(find.text('Сохранить'));
      await tester.pumpAndSettle();

      await tapVisible(find.text('Записать расход'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '100,01');
      await tester.enterText(find.byKey(const Key('category')), 'Еда');
      await tapVisible(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(c.budget.total, 90000);
      expect(tester.widget<Text>(find.byKey(const Key('total'))).data, '900 ₽');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final restarted = Repository(c.directory);
      await restarted.load();
      await tester.pumpWidget(PoluchkaApp(repository: restarted));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(const Key('total'))).data, '900 ₽');
      await openSection('Счета');

      expect(restarted.budget.records('account').length, 2);
      await tapVisible(find.text('Перевести между счетами'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '25');
      await tester.ensureVisible(find.byKey(const Key('to')));
      await tester.pumpAndSettle();
      await tapVisible(find.byKey(const Key('to')));
      await tester.pumpAndSettle();
      await tapVisible(find.text('Кошелёк').last);
      await tester.pumpAndSettle();
      await tapVisible(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(restarted.budget.total, 90000);
      await api.post('/test-network', {'offline': false});
      await restarted.sync();
      await restarted.sync();
      await a.sync();
      expect(a.budget.total, 90000);
      expect(a.budget.records('operation').length, 2);
      final id = a.budget
          .records('operation')
          .singleWhere((e) => e.data['type'] == 'expense')
          .entity;
      await a.change((b) => b.editOperation(id, amount: 20000));
      await restarted.change((b) => b.editOperation(id, amount: 30000));
      await a.sync();
      await restarted.sync();
      await a.sync();
      expect(a.budget.heads[id]!.length, 2);
      debugPrint('Переход к настройкам');
      await openSection('Настройки');
      await tapVisible(find.text('Выбрать').first);
      await tester.pumpAndSettle();
      await restarted.sync();
      await a.sync();
      expect(restarted.budget.conflicts, isEmpty);
      Future<void> tap(String text) async {
        debugPrint('Действие: $text');
        final target = find.text(text);
        if (target.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            target,
            180,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
        await tester.pumpAndSettle();
        await tapVisible(target);
        await tester.pumpAndSettle();
      }

      Future<void> fill(Map<String, String> values) async {
        for (final e in values.entries) {
          final field = find.byKey(Key(e.key));
          await tester.ensureVisible(field);
          await tester.enterText(field, e.value);
        }
        await tap('Сохранить');
      }

      final today = dateKey(DateTime.now()), month = monthKey(DateTime.now());
      await tap('Планы');
      await tap('Настроить месячный план');
      await tester.enterText(find.byKey(const Key('total')), '400');
      for (final (i, name, amount) in [
        (0, 'Дом', '200'),
        (1, 'Кафе', '80'),
        (2, 'Еда', '20'),
      ]) {
        await tap('Добавить категорию');
        await tester.enterText(find.byKey(Key('limit-name-$i')), name);
        await tester.enterText(find.byKey(Key('limit-amount-$i')), amount);
      }
      await tap('Сохранить');
      expect(restarted.budget.remaining(month), anyOf(10000, 20000));
      final incomeDay = DateTime.now().add(const Duration(days: 10));
      if (monthKey(incomeDay) != month && incomeDay.day != 1) {
        await restarted.change((b) => b.plan(monthKey(incomeDay), 10000, {}));
      }
      await tap('Добавить ожидаемый доход');
      await fill({
        'amount': '1000',
        'date': dateKey(incomeDay),
      });
      await tap('Добавить цель');
      await fill({
        'name': 'Поездка',
        'amount': '500',
        'deadline': dateKey(DateTime.now().add(const Duration(days: 90))),
      });
      final goalTile = find.byKey(
        ValueKey('goal:${restarted.budget.records('goal').single.entity}'),
      );
      await tester.ensureVisible(goalTile);
      await tapVisible(goalTile);
      await tester.pumpAndSettle();
      await fill({'amount': '10', 'date': today});
      expect(
        restarted.budget.saved(restarted.budget.records('goal').single.entity),
        1000,
      );
      await tap('Добавить платёж');
      await fill({
        'name': 'Связь',
        'amount': '20',
        'date': dateKey(DateTime.now().add(const Duration(days: 2))),
      });
      await tap('Оплатить');
      await fill({'amount': '20', 'date': today});
      expect(
        restarted.budget
            .records('operation')
            .where((o) => o.data['payment'] != null)
            .length,
        1,
      );
      await openSection('Проверить покупку');
      await tester.enterText(find.byKey(const Key('purchase-amount')), '100');
      await tester.enterText(
        find.byKey(const Key('purchase-category')),
        'Кафе',
      );
      await tap('Проверить покупку');
      expect(find.text('Не хватает лимита категории'), findsOneWidget);
      final proposal = find.textContaining('Из «Дом»');
      await tester.ensureVisible(proposal);
      await tapVisible(proposal);
      await tester.pumpAndSettle();
      await tap('Сохранить');
      expect(restarted.budget.limits(month)['Кафе'], 10000);
      expect(restarted.budget.monthPlan(month)!.data['total'], 40000);
      expect(find.text('В рамках текущего плана'), findsOneWidget);
      await tap('Обзор');
      await tap('Всё внесено на сегодня');
      await tap('Завершить обзор');
      await openSection('Счета');
      await tap('Обзор');
      expect(restarted.budget.records('review').length, 1);
      expect(
        find.textContaining('При темпе взносов за 90 дней'),
        findsOneWidget,
      );
      debugPrint('Переход к настройкам');
      await openSection('Настройки');
      await tapVisible(find.text('Анимации'));
      await tester.pumpAndSettle();
      expect(restarted.budget.preferences['animations'], false);
      final reminders = Reminders();
      await reminders.initialize();
      await reminders.update(restarted);
      expect(await reminders.plugin.pendingNotificationRequests(), isEmpty);
      try {
        await restarted.change(
          (b) => b.settings({
            'evening': true,
            'weekly': true,
            'hour': 22,
            'minute': 5,
          }),
        );
        await reminders.update(restarted);
        final permitted = await reminders.permitted();
        expect(reminders.error, permitted ? null : isNotNull);
        final scheduled = await reminders.plugin.pendingNotificationRequests();
        expect(scheduled.length, permitted ? greaterThan(1) : 0);
        await restarted.change((b) => b.settings({'hour': 23}));
        await reminders.update(restarted);
        expect(
          (await reminders.plugin.pendingNotificationRequests()).length,
          scheduled.length,
        );
        await restarted.change(
          (b) => b.settings({
            'evening': false,
            'weekly': false,
            'payments': false,
          }),
        );
        await reminders.update(restarted);
        expect(await reminders.plugin.pendingNotificationRequests(), isEmpty);
      } finally {
        await reminders.plugin.cancelAll();
      }
      await a.logout();
      await restarted.logout();
      await tester.pumpWidget(const SizedBox.shrink());
      await dir.delete(recursive: true);
    },
  );
}
