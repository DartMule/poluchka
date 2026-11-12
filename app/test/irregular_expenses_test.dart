import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/reminders.dart';
import 'package:poluchka_app/repository.dart';

void main() {
  test(
    'пополнение не забирает чужой резерв, свой платёж финансируется один раз',
    () {
      final b = Budget();
      b.account('Карта', 10000);
      final goal = b.goal('Страховка', 10000);
      b.payment('Страховка', 6000, '2026-11-15', monthly: false, goal: goal);
      b.contribute(goal, 6000, '2026-11-12');
      expect(b.reserved(DateTime(2026, 11, 12)), 6000);
      final other = b.goal('Подарок', 5000);
      expect(
        () => b.contribute(other, 4001, '2026-11-12'),
        throwsFormatException,
      );
      b.payment('Связь', 3000, '2026-11-16', monthly: false);
      expect(
        () => b.contribute(other, 1001, '2026-11-12'),
        throwsFormatException,
      );
      b.contribute(other, 1000, '2026-11-12');
      expect(b.reserved(DateTime(2026, 11, 12)), 10000);
      expect(b.total, 10000);
    },
  );
  test('две автономные оплаты не поглощают будущие взносы после слияния', () {
    final base = Budget(), account = base.account('Карта', 100000);
    final goal = base.goal('Крупные расходы', 20000);
    base.contribute(goal, 5000, '2026-11-12');
    base.payment('Первый', 5000, '2026-11-15', monthly: false, goal: goal);
    base.payment('Второй', 5000, '2026-11-16', monthly: false, goal: goal);
    final items = base.duePayments(DateTime(2026, 11, 20));
    final a = base.copy(), b = base.copy();
    a.pay(items.first, account, 5000, '2026-11-15');
    b.pay(items.last, account, 5000, '2026-11-16');
    a.merge(b.events);
    b.merge(a.events);
    expect(a.saved(goal), 0);
    expect(b.saved(goal), 0);
    expect(a.total, 90000);
    a.contribute(goal, 3000, '2026-11-17');
    b.merge(a.events);
    a.merge(b.events);
    expect(a.saved(goal), 3000);
    expect(b.saved(goal), 3000);
    expect(a.reserved(DateTime(2026, 11, 17)), 3000);
  });
  test(
    'годовой платёж сохраняет день после короткого февраля и напоминает',
    () {
      final b = Budget();
      b.payment('Страховка', 10000, '2024-02-29', yearly: true);
      expect(b.duePayments(DateTime(2028, 2, 29)).map((p) => p['date']), [
        '2024-02-29',
        '2025-02-28',
        '2026-02-28',
        '2027-02-28',
        '2028-02-29',
      ]);
      b.settings({'payments': true});
      expect(
        reminderPlan(b, DateTime(2026, 1, 1)).single.at,
        DateTime(2026, 2, 28, 20),
      );
    },
  );

  test(
    'накопления распределяются между платежами, рекомендация пересчитывается',
    () {
      final b = Budget(), now = DateTime(2026, 11, 12);
      b.account('Карта', 100000);
      final goal = b.goal('Крупные расходы', 60000);
      b.contribute(goal, 10000, '2026-11-12');
      b.payment('Страховка', 30000, '2027-01-12', yearly: true, goal: goal);
      b.payment('Подписка', 20000, '2026-12-12', monthly: false, goal: goal);
      final plan = b.paymentPlan(now, DateTime(2027, 1, 31));
      expect(plan.map((p) => p['funded']), [10000, 0]);
      expect(plan.map((p) => p['missing']), [10000, 30000]);
      expect(plan.map((p) => p['recommended']), [5000, 10000]);
      final count = b.events.length;
      b.paymentPlan(now, DateTime(2027, 1, 31));
      expect(b.events.length, count);
      b.changePayment(plan.first, 15000, '2026-11-10');
      final overdue = b.paymentPlan(now, DateTime(2027, 1, 31)).first;
      expect(overdue['funded'], 10000);
      expect(overdue['missing'], 5000);
      expect(overdue['recommended'], 5000);
      expect(
        b.record('payment:${plan.first['key']}').data.containsKey('funded'),
        false,
      );
      expect(b.total, 100000);
    },
  );

  test(
    'дальний платёж защищает накопленное, близкий резерв не дублируется при оплате',
    () {
      final b = Budget(), now = DateTime(2026, 11, 12);
      final account = b.account('Карта', 100000);
      b.plan('2026-11', 40000, {});
      b.expected(50000, '2026-11-20');
      final goal = b.goal('Страховка', 20000);
      b.payment('Страховка', 20000, '2027-01-01', yearly: true, goal: goal);
      b.contribute(goal, 5000, '2026-11-12');
      expect(b.reserved(now), 5000);
      final distant = b.paymentPlan(now, DateTime(2027, 1, 1)).single;
      b.changePayment(distant, 20000, '2026-11-15');
      expect(b.reserved(now), 20000);
      final before = b.purchase(1000, 'Еда', now).available;
      final due = b.paymentPlan(now, DateTime(2026, 11, 20)).single;
      b.pay(due, account, 20000, '2026-11-15');
      b.pay(due, account, 20000, '2026-11-15');
      expect(b.total, 80000);
      expect(b.saved(goal), 0);
      expect(b.reserved(now), 0);
      expect(b.purchase(1000, 'Еда', now).available, before);
      expect(b.planExpenses('2026-11'), 0);
      expect(b.expenses('2026-11'), 20000);
      expect(b.duePayments(DateTime(2027, 1, 1)).single['date'], '2028-01-01');
      b.contribute(goal, 3000, '2026-11-16');
      expect(b.saved(goal), 3000);
      expect(b.reserved(now), 3000);
    },
  );

  test(
    'оплата и исправление используют резерв не больше фактической суммы',
    () {
      final b = Budget(), account = b.account('Карта', 100000);
      final goal = b.goal('Ремонт', 20000);
      b.contribute(goal, 10000, '2026-11-12');
      b.payment('Ремонт', 20000, '2026-11-15', monthly: false, goal: goal);
      final due = b.duePayments(DateTime(2026, 11, 20)).single;
      b.pay(due, account, 7000, '2026-11-15');
      expect(b.saved(goal), 3000);
      final id = b.records('operation').single.entity;
      b.contribute(goal, 2000, '2026-11-16');
      b.editOperation(id, note: 'Уточнена заметка');
      expect(b.saved(goal), 5000);
      b.editOperation(id, amount: 4000);
      expect(b.saved(goal), 8000);
      expect(b.total, 96000);
      b.editOperation(id, amount: 15000);
      expect(b.saved(goal), 0);
      expect(
        (b.record(id).data['released'] as Map).values.fold<int>(
          0,
          (sum, value) => sum + (value as int),
        ),
        12000,
      );
      expect(b.total, 85000);
      expect(
        () => b.contribute(goal, 85001, '2026-11-16'),
        throwsFormatException,
      );
    },
  );

  test(
    'существующий платёж связывается и отвязывается от цели без изменения денег',
    () {
      final b = Budget(), now = DateTime(2026, 11, 12);
      b.account('Карта', 100000);
      b.expected(50000, '2026-11-20');
      final goal = b.goal('Подарок', 10000);
      b.contribute(goal, 5000, '2026-11-12');
      b.payment('Подарок', 10000, '2026-11-15', monthly: false);
      final item = b.paymentPlan(now, DateTime(2026, 11, 20)).single;
      expect(b.reserved(now), 15000);
      b.changePayment(item, 10000, '2026-11-15', goal: goal);
      expect(b.reserved(now), 10000);
      b.changePayment(
        b.paymentPlan(now, DateTime(2026, 11, 20)).single,
        10000,
        '2026-11-15',
        clearGoal: true,
      );
      expect(b.reserved(now), 15000);
      expect(b.total, 100000);
      expect(
        () => b.payment(
          'Ошибка',
          1000,
          '2026-11-15',
          goal: item['template'] as String,
        ),
        throwsFormatException,
      );
    },
  );

  test(
    'годовой график и освобождение резерва переживают диск, выгрузку и слияние',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('poluchka-irregular-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = Repository(dir);
      repo.session = {
        'budget': 'b' * 64,
        'token': 'local',
        'server': 'http://127.0.0.1:8080',
      };
      await repo.credentials.write(
        key: 'poluchka:${dir.path}',
        value: jsonEncode(repo.session),
      );
      late String goal;
      await repo.change((b) {
        final account = b.account('Карта', 100000);
        goal = b.goal('Страховка', 20000);
        b.contribute(goal, 10000, '2026-11-12');
        b.payment('Страховка', 20000, '2026-11-15', yearly: true, goal: goal);
        final item = b
            .paymentPlan(DateTime(2026, 11, 12), DateTime(2026, 11, 20))
            .single;
        b.changePayment(item, 15000, '2026-11-16');
        b.pay(
          b.duePayments(DateTime(2026, 11, 20)).single,
          account,
          15000,
          '2026-11-16',
        );
      });
      final restarted = Repository(dir);
      await restarted.load();
      final restored = Budget.fromJson(
        restarted.budget.export('test', null)['events'] as List,
      );
      restored.merge(repo.budget.events);
      restored.merge(repo.budget.events);
      expect(restored.total, 85000);
      expect(restored.saved(goal), 0);
      expect(restored.records('operation'), hasLength(1));
      expect(
        (restored.records('operation').single.data['released'] as Map)
            .values
            .single,
        10000,
      );
      expect(
        restored.duePayments(DateTime(2026, 11, 20)).single['date'],
        '2027-11-15',
      );
    },
  );
}
