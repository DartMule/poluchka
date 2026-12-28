part of 'budget.dart';

const forecastScenarios = {
  'none': 'Без премий',
  'confirmed': 'С подтверждёнными премиями',
  'all': 'Со всеми ожидаемыми премиями',
};

class CashDay {
  final String date;
  final int incoming, outgoing, payment;
  final int? balance, available;
  final List<String> reasons;
  CashDay(
    this.date,
    this.incoming,
    this.outgoing,
    this.balance,
    this.available,
    this.reasons, [
    this.payment = 0,
  ]);
}

class CashForecast {
  final List<CashDay> days;
  final List<Revision> incomes;
  final List<String> problems;
  final Map<String, String> dates;
  CashForecast(this.days, this.incomes, this.problems, [this.dates = const {}]);
  CashDay? get firstGap =>
      days.where((e) => e.available != null && e.available! < 0).firstOrNull;
}

extension CashPlanning on Budget {
  CashForecast cashForecast(
    DateTime now,
    DateTime through, {
    String scenario = 'confirmed',
    int purchaseCost = 0,
    int extraCost = 0,
    int delayDays = 0,
  }) {
    if (!forecastScenarios.containsKey(scenario) ||
        delayDays < 0 ||
        delayDays > 31 ||
        extraCost < 0 ||
        extraCost > maxMoney ||
        purchaseCost < 0 ||
        purchaseCost > maxMoney) {
      throw const FormatException('Проверьте сценарий и стоимость покупки');
    }
    bool included(Revision e) {
      final bonus = ['quarterly', 'annual'].contains(e.data['target']);
      return bonus
          ? scenario != 'none' &&
                (scenario == 'all' || e.data['confirmed'] != false)
          : e.data['confirmed'] != false;
    }

    final start = parseDate(dateKey(now)), end = parseDate(dateKey(through));
    if (end.isBefore(start) || end.difference(start).inDays > 366) {
      throw const FormatException('Горизонт календаря — от 1 до 367 дней');
    }
    final problems = <String>[...receiptProblems];
    if (conflicts.isNotEmpty || bufferOverlap) {
      problems.add('Разрешите конфликты и пересечение резервов');
    }
    final next = nextIncome(start);
    final dates = <String, String>{};
    String effective(Revision e) {
      final original = e.data['date'] as String;
      return dates[e.entity] = next != null && dateKey(next) == original
          ? dateKey(DateTime(next.year, next.month, next.day + delayDays))
          : original;
    }

    final incomes = expectations
        .where(
          (e) =>
              e.data['closed'] != true &&
              e.data['suppressed'] != true &&
              included(e) &&
              expectedDifference(e.entity) > 0 &&
              effective(e).compareTo(dateKey(end)) <= 0,
        )
        .toList();
    final due = <String, List<Map<String, dynamic>>>{},
        incoming = <String, List<Revision>>{};
    for (final e in incomes) {
      final date = dates[e.entity]!;
      if (date.compareTo(dateKey(start)) < 0) {
        problems.add('Задержано ${e.data['date']}: уточните дату ${e.entity}');
        continue;
      }
      (incoming[date] ??= []).add(e);
    }
    for (final p in paymentPlan(start, end)) {
      if ((p['date'] as String).compareTo(dateKey(end)) > 0) continue;
      final date = (p['date'] as String).compareTo(dateKey(start)) < 0
          ? dateKey(start)
          : p['date'] as String;
      (due[date] ??= []).add(p);
    }
    int cash = everydayTotal - purchaseCost - extraCost;
    int protected =
        records('goal').fold<int>(0, (sum, e) => sum + saved(e.entity)) +
        max(0, bufferTarget - (bufferGoal == null ? 0 : saved(bufferGoal!)));
    final days = <CashDay>[];
    var month = '', plan = 0, count = 1, elapsed = 0;
    var known = problems.where((p) => !p.startsWith('Задержано')).isEmpty;
    for (
      var date = start;
      !date.isAfter(end);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      final key = dateKey(date),
          reasons = <String>[
            if (date == start && extraCost > 0)
              'Дополнительно сегодня сверх плана ${rub(extraCost)}',
            if (date == start && purchaseCost > 0)
              'Покупка сегодня ${rub(purchaseCost)}; месячный план уменьшен на ту же сумму',
          ];
      if (month != monthKey(date)) {
        month = monthKey(date);
        elapsed = 0;
        count = DateTime(date.year, date.month + 1, 0).day - date.day + 1;
        if (monthPlan(month) == null) {
          known = false;
          problems.add('Нет месячного плана на $month');
        }
        plan = monthPlan(month) == null
            ? 0
            : max(
                0,
                remaining(month) -
                    (month == monthKey(start) ? purchaseCost : 0),
              );
      }
      var added = 0;
      for (final e in incoming[key] ?? <Revision>[]) {
        final amount = expectedDifference(e.entity);
        added += amount;
        reasons.add(
          '+ ${rub(amount)} · ${e.data['target'] == null
              ? e.data['absence'] == null
                    ? 'поступление'
                    : 'выплата за отсутствие'
              : incomeTargets[e.data['target']]} · ${e.data['calculation'] ?? e.entity}',
        );
      }
      cash += added;
      var spent =
          (plan * (elapsed + 1) + count - 1) ~/ count -
          (plan * elapsed + count - 1) ~/ count;
      elapsed++;
      final everyday = spent;
      if (spent > 0) reasons.add('Повседневный план ${rub(spent)}');
      for (final p in due[key] ?? <Map<String, dynamic>>[]) {
        spent += p['amount'] as int;
        protected -= p['funded'] as int;
        reasons.add(
          '${p['name']}: ${rub(p['amount'] as int)}; освобождён резерв ${rub(p['funded'] as int)}',
        );
      }
      cash -= spent;
      if (protected > 0) {
        reasons.add('Защищено целями и подушкой ${rub(protected)}');
      }
      days.add(
        CashDay(
          key,
          added,
          spent,
          known ? cash : null,
          known ? cash - protected : null,
          reasons,
          spent - everyday,
        ),
      );
    }
    return CashForecast(days, incomes, problems, dates);
  }
}
