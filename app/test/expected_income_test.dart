import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/repository.dart';

void main() {
  test(
    'выплаты частями, исправление и отмена связи сохраняют реальные деньги',
    () {
      final b = Budget(), account = b.account('Карта', 1000);
      final expected = b.expected(10000, '2026-11-15');
      final first = b.operation('income', account, 4000, '2026-11-12');
      b.linkIncome(first, expected);
      final second = b.operation(
        'income',
        account,
        3000,
        '2026-11-13',
        expected: expected,
      );
      expect(b.total, 8000);
      expect(b.income('2026-11'), 7000);
      expect(b.received(expected), 7000);
      expect(b.expectedDifference(expected), 3000);
      expect(
        b.expectedStatus(b.record(expected), DateTime(2026, 11, 14)),
        'Получено частично',
      );
      expect(b.receivedIncomes(expected).map((e) => e.data['date']), [
        '2026-11-12',
        '2026-11-13',
      ]);
      b.editOperation(first, amount: 8000, date: '2026-11-14');
      expect(b.received(expected), 11000);
      expect(b.expectedDifference(expected), -1000);
      expect(
        b.expectedStatus(b.record(expected), DateTime(2026, 11, 14)),
        'Переплата',
      );
      expect(b.nextIncome(DateTime(2026, 11, 14)), null);
      b.linkIncome(second, null);
      expect(b.received(expected), 8000);
      expect(b.total, 12000);
      expect(b.income('2026-11'), 11000);
      b.expected(12000, '2026-11-16', id: expected);
      expect(b.received(expected), 8000);
      expect(b.expectedDifference(expected), 4000);
      expect(b.nextIncome(DateTime(2026, 11, 14)), DateTime(2026, 11, 16));
      b.expected(8000, '2026-11-16', id: expected);
      expect(
        b.expectedStatus(b.record(expected), DateTime(2026, 11, 14)),
        'Получено',
      );
      expect(b.nextIncome(DateTime(2026, 11, 14)), null);
    },
  );

  test('задержка, перенос и закрытие остатка меняют только ожидания', () {
    final b = Budget(), account = b.account('Карта', 100000);
    final expected = b.expected(10000, '2026-11-12');
    b.expected(20000, '2026-11-20');
    b.operation('income', account, 4000, '2026-11-12', expected: expected);
    final today = DateTime(2026, 11, 13);
    expect(
      b.expectedStatus(b.record(expected), today),
      'Задержано — уточните дату',
    );
    expect(b.nextIncome(today), DateTime(2026, 11, 20));
    b.expected(10000, '2026-11-16', id: expected);
    expect(b.nextIncome(today), DateTime(2026, 11, 16));
    b.expected(10000, '2026-11-16', id: expected, closed: true);
    b.expected(10000, '2026-11-17', id: expected);
    expect(b.expectedStatus(b.record(expected), today), 'Закрыто');
    expect(b.expectedDifference(expected), 6000);
    expect(b.nextIncome(today), DateTime(2026, 11, 20));
    b.expected(10000, '2026-11-17', id: expected, closed: false);
    expect(b.nextIncome(today), DateTime(2026, 11, 17));
    expect(b.total, 104000);
    expect(b.income('2026-11'), 4000);
  });

  test('проверка покупки использует только непогашенные открытые ожидания', () {
    final b = Budget(), account = b.account('Карта', 100000);
    b.plan('2026-11', 40000, {});
    final expected = b.expected(10000, '2026-11-15');
    b.expected(10000, '2026-11-20');
    b.operation('income', account, 10000, '2026-11-14', expected: expected);
    expect(
      b.purchase(1000, 'Еда', DateTime(2026, 11, 14)).horizon,
      '2026-11-20',
    );
    expect(b.total, 110000);
  });

  test('неверные связи отклоняются до изменения журнала', () {
    final b = Budget(), account = b.account('Карта', 0);
    final expected = b.expected(1000, '2026-11-15');
    final expense = b.operation(
      'expense',
      account,
      100,
      '2026-11-12',
      category: 'Еда',
    );
    final count = b.events.length;
    expect(() => b.linkIncome(expense, expected), throwsFormatException);
    expect(
      () => b.operation(
        'expense',
        account,
        100,
        '2026-11-12',
        category: 'Еда',
        expected: expected,
      ),
      throwsFormatException,
    );
    expect(
      () =>
          b.operation('income', account, 100, '2026-11-12', expected: account),
      throwsFormatException,
    );
    expect(b.events.length, count);
  });

  test(
    'автономные связи сохраняются на диске, в выгрузке и при повторном слиянии',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final directory = await Directory.systemTemp.createTemp(
        'poluchka-expected-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final repo = Repository(directory);
      final session = {
        'budget': 'a' * 64,
        'token': 'local',
        'server': 'http://127.0.0.1:8080',
      };
      repo.session = session;
      await repo.credentials.write(
        key: 'poluchka:${directory.path}',
        value:
            '{"budget":"${session['budget']}","token":"local","server":"http://127.0.0.1:8080"}',
      );
      late String expected, income;
      await repo.change((b) {
        final account = b.account('Карта', 0);
        expected = b.expected(10000, '2026-11-15');
        income = b.operation(
          'income',
          account,
          4000,
          '2026-11-12',
          expected: expected,
        );
      });
      final other = repo.budget.copy();
      other.editOperation(income, amount: 5000);
      await repo.change((b) {
        b.expected(10000, '2026-11-16', id: expected, closed: true);
        b.merge(other.events);
        b.merge(other.events);
      });
      final restarted = Repository(directory);
      await restarted.load();
      expect(restarted.budget.total, 5000);
      expect(restarted.budget.received(expected), 5000);
      expect(restarted.budget.record(expected).data['closed'], true);
      final restored = Budget.fromJson(
        restarted.budget.export('test', null)['events'] as List,
      );
      restored.merge(repo.budget.events);
      expect(restored.received(expected), 5000);
      expect(restored.expectedDifference(expected), 5000);
      expect(restored.records('operation'), hasLength(1));
    },
  );
}
