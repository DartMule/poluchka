import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  test(
    'независимые премии: зарплатная база, коэффициент, выплата в следующем году',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа'),
          account = b.account('Карта', 0);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-01-01',
          amount: 10000,
        ),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 20000,
        ),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'quarterly',
          from: '2026-10-01',
          amount: 1,
          bonusBasis: 'monthly',
          bonusRate: 5000,
          factor: 8000,
          offset: 1,
        ),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'annual',
          from: '2026-01-01',
          amount: 1,
          bonusBasis: 'start',
          bonusRate: 1000,
          offset: 3,
        ),
      );
      final p = b.incomePreview(source, 'quarterly', '2026-11');
      expect(p.problems, isEmpty);
      expect((p.payments.single['after'] as Map)['amount'], 20000);
      expect((p.payments.single['after'] as Map)['date'], '2027-01-25');
      expect(
        (b.incomePreview(source, 'annual', '2026-12').payments.single['after']
            as Map)['amount'],
        12000,
      );
      b.applyIncomePreview(p);
      final id = b.expectations.single.entity;
      b.operation('income', account, 5000, '2027-01-26', expected: id);
      b.expected(15000, '2027-02-01', id: id, confirmed: true);
      b.applyIncomePreview(b.incomePreview(source, 'quarterly', '2026-12'));
      expect(b.expectedDifference(id), 10000);
      expect(b.total, 5000);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'quarterly',
          from: '2026-10-01',
          amount: 10000,
          factor: 0,
        ),
      );
      b.resetIncomeOverride(id);
      expect(b.record(id).data['suppressed'], true);
      expect(b.received(id), 5000);
      expect(b.expectations, hasLength(1));
    },
  );
  test(
    'нет зарплатной базы — объяснение; отключённая премия не требует базы',
    () {
      final b = Budget(), source = b.incomeSource('Работа');
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'annual',
          from: '2026-01-01',
          amount: 1,
          bonusBasis: 'monthly',
        ),
      );
      expect(
        b.incomePreview(source, 'annual', '2026-12').problems.single,
        contains('Нет зарплатной базы'),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'annual',
          from: '2026-01-01',
          amount: 1,
          bonusBasis: 'monthly',
          enabled: false,
        ),
      );
      expect(
        (b.incomePreview(source, 'annual', '2026-12').payments.single['after']
            as Map)['amount'],
        0,
      );
    },
  );
}
