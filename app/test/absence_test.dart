import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  test(
    'больничный: предварительное окончание, процент, пределы и продление частей',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа'),
          account = b.account('Карта', 0);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-12-01',
          amount: 31000,
          confirmed: true,
          effects: const {
            'vacation': IncomeEffect(),
            'sick': IncomeEffect(mode: 'proportional', calendar: 'calendar'),
          },
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-12'));
      final id = b.incomeAbsence(
        source,
        'sick',
        '2026-12-30',
        '2027-01-03',
        benefit: const AbsenceBenefit(
          date: '2027-01-10',
          daily: 1000,
          rate: 6000,
          minimum: 2000,
          maximum: 5000,
          provisional: true,
          confirmed: true,
          parts: [
            {'date': '2027-01-10', 'amount': 1000},
            {'date': '2027-01-20', 'amount': 0},
          ],
        ),
      );
      expect(b.record('absencepay:$id:1').data['amount'], 2000);
      expect(b.record('absencepay:$id:0').data['confirmed'], false);
      expect(
        b.expectations
            .firstWhere((e) => e.data['source'] == source)
            .data['confirmed'],
        false,
      );
      b.operation(
        'income',
        account,
        500,
        '2027-01-11',
        expected: 'absencepay:$id:0',
      );
      b.incomeAbsence(
        source,
        'sick',
        '2026-12-30',
        '2027-01-10',
        id: id,
        benefit: const AbsenceBenefit(
          date: '2027-01-10',
          daily: 1000,
          rate: 8000,
          maximum: 5000,
          confirmed: true,
          parts: [
            {'date': '2027-01-10', 'amount': 1000},
            {'date': '2027-01-25', 'amount': 0},
          ],
        ),
      );
      expect(b.record('absencepay:$id:1').data['amount'], 4000);
      expect(b.record('absencepay:$id:1').data['date'], '2027-01-25');
      expect(b.received('absencepay:$id:0'), 500);
      expect(b.total, 500);
      expect(b.expectations, hasLength(3));
      expect(
        const AbsenceBenefit(
          date: '2026-01-01',
          daily: 1000,
          rate: 0,
          minimum: 300,
        ).total('2026-01-01', '2026-01-01'),
        300,
      );
      final count = b.events.length;
      expect(
        () => b.incomeAbsence(
          source,
          'sick',
          '2026-12-30',
          '2027-01-10',
          id: id,
          benefit: const AbsenceBenefit(
            date: '2027-01-10',
            amount: 100,
            parts: [
              {'date': '2027-01-10', 'amount': 200},
            ],
          ),
        ),
        throwsFormatException,
      );
      expect(b.events.length, count);
      final restored = Budget.fromJson(b.toJson());
      restored.merge(b.events);
      expect(restored.expectations, hasLength(3));
    },
  );

  test(
    'отпускные до отпуска, переход года, правка и отмена сохраняют факт',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа'),
          account = b.account('Карта', 0);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-12-01',
          amount: 31000,
          effects: const {
            'vacation': IncomeEffect(
              mode: 'proportional',
              calendar: 'calendar',
            ),
            'sick': IncomeEffect(),
          },
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-12'));
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2027-01'));
      const benefit = AbsenceBenefit(
        date: '2026-12-20',
        daily: 1000,
        excluded: ['2027-01-01'],
      );
      final id = b.incomeAbsence(
        source,
        'vacation',
        '2026-12-28',
        '2027-01-04',
        benefit: benefit,
      );
      expect(b.record('absencepay:$id:0').data['amount'], 7000);
      expect(
        b.expectations
            .where((e) => e.data['source'] == source)
            .map((e) => e.data['amount']),
        [27000, 27000],
      );
      b.operation(
        'income',
        account,
        3000,
        '2026-12-20',
        expected: 'absencepay:$id:0',
      );
      b.incomeAbsence(
        source,
        'vacation',
        '2026-12-28',
        '2027-01-04',
        id: id,
        benefit: benefit,
        cancelled: true,
      );
      expect(b.total, 3000);
      expect(b.record('absencepay:$id:0').data['suppressed'], true);
      expect(b.expectations, hasLength(3));
      expect(
        b.expectations
            .where((e) => e.data['source'] == source)
            .map((e) => e.data['amount']),
        [31000, 31000],
      );
      b.incomeAbsence(
        source,
        'vacation',
        '2027-01-01',
        '2027-01-04',
        id: id,
        benefit: benefit,
      );
      expect(b.record('absencepay:$id:0').data['amount'], 3000);
      expect(b.expectations, hasLength(3));
      final restored = Budget.fromJson(b.toJson());
      expect(restored.received('absencepay:$id:0'), 3000);
    },
  );
  test('неоплачиваемый отпуск, пересечения и независимые премии', () {
    final b = Budget(), source = b.incomeSource('Работа');
    for (final target in incomeTargets.keys) {
      b.incomeRule(
        IncomeRule(
          source: source,
          target: target,
          from: target == 'annual'
              ? '2026-01-01'
              : target == 'quarterly'
              ? '2026-10-01'
              : '2026-11-01',
          amount: 30000,
          effects: {
            'vacation': IncomeEffect(
              mode: target == 'quarterly' ? 'none' : 'proportional',
              calendar: 'calendar',
            ),
            'sick': const IncomeEffect(),
          },
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, target, '2026-11'));
    }
    final id = b.incomeAbsence(
      source,
      'vacation',
      '2026-11-10',
      '2026-11-12',
      benefit: const AbsenceBenefit(date: '2026-11-05', paid: false),
    );
    expect(b.record('absencepay:$id:0').data['amount'], 0);
    expect(
      (b.incomePreview(source, 'quarterly', '2026-11').payments.single['after']
          as Map)['amount'],
      30000,
    );
    final count = b.events.length;
    expect(
      () => b.incomeAbsence(
        source,
        'sick',
        '2026-11-11',
        '2026-11-15',
        benefit: const AbsenceBenefit(date: '2026-11-20', amount: 1000),
      ),
      throwsFormatException,
    );
    expect(b.events.length, count);
    expect(
      (b.incomePreview(source, 'salary', '2026-11').payments.single['after']
          as Map)['amount'],
      27000,
    );
  });
}
