import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  test(
    'подушка защищена вместе с обязательствами и не мешает записать расход',
    () {
      final b = Budget(), now = DateTime(2026, 11, 12);
      final account = b.account('Карта', 100000);
      final goal = b.goal('Поездка', 10000);
      b.contribute(goal, 10000, '2026-11-12');
      b.expected(50000, '2026-11-12');
      b.payment('Связь', 5000, '2026-11-13', monthly: false);
      b.plan('2026-11', 100000, {});
      b.configureBuffer(30000);
      expect(b.reserved(now), 45000);
      expect(b.bufferFunded(now), 30000);
      expect(b.purchase(55000, 'Еда', now).allowed, true);
      expect(
        b.purchase(55001, 'Еда', now).reasons,
        contains('Покупка нарушает защищённую финансовую подушку'),
      );
      b.operation('expense', account, 60000, '2026-11-12', category: 'Еда');
      expect(b.total, 40000);
      expect(b.bufferMissing(now), 5000);
      b.configureBuffer(0);
      expect(b.reserved(now), 15000);
      expect(b.bufferMissing(now), 0);
    },
  );
  test(
    'связь с целью учитывается один раз и позволяет пополнить её из защищённых денег',
    () {
      final b = Budget(), now = DateTime(2026, 11, 12);
      b.account('Карта', 100000);
      final goal = b.goal('Подушка', 30000);
      b.contribute(goal, 10000, '2026-11-12');
      b.configureBuffer(30000, goal: goal);
      expect(b.reserved(now), 30000);
      b.contribute(goal, 20000, '2026-11-12');
      expect(b.saved(goal), 30000);
      expect(b.reserved(now), 30000);
      expect(
        () => b.payment('Связь', 1000, '2026-11-13', goal: goal),
        throwsFormatException,
      );
      b.configureBuffer(20000, goal: goal);
      expect(b.reserved(now), 30000);
      b.configureBuffer(0);
      expect(b.reserved(now), 30000);
      expect(b.bufferGoal, null);
      expect(b.total, 100000);
    },
  );
  test('при нехватке денег другие назначения имеют приоритет', () {
    final b = Budget(),
        account = b.account('Карта', 10000),
        now = DateTime(2026, 11, 12);
    final goal = b.goal('Лечение', 5000);
    b.contribute(goal, 5000, '2026-11-12');
    b.configureBuffer(20000);
    expect(b.bufferFunded(now), 5000);
    expect(b.bufferMissing(now), 15000);
    b.operation('expense', account, 8000, '2026-11-12', category: 'Еда');
    expect(b.bufferFunded(now), 0);
    expect(b.bufferMissing(now), 20000);
    expect(b.saved(goal), 5000);
  });
  test(
    'календарь точно распределяет план и не вычитает резерв оплаченного платежа дважды',
    () {
      final b = Budget(), now = DateTime(2026, 11, 29);
      final account = b.account('Карта', 10000);
      final goal = b.goal('Связь', 1000);
      b.contribute(goal, 1000, '2026-11-29');
      b.payment('Связь', 1000, '2026-11-30', monthly: false, goal: goal);
      b.plan('2026-11', 6000, {});
      b.expected(50000, '2026-12-02');
      b.configureBuffer(3000);
      expect(b.bufferCalendar(now).last.balance, null);
      expect(b.bufferCalendar(now).last.note, contains('2026-12'));
      b.plan('2026-12', 2000, {});
      final calendar = b.bufferCalendar(now);
      expect(calendar.map((e) => e.date), [
        '2026-11-29',
        '2026-11-30',
        '2026-12-01',
      ]);
      expect(calendar.map((e) => e.balance), [7000, 3000, 2935]);
      expect(calendar.map((e) => e.missing), [0, 0, 65]);
      b.pay(b.duePayments(now).single, account, 1000, '2026-11-30');
      expect(b.bufferCalendar(now).last.balance, 2935);
      expect(b.bufferCalendar(now).last.missing, 65);
      expect(b.total, 9000);
    },
  );
  test('календарь ограничен 30 днями и точен до копейки', () {
    final b = Budget(), now = DateTime(2026, 11, 1);
    b.account('Карта', 10000);
    b.plan('2026-11', 1001, {});
    b.configureBuffer(5000);
    final count = b.events.length;
    final calendar = b.bufferCalendar(now);
    expect(calendar, hasLength(30));
    expect(calendar.last.balance, 8999);
    expect(b.events.length, count);
    b.expected(50000, '2026-11-01');
    expect(b.bufferCalendar(now), isEmpty);
  });
  test(
    'пересечение резервов после слияния видно и исправляется без изменения денег',
    () {
      final base = Budget(), now = DateTime(2026, 11, 12);
      base.account('Карта', 100000);
      base.plan('2026-11', 10000, {});
      base.expected(50000, '2026-11-20');
      final goal = base.goal('Резерв', 20000);
      final a = base.copy(), b = base.copy();
      a.configureBuffer(20000, goal: goal);
      b.payment('Связь', 1000, '2026-11-13', monthly: false, goal: goal);
      a.merge(b.events);
      expect(a.bufferOverlap, true);
      expect(a.purchase(100, 'Еда', now).available, null);
      expect(a.bufferCalendar(now).single.balance, null);
      expect(() => a.configureBuffer(20000, goal: goal), throwsFormatException);
      a.configureBuffer(20000);
      final restored = Budget.fromJson(
        a.export('test', null)['events'] as List,
      );
      restored.merge(a.events);
      expect(restored.bufferOverlap, false);
      expect(restored.bufferTarget, 20000);
      expect(restored.bufferGoal, null);
      expect(restored.total, 100000);
      expect(() => restored.configureBuffer(-1), throwsFormatException);
      expect(
        () => restored.configureBuffer(maxMoney + 1),
        throwsFormatException,
      );
    },
  );
}
