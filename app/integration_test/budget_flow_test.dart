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
    'два устройства: почта, автономный ввод, перезапуск, синхронизация и конфликт',
    (tester) async {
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
      final email = 'flutter-${newId()}@example.com';
      Future<void> login(Repository repo) async {
        await repo.directory.create(recursive: true);
        await tester.pumpWidget(PoluchkaApp(repository: repo));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('server')), server);
        await tester.enterText(find.byKey(const Key('email')), email);
        await tester.tap(find.text('Получить код'));
        await tester.pumpAndSettle();
        final mail = await api.post('/test-mail', {'email': email});
        await tester.enterText(
          find.byKey(const Key('code')),
          mail['code'] as String,
        );
        await tester.tap(find.text('Войти'));
        await tester.pumpAndSettle();
        expect(find.text('Добавить счёт'), findsOneWidget);
      }

      await login(a);
      await tester.tap(find.text('Добавить счёт'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Карта');
      await tester.enterText(find.byKey(const Key('opening')), '1000,01');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      await a.sync();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await login(c);
      expect(c.budget.total, 100001);
      await api.post('/test-network', {'offline': true});
      await tester.tap(find.text('Добавить счёт'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('name')), 'Кошелёк');
      await tester.tap(find.byKey(const Key('kind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Наличные').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Записать расход'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '100,01');
      await tester.enterText(find.byKey(const Key('category')), 'Еда');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(find.text('Всего 900,00 ₽'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final restarted = Repository(c.directory);
      await restarted.load();
      await tester.pumpWidget(PoluchkaApp(repository: restarted));
      await tester.pumpAndSettle();
      expect(find.text('Всего 900,00 ₽'), findsOneWidget);

      expect(restarted.budget.records('account').length, 2);
      await tester.tap(find.text('Перевести между счетами'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '25');
      await tester.ensureVisible(find.byKey(const Key('to')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('to')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Кошелёк').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сохранить'));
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
      await tester.tap(find.text('Настройки'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Выбрать').first);
      await tester.tap(find.text('Выбрать').first);
      await tester.pumpAndSettle();
      await restarted.sync();
      await a.sync();
      expect(restarted.budget.conflicts, isEmpty);
      Future<void> tap(String text) async {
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
        await tester.tap(target);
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
      await fill({
        'month': month,
        'total': '400',
        'limits': 'Дом=200; Кафе=80; Еда=20',
      });
      expect(restarted.budget.remaining(month), anyOf(10000, 20000));
      await tap('Добавить ожидаемый доход');
      await fill({
        'amount': '1000',
        'date': dateKey(DateTime.now().add(const Duration(days: 10))),
      });
      await tap('Добавить цель');
      await fill({
        'name': 'Поездка',
        'amount': '500',
        'deadline': dateKey(DateTime.now().add(const Duration(days: 90))),
      });
      final goalTile = find.textContaining('Поездка:');
      await tester.ensureVisible(goalTile);
      await tester.tap(goalTile);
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
      await tap('Покупка');
      await tester.enterText(find.byKey(const Key('purchase-amount')), '100');
      await tester.enterText(
        find.byKey(const Key('purchase-category')),
        'Кафе',
      );
      await tap('Проверить покупку');
      expect(find.text('Не хватает лимита категории'), findsOneWidget);
      final proposal = find.textContaining('Из «Дом»');
      await tester.ensureVisible(proposal);
      await tester.tap(proposal);
      await tester.pumpAndSettle();
      await tap('Сохранить');
      expect(restarted.budget.limits(month)['Кафе'], 10000);
      expect(restarted.budget.monthPlan(month)!.data['total'], 40000);
      expect(find.text('В рамках текущего плана'), findsOneWidget);
      await tap('Обзор');
      await tap('Всё внесено на сегодня');
      await tap('Завершить обзор');
      await tap('Счета');
      await tap('Обзор');
      expect(restarted.budget.records('review').length, 1);
      expect(
        find.textContaining('обзоров 1, пополнений целей 1'),
        findsOneWidget,
      );
      await tap('Настройки');
      await tester.tap(find.text('Анимации'));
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
