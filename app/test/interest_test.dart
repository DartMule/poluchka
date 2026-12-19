import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/budget.dart';

void main() {
  late Budget b;
  late String card, id;
  setUp(() {
    b = Budget();
    card = b.account('Карта', 100000);
    id = b.account('Банк', 1000000, type: AccountType.deposit);
  });
  test('Капитализация и подтверждение фактической суммы без дублей', () {
    b.setInterest(
      id,
      const InterestTerms(
        rate: 3650,
        start: '2026-01-01',
        end: '2026-01-03',
        payout: Payout.daily,
      ),
    );
    final date = DateTime(2026, 1, 2);
    final r = b.copy().interestReport(id, date);
    expect(r.accrued, 1000);
    expect(r.income, 2001);
    expect(r.finalBalance, 1002001);
    expect(b.balance(id), 1000000);
    expect(
      () => b.confirmInterest(
        id,
        r.next!,
        995,
        '2026-01-02',
        DateTime(2026, 1, 1),
      ),
      throwsFormatException,
    );
    b.confirmInterest(id, r.next!, 995, '2026-01-02', date);
    expect(b.balance(id), 1000995);
    expect(b.income('2026-01'), 995);
    expect(b.interestReport(id, date).accrued, 0);
    expect(
      () => b.confirmInterest(id, r.next!, 995, '2026-01-02', date),
      throwsFormatException,
    );
    expect(b.interestReport(id, date).next, (amount: 1001, date: '2026-01-03'));
    b.cancelOperation(b.records('operation').single.entity);
    expect(b.interestReport(id, date).next, r.next);
  });
  test('Високосный февраль, перенос 31 числа, перечисление на карту', () {
    b.setInterest(
      id,
      InterestTerms(
        rate: 3660,
        start: '2024-01-31',
        end: '2024-03-04',
        target: card,
      ),
    );
    final date = DateTime(2024, 2, 29);
    final r = b.interestReport(id, date);
    expect(r.next, (date: '2024-02-29', amount: 29000));
    expect(r.income, 33000);
    expect(r.finalBalance, 1000000);
    b.confirmInterest(id, r.next!, 29000, '2024-02-29', date);
    expect(b.balance(card), 129000);
    expect(b.interestReport(id, date).next, (amount: 4000, date: '2024-03-04'));
  });
  test('Минимальный и ежедневный остаток учитывают движение денег', () {
    b.changeAccountType(id, AccountType.savings);
    b.operation('transfer', card, 100000, '2026-01-11', to: id);
    b.operation('transfer', id, 200000, '2026-01-21', to: card);
    for (final minimum in [true, false]) {
      b.setInterest(
        id,
        InterestTerms(rate: 3650, start: '2026-01-01', minimum: minimum),
      );
      final r = b.interestReport(id, DateTime(2026, 1, 31));
      expect(r.next!.amount, minimum ? 27000 : 30000);
    }
  });
  test('Выплата в конце срока и запрет перевода действуют в общей форме', () {
    b.setInterest(
      id,
      const InterestTerms(
        rate: 3650,
        start: '2026-01-01',
        end: '2026-02-01',
        payout: Payout.maturity,
        topUp: false,
        withdraw: false,
      ),
    );
    expect(
      () => b.operation('transfer', card, 10, '2026-01-11', to: id),
      throwsFormatException,
    );
    expect(
      () => b.operation('transfer', id, 10, '2026-01-11', to: card),
      throwsFormatException,
    );
    expect(b.interestReport(id, DateTime(2026, 1, 10)).next, (
      amount: 31000,
      date: '2026-02-01',
    ));
    b.operation('transfer', id, 1000000, '2026-02-01', to: card);
    expect(b.balance(id), 0);
  });
  test('Некорректные условия не сохраняются', () {
    for (final t in [
      const InterestTerms(rate: 100, start: '2026-01-01'),
      const InterestTerms(rate: 0, start: '2026-01-01', end: '2026-02-01'),
      const InterestTerms(rate: 500, start: '2026-02-01', end: '2026-01-01'),
    ]) {
      expect(() => b.setInterest(id, t), throwsFormatException);
    }
    expect(b.record(id).terms, isNull);
  });
}
