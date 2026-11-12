import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  test(
    'выгрузка сохраняет связи, все виды денег и неразрешённые версии без секретов',
    () {
      final b = Budget(),
          card = b.account('Карта', 100000),
          cash = b.account('Наличные', 0, cash: true);
      final expense = b.operation(
        'expense',
        card,
        10000,
        '2026-11-06',
        category: 'Еда',
      );
      b.operation('income', card, 20000, '2026-11-06');
      b.operation('transfer', card, 5000, '2026-11-06', to: cash);
      b.reconcile(card, 103000, '2026-11-06', note: 'Сверка');
      b.plan('2026-11', 40000, {'Еда': 20000});
      final goal = b.goal('Поездка', 20000, deadline: '2027-01-01');
      b.contribute(goal, 3000, '2026-11-06');
      b.payment('Связь', 1000, '2026-11-08', monthly: false);
      b.expected(100000, '2026-11-15');
      b.confirmFresh(DateTime(2026, 11, 6));
      b.completeReview(DateTime(2026, 11, 6));
      b.settings({'animations': false});
      final a = b.copy(), c = b.copy();
      a.editOperation(expense, note: 'Версия A');
      c.editOperation(expense, note: 'Версия B');
      b.merge(a.events);
      b.merge(c.events);
      final file = b.export('budget', null),
          restored = Budget.fromJson(file['events'] as List);
      expect(file['moneyUnit'], 'kopeck');
      expect(file.containsKey('token'), false);
      expect(restored.total, 108000);
      expect(restored.balance(cash), 5000);
      expect(restored.expenses('2026-11'), 12000);
      expect(restored.income('2026-11'), 20000);
      expect(restored.saved(goal), 3000);
      expect(restored.reserved(DateTime(2026, 11, 6)), 4000);
      expect(restored.limits('2026-11')['Еда'], 20000);
      expect(restored.heads[expense]!.length, 2);
      expect(restored.records('review').length, 1);
      expect(restored.preferences['animations'], false);
      expect(restored.freshDate, null);
      expect(b.total, 108000);
    },
  );
  test(
    'слишком длинный текст не попадает в необратимую очередь синхронизации',
    () {
      final b = Budget(), account = b.account('Карта', 10000);
      expect(
        () => b.operation(
          'expense',
          account,
          100,
          '2026-11-06',
          category: 'Еда',
          note: 'я' * 2001,
        ),
        throwsFormatException,
      );
      expect(b.records('operation'), isEmpty);
    },
  );
  test(
    'точная доступность учитывает повседневный план до дохода, без лимита категории',
    () {
      final b = Budget();
      b.account('Карта', 20000);
      b.plan('2026-11', 40000, {});
      b.expected(99999999, '2026-11-16');
      expect(b.purchase(6666, 'Еда', DateTime(2026, 11, 6)).available, 6666);
      expect(b.purchase(6666, 'Еда', DateTime(2026, 11, 6)).allowed, true);
      expect(b.purchase(6667, 'Еда', DateTime(2026, 11, 6)).allowed, false);
    },
  );
  test(
    'исправление счёта и месяца заменяет прежнее влияние, доход — реальные деньги',
    () {
      final b = Budget(),
          card = b.account('Карта', 10000),
          cash = b.account('Наличные', 0, cash: true);
      final op = b.operation(
        'expense',
        card,
        1000,
        '2026-11-06',
        category: 'Еда',
      );
      b.editOperation(
        op,
        account: cash,
        amount: 2000,
        date: '2026-12-01',
        category: 'Кафе',
      );
      expect(b.balance(card), 10000);
      expect(b.balance(cash), -2000);
      expect(b.expenses('2026-11'), 0);
      expect(b.expenses('2026-12', 'Кафе'), 2000);
      b.operation('income', cash, 3001, '2026-12-02');
      expect(b.balance(cash), 1001);
      expect(b.income('2026-12'), 3001);
    },
  );
  test('ежемесячный платёж сохраняет исходный день после короткого месяца', () {
    final b = Budget();
    b.payment('Платёж', 1000, '2027-01-31');
    expect(
      b.duePayments(DateTime(2027, 3, 31)).map((e) => e['date']).toList(),
      ['2027-01-31', '2027-02-28', '2027-03-31'],
    );
  });
  test('доход сегодня не заменяет отсутствующий план в первый день месяца', () {
    final b = Budget();
    b.account('Карта', 100000);
    b.expected(100000, '2026-11-01');
    expect(b.purchase(1000, 'Еда', DateTime(2026, 11, 1)).available, null);
  });
  test(
    'оплата обязательства не уменьшает повседневный план и доступность повторно',
    () {
      final b = Budget(),
          now = DateTime(2026, 11, 6),
          account = b.account('Карта', 100000);
      b.plan('2026-11', 40000, {});
      b.expected(100000, '2026-11-10');
      b.payment('Связь', 10000, '2026-11-08', monthly: false);
      final before = b.purchase(1000, 'Еда', now).available;
      b.pay(
        b.duePayments(DateTime(2026, 11, 10)).single,
        account,
        10000,
        '2026-11-08',
      );
      expect(b.remaining('2026-11'), 40000);
      expect(b.purchase(1000, 'Еда', now).available, before);
      expect(b.expenses('2026-11'), 10000);
    },
  );
  test('переполнение и дробные копейки отклоняются', () {
    expect(() => money('184467440737095516.17'), throwsFormatException);
    expect(() => money('1.001'), throwsFormatException);
    expect(money('0.01'), 1);
  });
  test('расход, исправление и перевод сохраняют точность и реальные итоги', () {
    final b = Budget();
    final card = b.account('Карта', money('1000,01'));
    final cash = b.account('Наличные', 0, cash: true);
    final expense = b.operation(
      'expense',
      card,
      10001,
      '2026-11-06',
      category: 'Еда',
    );
    b.operation('transfer', card, 20000, '2026-11-06', to: cash);
    expect(b.balance(card), 70000);
    expect(b.balance(cash), 20000);
    expect(b.expenses('2026-11'), 10001);
    b.editOperation(expense, amount: 5001);
    expect(b.total, 95000);
    expect(b.expenses('2026-11'), 5001);
    expect(b.income('2026-11'), 0);
  });
  test('резервы и ожидаемый доход не создают денег и не вычитаются дважды', () {
    final b = Budget(), today = DateTime(2026, 11, 6);
    final card = b.account('Карта', 100000);
    final goal = b.goal('Поездка', 50000, deadline: '2027-01-01');
    b.contribute(goal, 10000, '2026-11-06');
    b.expected(200000, '2026-11-15');
    b.payment('Связь', 5000, '2026-11-10', monthly: false);
    expect(b.total, 100000);
    expect(b.reserved(today), 15000);
    final due = b.duePayments(today.add(const Duration(days: 20))).single;
    b.pay(due, card, 5000, '2026-11-10');
    b.pay(due, card, 5000, '2026-11-10');
    expect(b.total, 95000);
    expect(b.reserved(today), 10000);
    expect(b.total - b.reserved(today), 85000);
    expect(b.income('2026-11'), 0);
    expect(b.recommended(goal, today), 13334);
  });
  test('сверка и её уточнение сохраняют деньги, расходы и происхождение', () {
    final b = Budget(), a = b.account('Карта', 100000);
    final adjustment = b.reconcile(
      a,
      90000,
      '2026-11-06',
      note: 'Сверка с банком',
    );
    expect(b.expenses('2026-11', 'Неразобранное'), 10000);
    b.clarify(adjustment, 'Еда');
    expect(b.total, 90000);
    expect(b.expenses('2026-11'), 10000);
    b.reconcile(a, 95000, '2026-11-06');
    expect(b.total, 95000);
    expect(b.income('2026-11'), 0);
    expect(b.events.length, 4);
  });
  test('лимиты вложены в план, перенос требует явной команды', () {
    final b = Budget();
    b.account('Карта', 100000);
    b.plan('2026-11', 40000, {'Кафе': 8000, 'Еда': 20000});
    b.expected(500000, '2026-11-10');
    final before = b.toJson().length;
    expect(b.purchase(9000, 'Кафе', DateTime(2026, 11, 6)).allowed, false);
    expect(b.toJson().length, before);
    b.reallocate('2026-11', 'Еда', 'Кафе', 1000);
    expect(b.monthPlan('2026-11')!.data['total'], 40000);
    expect(b.purchase(9000, 'Кафе', DateTime(2026, 11, 6)).allowed, true);
    expect(b.limits('2026-11')['Еда'], 19000);
    expect(b.monthPlan('2026-12'), null);
    expect(b.total, 100000);
  });
  test(
    'прогноз ограничивает обеспеченность, границы месяцев и отсутствие дохода',
    () {
      final b = Budget();
      b.account('Карта', 20000);
      b.plan('2026-11', 40000, {'Кафе': 15000});
      expect(b.purchase(1000, 'Кафе', DateTime(2026, 11, 6)).available, null);
      b.expected(99999999, '2026-12-02');
      expect(b.purchase(1000, 'Кафе', DateTime(2026, 11, 6)).available, null);
      b.plan('2026-12', 40000, {});
      final result = b.purchase(1000, 'Кафе', DateTime(2026, 11, 6));
      expect(result.allowed, false);
      expect(result.available, 0);
      expect(
        result.reasons,
        contains('Не хватает на повседневные расходы до дохода'),
      );
      expect(b.total, 20000);
    },
  );
  test(
    'две автономные правки сохраняются до выбора, повторная доставка не возвращает конфликт',
    () {
      final base = Budget(), account = base.account('Карта', 100000);
      final expense = base.operation(
        'expense',
        account,
        1000,
        '2026-11-06',
        category: 'Еда',
      );
      final a = base.copy(), c = base.copy();
      a.editOperation(expense, amount: 2000);
      c.editOperation(expense, amount: 3000);
      a.merge(c.events);
      expect(a.heads[expense]!.length, 2);
      expect(a.expenses('2026-11'), anyOf(2000, 3000));
      expect(a.purchase(100, 'Еда', DateTime(2026, 11, 6)).available, null);
      final restarted = Budget.fromJson(a.toJson());
      restarted.resolve(expense, c.record(expense).id);
      restarted.merge(a.events);
      restarted.merge(c.events);
      expect(restarted.conflicts, isEmpty);
      expect(restarted.total, 97000);
      c.merge(restarted.events);
      expect(c.total, 97000);
    },
  );
  test(
    'актуальность привязана к проверенным операциям, обзоры не обнуляются',
    () {
      final b = Budget(), a = b.account('Карта', 100000);
      b.confirmFresh(DateTime(2026, 11, 6));
      expect(b.freshDate, '2026-11-06');
      b.operation('expense', a, 100, '2026-11-01', category: 'Еда');
      expect(b.freshDate, null);
      b.completeReview(DateTime(2026, 11, 6));
      b.completeReview(DateTime(2026, 11, 7));
      b.completeReview(DateTime(2026, 11, 27));
      expect(b.records('review').length, 2);
      final exported = b.export('test', null);
      expect(exported['version'], 1);
      expect(exported.containsKey('token'), false);
      expect(Budget.fromJson(exported['events'] as List).total, 99900);
    },
  );
}
