part of 'budget.dart';

class SalaryAmount {
  final int net;
  final bool confirmed;
  final List<String> explanation;
  SalaryAmount(this.net, this.confirmed, this.explanation);
}

extension EmploymentPlanning on Budget {
  SalaryAmount salaryAmount(
    String source,
    DateTime month, {
    bool absences = true,
    bool employment = true,
    bool atStart = false,
  }) {
    final start = DateTime(month.year, month.month, 1),
        end = DateTime(month.year, month.month + 1, 1);
    final versions =
        records('incomeRule')
            .where(
              (e) => e.data['source'] == source && e.data['target'] == 'salary',
            )
            .map((e) => IncomeRule.fromJson(e.data))
            .toList()
          ..sort((a, b) => a.from.compareTo(b.from));
    if (versions.isEmpty) {
      throw const FormatException('Нет зарплатной базы источника');
    }
    final data = record(source).data, notes = <String>[];
    final first = data['start'] as String?, last = data['end'] as String?;
    final groups = <IncomeRule, List<DateTime>>{};
    for (
      var date = start;
      date.isBefore(end);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      final key = dateKey(date);
      if (employment &&
          ((first != null && key.compareTo(first) < 0) ||
              (last != null && key.compareTo(last) > 0))) {
        continue;
      }
      final applicable = versions
          .where((r) => r.from.compareTo(dateKey(atStart ? start : date)) <= 0)
          .toList();
      final rule = applicable.isEmpty
          ? (!employment ? versions.first : null)
          : applicable.last;
      if (rule == null || !rule.enabled) continue;
      (groups[rule] ??= []).add(date);
    }
    var net = 0, confirmed = true;
    final allAbsences = records(
      'incomeAbsence',
    ).where((e) => e.data['source'] == source).toList();
    for (final group in groups.entries) {
      final rule = group.key, dates = group.value;
      var denominator = 0, eligible = 0;
      for (
        var date = start;
        date.isBefore(end);
        date = DateTime(date.year, date.month, date.day + 1)
      ) {
        if (rule.proration != 'working' || rule.working(date)) denominator++;
      }
      for (final date in dates) {
        if (rule.proration != 'working' || rule.working(date)) eligible++;
      }
      if (denominator == 0) {
        throw const FormatException('Нет расчётных дней зарплаты');
      }
      final full = rule.round(rule.amount, rule.fraction, 10000);
      final originalNet = rule.gross
          ? rule.round(full, 10000 - rule.deduction, 10000)
          : full;
      var gross = rule.round(full, eligible, denominator), netChange = 0;
      if (absences) {
        for (final type in absenceTypes.keys) {
          final effect = rule.effects[type] ?? const IncomeEffect(),
              keys = <String>{};
          var effectDays = 0;
          for (
            var date = start;
            date.isBefore(end);
            date = DateTime(date.year, date.month, date.day + 1)
          ) {
            if (effect.calendar == 'calendar' || rule.working(date)) {
              effectDays++;
            }
          }
          for (final date in dates) {
            final key = dateKey(date);
            if (effect.calendar == 'working' && !rule.working(date)) continue;
            for (final item in allAbsences.where(
              (e) => e.data['type'] == type,
            )) {
              if ((item.data['start'] as String).compareTo(key) <= 0 &&
                  (item.data['end'] as String).compareTo(key) >= 0) {
                keys.add(key);
                if ((item.data['benefit'] as Map?)?['provisional'] == true) {
                  confirmed = false;
                }
              }
            }
          }
          if (effect.mode == 'none' || keys.isEmpty) continue;
          if (effectDays == 0) {
            throw const FormatException('Нет расчётных дней отсутствия');
          }
          final delta = effect.mode == 'manual'
              ? rule.round(effect.amount, eligible, denominator)
              : -rule.round(
                  effect.basis == 'gross' ? full : originalNet,
                  keys.length * effect.rate,
                  effectDays * 10000,
                );
          if (effect.basis == 'gross') {
            gross += delta;
          } else {
            netChange += delta;
          }
          notes.add(
            '${absenceTypes[type]}: ${keys.length}/$effectDays дней, поправка ${rub(delta)}',
          );
        }
      }
      final value = max(
        0,
        (rule.gross
                ? rule.round(max(0, gross), 10000 - rule.deduction, 10000)
                : gross) +
            netChange,
      );
      net += value;
      confirmed = confirmed && rule.confirmed;
      notes.add(
        '${dateKey(dates.first)} — ${dateKey(dates.last)}: оклад ${rub(rule.amount)}, ставка ${rule.fraction / 100}%, $eligible/$denominator ${rule.proration == 'working' ? 'рабочих' : 'календарных'} дней, на руки ${rub(value)}; округление ${incomeRoundings[rule.rounding]}; график — последние условия месяца',
      );
    }
    if (net > maxMoney) {
      throw const FormatException('Итог зарплаты превышает допустимую сумму');
    }
    return SalaryAmount(net, confirmed, notes);
  }
}
