import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';
import 'package:poluchka_app/repository.dart';

void main() {
  test(
    'сброс одной ручной правки не применяет новый расчёт остальных выплат',
    () {
      final b = Budget(), source = b.incomeSource('Работа');
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
          payments: const {5: 5000, 20: 5000},
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      final first = b.expectations.first.entity,
          second = b.expectations.last.entity;
      b.expected(4000, '2026-11-05', id: first);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 12000,
          payments: const {5: 5000, 20: 5000},
        ),
      );
      b.resetIncomeOverride(first);
      expect(b.record(first).data['amount'], 6000);
      expect(b.record(second).data['amount'], 5000);
    },
  );
  test(
    'малые суммы распределяются без потери копейки, пустой рабочий календарь объясняется',
    () {
      final b = Budget(), source = b.incomeSource('Работа');
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 1,
          payments: const {1: 3400, 2: 3300, 3: 3300},
          rounding: 'ceil',
        ),
      );
      final p = b.incomePreview(source, 'salary', '2026-11');
      expect(p.payments.map((e) => (e['after'] as Map)['amount']), [1, 0, 0]);
      b.applyIncomePreview(p);
      expect(
        b.expectations.where((e) => e.data['suppressed'] == true),
        hasLength(2),
      );
      b.incomeAbsence(source, 'vacation', '2026-11-01', '2026-11-30');
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
          holidays: [
            for (var day = 1; day <= 30; day++)
              dateKey(DateTime(2026, 11, day)),
          ],
          effects: const {
            'vacation': IncomeEffect(mode: 'proportional'),
            'sick': IncomeEffect(),
          },
        ),
      );
      expect(
        b.incomePreview(source, 'salary', '2026-11').problems.single,
        contains('Нет расчётных дней'),
      );
    },
  );
  test(
    'база до удержаний и доли выплат сохраняют точные копейки без реальных денег',
    () {
      final b = Budget(), source = b.incomeSource('Работа');
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 100001,
          gross: true,
          deduction: 1300,
          payments: const {5: 4000, 20: 6000},
        ),
      );
      final preview = b.incomePreview(source, 'salary', '2026-11');
      expect(preview.problems, isEmpty);
      expect(preview.payments.map((e) => (e['after'] as Map)['amount']), [
        34800,
        52201,
      ]);
      expect(b.expectations, isEmpty);
      b.applyIncomePreview(preview);
      expect(b.total, 0);
      expect(b.income('2026-11'), 0);
      expect(b.nextIncome(DateTime(2026, 11, 1)), null);
      final count = b.events.length;
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      expect(b.events.length, count);
      final item = b.expectations.first;
      b.expected(
        item.data['amount'] as int,
        item.data['date'] as String,
        id: item.entity,
        confirmed: true,
      );
      expect(b.nextIncome(DateTime(2026, 11, 1)), DateTime(2026, 11, 5));
    },
  );
  test('шесть зависимостей отпуска и больничного настраиваются независимо', () {
    final b = Budget(), source = b.incomeSource('Работа');
    b.incomeAbsence(source, 'vacation', '2026-11-01', '2026-11-10');
    b.incomeAbsence(source, 'sick', '2026-11-11', '2026-11-15');
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'salary',
        from: '2026-11-01',
        amount: 90000,
        effects: const {
          'vacation': IncomeEffect(mode: 'proportional', calendar: 'calendar'),
          'sick': IncomeEffect(
            mode: 'proportional',
            calendar: 'calendar',
            rate: 5000,
          ),
        },
      ),
    );
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'quarterly',
        from: '2026-10-01',
        amount: 90000,
        effects: const {
          'vacation': IncomeEffect(),
          'sick': IncomeEffect(mode: 'manual', basis: 'net', amount: -1000),
        },
      ),
    );
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'annual',
        from: '2026-01-01',
        amount: 120000,
        effects: const {
          'vacation': IncomeEffect(mode: 'proportional', calendar: 'calendar'),
          'sick': IncomeEffect(),
        },
      ),
    );
    int amount(String target) =>
        (b.incomePreview(source, target, '2026-11').payments.single['after']
                as Map)['amount']
            as int;
    expect(amount('salary'), 52500);
    expect(amount('quarterly'), 89000);
    expect(amount('annual'), 116712);
  });
  test('рабочие дни, исключения и перенос дат видны в расчёте', () {
    final b = Budget(), source = b.incomeSource('Работа');
    b.incomeAbsence(source, 'vacation', '2026-11-01', '2026-11-07');
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'salary',
        from: '2026-01-01',
        amount: 21000,
        holidays: const ['2026-11-02'],
        workdays: const ['2026-11-07'],
        payments: const {1: 10000},
        shift: 'previous',
        effects: const {
          'vacation': IncomeEffect(mode: 'proportional'),
          'sick': IncomeEffect(),
        },
      ),
    );
    final p = b.incomePreview(source, 'salary', '2026-11');
    expect((p.payments.single['after'] as Map)['amount'], 16000);
    expect((p.payments.single['after'] as Map)['date'], '2026-10-30');
    expect(p.explanation.any((e) => e.contains('5/21')), true);
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'salary',
        from: '2027-01-01',
        amount: 21000,
        payments: const {31: 10000},
        shift: 'next',
      ),
    );
    expect(
      (b.incomePreview(source, 'salary', '2027-02').payments.single['after']
          as Map)['date'],
      '2027-03-01',
    );
  });
  test(
    'новые правила сохраняют предыдущие периоды и фактически полученные выплаты',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа'),
          account = b.account('Карта', 0);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
          confirmed: true,
        ),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-12-01',
          amount: 12000,
          confirmed: true,
        ),
      );
      expect(
        (b.incomePreview(source, 'salary', '2026-11').payments.single['after']
            as Map)['amount'],
        10000,
      );
      expect(
        (b.incomePreview(source, 'salary', '2026-12').payments.single['after']
            as Map)['amount'],
        12000,
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      final id = b.expectations.single.entity;
      b.operation('income', account, 4000, '2026-11-20', expected: id);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 11000,
          confirmed: true,
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      expect(b.expectations, hasLength(1));
      expect(b.expectedDifference(id), 7000);
      expect(b.total, 4000);
      expect(b.income('2026-11'), 4000);
      expect(b.records('incomeRule'), hasLength(2));
    },
  );
  test('ручные сумма и дата сохраняются, сброс требует явного выбора', () {
    final b = Budget(), source = b.incomeSource('Работа');
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'salary',
        from: '2026-11-01',
        amount: 10000,
        confirmed: true,
      ),
    );
    b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
    final id = b.expectations.single.entity;
    b.expected(8000, '2026-11-27', id: id);
    final version = b.record(id).id;
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'salary',
        from: '2026-11-01',
        amount: 12000,
        confirmed: true,
      ),
    );
    final p = b.incomePreview(source, 'salary', '2026-11');
    expect(p.payments.single['manual'], true);
    expect(p.payments.single['computed'], 12000);
    b.applyIncomePreview(p);
    expect(b.record(id).id, version);
    expect(b.record(id).data['date'], '2026-11-27');
    b.resetIncomeOverride(id);
    expect(b.record(id).data['amount'], 12000);
    expect(b.record(id).data['date'], '2026-11-25');
    expect(b.record(id).data['manual'], false);
  });
  test(
    'изменение графика не дублирует ожидания и защищает выплаченный период',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа'),
          account = b.account('Карта', 0);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
          payments: const {5: 5000, 20: 5000},
          confirmed: true,
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
          payments: const {25: 10000},
          confirmed: true,
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      expect(
        b.expectations.where((e) => e.data['suppressed'] != true),
        hasLength(1),
      );
      expect(b.expectations, hasLength(3));
      final active = b.expectations.firstWhere(
        (e) => e.data['suppressed'] != true,
      );
      b.operation(
        'income',
        account,
        3000,
        '2026-11-25',
        expected: active.entity,
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
          payments: const {26: 10000},
          confirmed: true,
        ),
      );
      final p = b.incomePreview(source, 'salary', '2026-11'),
          count = b.events.length;
      expect(p.problems, isNotEmpty);
      expect(() => b.applyIncomePreview(p), throwsFormatException);
      expect(b.events.length, count);
      expect(b.total, 3000);
    },
  );
  test(
    'пересечения, отсутствующие правила и устаревший предпросмотр требуют исправления',
    () {
      final b = Budget(), source = b.incomeSource('Работа');
      expect(b.incomePreview(source, 'salary', '2026-11').problems, isNotEmpty);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
        ),
      );
      final p = b.incomePreview(source, 'salary', '2026-11');
      b.incomeSource('Новый работодатель');
      expect(() => b.applyIncomePreview(p), throwsFormatException);
      b.incomeAbsence(source, 'vacation', '2026-11-01', '2026-11-05');
      final sick = b.incomeAbsence(source, 'sick', '2026-11-03', '2026-11-07');
      expect(
        b.incomePreview(source, 'salary', '2026-11').problems.single,
        contains('Пересечение'),
      );
      b.incomeAbsence(
        source,
        'sick',
        '2026-11-03',
        '2026-11-07',
        id: sick,
        cancelled: true,
      );
      expect(b.incomePreview(source, 'salary', '2026-11').problems, isEmpty);
    },
  );
  test(
    'нулевая выплата исключается, большие суммы не переполняются и циклы запрещены',
    () {
      final b = Budget(), source = b.incomeSource('Работа');
      b.incomeAbsence(source, 'vacation', '2026-11-01', '2026-11-30');
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 10000,
          effects: const {
            'vacation': IncomeEffect(
              mode: 'proportional',
              calendar: 'calendar',
            ),
            'sick': IncomeEffect(),
          },
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      final item = b.expectations.single;
      expect(item.data['amount'], 0);
      expect(item.data['suppressed'], true);
      expect(b.nextIncome(DateTime(2026, 11, 1)), null);
      b.expected(5000, '2026-11-25', id: item.entity, confirmed: true);
      expect(b.nextIncome(DateTime(2026, 11, 1)), DateTime(2026, 11, 25));
      const rule = IncomeRule(
        source: 'x',
        target: 'annual',
        from: '2026-01-01',
        amount: maxMoney,
      );
      expect(rule.round(maxMoney, 365 * 10000, 365 * 10000), maxMoney);
      expect(
        () => b.incomeRule(
          IncomeRule(
            source: source,
            target: 'salary',
            from: '2026-11-01',
            amount: 10000,
            effects: const {
              'vacation': IncomeEffect(),
              'salary': IncomeEffect(),
            },
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => b.incomeRule(
          IncomeRule(
            source: source,
            target: 'salary',
            from: '2026-11-15',
            amount: 10000,
          ),
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'план источника сохраняется на диске, в выгрузке и после автономного слияния',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('poluchka-income-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = Repository(dir);
      repo.session = {
        'budget': 'c' * 64,
        'token': 'local',
        'server': 'http://127.0.0.1:8080',
      };
      await repo.credentials.write(
        key: 'poluchka:${dir.path}',
        value: jsonEncode(repo.session),
      );
      late String source;
      await repo.change((b) {
        source = b.incomeSource('Работа');
        b.incomeRule(
          IncomeRule(
            source: source,
            target: 'salary',
            from: '2026-11-01',
            amount: 10000,
          ),
        );
        b.incomeAbsence(source, 'vacation', '2026-11-01', '2026-11-03');
        b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      });
      final restarted = Repository(dir);
      await restarted.load();
      final restored = Budget.fromJson(
        restarted.budget.export('test', null)['events'] as List,
      );
      restored.merge(repo.budget.events);
      restored.merge(repo.budget.events);
      expect(restored.records('incomeSource'), hasLength(1));
      expect(restored.records('incomeRule'), hasLength(1));
      expect(restored.records('incomeAbsence'), hasLength(1));
      expect(restored.expectations, hasLength(1));
      expect(restored.nextIncome(DateTime(2026, 11, 1)), null);
      expect(restored.total, 0);
    },
  );
}
