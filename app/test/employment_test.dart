import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

int previewAmount(Budget b, String source, String target, String month) =>
    (b.incomePreview(source, target, month).payments.single['after']
            as Map)['amount']
        as int;
void main() {
  test('годовая зарплатная база хранит полное объяснение всех месяцев', () {
    final b = Budget(), source = b.incomeSource('Работа');
    for (var month = 1; month <= 12; month++) {
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: dateKey(DateTime(2026, month, 1)),
          amount: 10000 * month,
          proration: 'calendar',
        ),
      );
    }
    b.incomeRule(
      IncomeRule(
        source: source,
        target: 'annual',
        from: '2026-01-01',
        amount: 1,
        bonusBasis: 'monthly',
        bonusRate: 1000,
      ),
    );
    b.applyIncomePreview(b.incomePreview(source, 'annual', '2026-12'));
    final d = b.expectations.single.data;
    expect(d['amount'], 78000);
    expect(d['calculation'], contains('Зарплатная база 2026-01'));
    expect(d['calculation'], contains('Зарплатная база 2026-12'));
    expect(Budget.fromJson(b.toJson()).expectations.single.data, d);
  });

  test(
    'неполный период и неоплачиваемые дни не вычитаются из премии дважды',
    () {
      final b = Budget(),
          source = b.incomeSource(
            'Работа',
            start: '2026-10-16',
            end: '2026-11-15',
          );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'quarterly',
          from: '2026-10-01',
          amount: 9200,
          prorateEmployment: true,
          effects: const {
            'vacation': IncomeEffect(),
            'sick': IncomeEffect(),
            'unpaid': IncomeEffect(mode: 'proportional', calendar: 'calendar'),
          },
        ),
      );
      b.incomeAbsence(source, 'unpaid', '2026-11-01', '2026-11-03');
      expect(previewAmount(b, source, 'quarterly', '2026-12'), 2800);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-01-01',
          amount: 30000,
        ),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'annual',
          from: '2026-01-01',
          amount: 1,
          bonusBasis: 'monthly',
          bonusRate: 1000,
          prorateEmployment: true,
        ),
      );
      final p = b.incomePreview(source, 'annual', '2026-12');
      b.applyIncomePreview(p);
      expect(b.expectations.single.data['amount'], 3048);
    },
  );

  test(
    'повышение внутри месяца, полставки, неоплачиваемые дни и предпросмотр без изменения факта',
    () {
      final b = Budget(),
          source = b.incomeSource('Работа', start: '2026-11-01'),
          account = b.account('Карта', 0);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-01',
          amount: 30000,
          proration: 'calendar',
          confirmed: true,
        ),
      );
      b.applyIncomePreview(b.incomePreview(source, 'salary', '2026-11'));
      final id = b.expectations.single.entity;
      b.operation('income', account, 10000, '2026-11-10', expected: id);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-16',
          amount: 60000,
          fraction: 5000,
          proration: 'calendar',
          confirmed: true,
          effects: const {
            'vacation': IncomeEffect(),
            'sick': IncomeEffect(),
            'unpaid': IncomeEffect(mode: 'proportional', calendar: 'calendar'),
          },
        ),
      );
      final p = b.incomePreview(source, 'salary', '2026-11');
      expect((p.payments.single['after'] as Map)['amount'], 30000);
      expect(p.explanation.join(), contains('2026-11-16 — 2026-11-30'));
      expect(b.record(id).data['amount'], 30000);
      expect(b.total, 10000);
      b.applyIncomePreview(p);
      b.incomeAbsence(
        source,
        'unpaid',
        '2026-11-20',
        '2026-11-22',
        benefit: const AbsenceBenefit(date: '2026-11-25', paid: false),
      );
      expect(b.record(id).data['amount'], 27000);
      expect(b.total, 10000);
      expect(b.expectedDifference(id), 17000);
      final restored = Budget.fromJson(b.toJson());
      restored.merge(b.events);
      expect(previewAmount(restored, source, 'salary', '2026-11'), 27000);
      final count = b.events.length;
      expect(
        () => b.incomeAbsence(
          source,
          'vacation',
          '2026-11-21',
          '2026-11-23',
          benefit: const AbsenceBenefit(date: '2026-11-19', amount: 1000),
        ),
        throwsFormatException,
      );
      expect(b.events.length, count);
    },
  );
  test(
    'повышение, рабочий календарь и независимая база премии с изменением зарплаты',
    () {
      final b = Budget(), source = b.incomeSource('Работа');
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-10-01',
          amount: 30000,
          proration: 'calendar',
        ),
      );
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-16',
          amount: 60000,
          proration: 'calendar',
        ),
      );
      expect(previewAmount(b, source, 'salary', '2026-11'), 45000);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'quarterly',
          from: '2026-10-01',
          amount: 1,
          bonusBasis: 'monthly',
          bonusRate: 1000,
        ),
      );
      expect(previewAmount(b, source, 'quarterly', '2026-12'), 13500);
      b.incomeRule(
        IncomeRule(
          source: source,
          target: 'salary',
          from: '2026-11-16',
          amount: 60000,
          proration: 'working',
        ),
      );
      // До 16-го — 15/30 календарных дней; после — 11/21 рабочих дней.
      expect(previewAmount(b, source, 'salary', '2026-11'), 46429);
    },
  );
  test('смена работы сохраняет старые выплаты и премию за прошлый период', () {
    final b = Budget(),
        old = b.incomeSource('Старая', start: '2026-10-16', end: '2026-11-15'),
        newJob = b.incomeSource('Новая', start: '2026-11-16'),
        account = b.account('Карта', 0);
    b.incomeRule(
      IncomeRule(
        source: old,
        target: 'salary',
        from: '2026-10-01',
        amount: 30000,
        proration: 'calendar',
        offset: 1,
      ),
    );
    b.incomeRule(
      IncomeRule(
        source: newJob,
        target: 'salary',
        from: '2026-11-16',
        amount: 60000,
        proration: 'calendar',
      ),
    );
    b.incomeRule(
      IncomeRule(
        source: old,
        target: 'quarterly',
        from: '2026-10-01',
        amount: 9200,
        prorateEmployment: true,
        offset: 1,
      ),
    );
    b.incomeRule(
      IncomeRule(
        source: old,
        target: 'annual',
        from: '2026-01-01',
        amount: 36500,
        prorateEmployment: false,
        offset: 3,
      ),
    );
    expect(previewAmount(b, old, 'salary', '2026-11'), 15000);
    expect(previewAmount(b, old, 'salary', '2026-12'), 0);
    expect(previewAmount(b, newJob, 'salary', '2026-11'), 30000);
    expect(previewAmount(b, old, 'quarterly', '2026-12'), 3100);
    expect(previewAmount(b, old, 'annual', '2026-12'), 36500);
    b.applyIncomePreview(b.incomePreview(old, 'quarterly', '2026-12'));
    final id = b.expectations.single.entity;
    expect(b.record(id).data['date'], '2027-01-25');
    b.operation('income', account, 1000, '2027-01-25', expected: id);
    b.incomeSource('Старая', id: old, end: '2026-11-20');
    expect(b.record(id).data['amount'], 3100);
    b.applyIncomePreview(b.incomePreview(old, 'quarterly', '2026-12'));
    expect(b.record(id).data['amount'], 3600);
    expect(b.total, 1000);
    expect(b.received(id), 1000);
    expect(b.records('incomeSource'), hasLength(2));
  });
}
