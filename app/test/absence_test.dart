import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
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
