part of 'budget.dart';

const incomeTargets = {
  'salary': 'Зарплата',
  'quarterly': 'Квартальная премия',
  'annual': 'Годовая премия',
};
const incomeModes = {
  'none': 'не влияет',
  'proportional': 'пропорциональное уменьшение',
  'manual': 'ручная поправка',
};
const incomeRoundings = {
  'floor': 'вниз',
  'nearest': 'до ближайшей, половина вверх',
  'ceil': 'вверх',
};
const absenceTypes = {
  'vacation': 'Отпуск',
  'sick': 'Больничный',
  'unpaid': 'Неоплачиваемые дни',
};

class IncomeEffect {
  final String mode, basis, calendar;
  final int rate, amount;
  const IncomeEffect({
    this.mode = 'none',
    this.basis = 'gross',
    this.calendar = 'working',
    this.rate = 10000,
    this.amount = 0,
  });
  factory IncomeEffect.fromJson(Map data) => IncomeEffect(
    mode: data['mode'] as String,
    basis: data['basis'] as String,
    calendar: data['calendar'] as String,
    rate: data['rate'] as int,
    amount: data['amount'] as int,
  );
  Map<String, dynamic> toJson() => {
    'mode': mode,
    'basis': basis,
    'calendar': calendar,
    'rate': rate,
    'amount': amount,
  };
  void validate() {
    if (!['none', 'proportional', 'manual'].contains(mode) ||
        !['gross', 'net'].contains(basis) ||
        !['calendar', 'working'].contains(calendar) ||
        rate < 0 ||
        rate > 10000 ||
        amount.abs() > maxMoney) {
      throw const FormatException(
        'Проверьте способ влияния, базу, календарь и сумму поправки',
      );
    }
  }
}

class IncomeRule {
  final String source, target, from, rounding, shift;
  final int amount, deduction, offset;
  final bool gross, confirmed, enabled;
  final String bonusBasis;
  final int bonusRate, factor;
  final String proration, employmentCalendar;
  final int fraction;
  final bool prorateEmployment;
  final Map<int, int> payments;
  final List<int> weekdays;
  final List<String> holidays, workdays;
  final Map<String, IncomeEffect> effects;
  const IncomeRule({
    required this.source,
    required this.target,
    required this.from,
    required this.amount,
    this.proration = 'period',
    this.fraction = 10000,
    this.prorateEmployment = false,
    this.employmentCalendar = 'calendar',
    this.enabled = true,
    this.bonusBasis = 'fixed',
    this.bonusRate = 10000,
    this.factor = 10000,
    this.gross = false,
    this.deduction = 0,
    this.offset = 0,
    this.rounding = 'nearest',
    this.shift = 'none',
    this.confirmed = false,
    this.payments = const {25: 10000},
    this.weekdays = const [1, 2, 3, 4, 5],
    this.holidays = const [],
    this.workdays = const [],
    this.effects = const {
      'vacation': IncomeEffect(),
      'sick': IncomeEffect(),
      'unpaid': IncomeEffect(),
    },
  });
  factory IncomeRule.fromJson(Map d) => IncomeRule(
    proration: d['proration'] as String? ?? 'period',
    fraction: d['fraction'] as int? ?? 10000,
    prorateEmployment: d['prorateEmployment'] as bool? ?? false,
    employmentCalendar: d['employmentCalendar'] as String? ?? 'calendar',
    enabled: d['enabled'] as bool? ?? true,
    bonusBasis: d['bonusBasis'] as String? ?? 'fixed',
    bonusRate: d['bonusRate'] as int? ?? 10000,
    factor: d['factor'] as int? ?? 10000,
    source: d['source'] as String,
    target: d['target'] as String,
    from: d['from'] as String,
    amount: d['amount'] as int,
    gross: d['gross'] as bool,
    deduction: d['deduction'] as int,
    offset: d['offset'] as int,
    rounding: d['rounding'] as String,
    shift: d['shift'] as String,
    confirmed: d['confirmed'] as bool,
    payments: {
      for (final e in (d['payments'] as Map).entries)
        int.parse(e.key as String): e.value as int,
    },
    weekdays: List<int>.from(d['weekdays'] as List),
    holidays: List<String>.from(d['holidays'] as List),
    workdays: List<String>.from(d['workdays'] as List),
    effects: {
      'unpaid': const IncomeEffect(),
      for (final e in (d['effects'] as Map).entries)
        e.key as String: IncomeEffect.fromJson(e.value as Map),
    },
  );
  Map<String, dynamic> toJson() => {
    'proration': proration,
    'fraction': fraction,
    'prorateEmployment': prorateEmployment,
    'employmentCalendar': employmentCalendar,
    'enabled': enabled,
    'bonusBasis': bonusBasis,
    'bonusRate': bonusRate,
    'factor': factor,
    'source': source,
    'target': target,
    'from': from,
    'amount': amount,
    'gross': gross,
    'deduction': deduction,
    'offset': offset,
    'rounding': rounding,
    'shift': shift,
    'confirmed': confirmed,
    'payments': {for (final e in payments.entries) '${e.key}': e.value},
    'weekdays': weekdays,
    'holidays': holidays,
    'workdays': workdays,
    'effects': {for (final e in effects.entries) e.key: e.value.toJson()},
  };
  void validate() {
    final date = parseDate(from);
    if (!['fixed', 'start', 'monthly'].contains(bonusBasis) ||
        bonusRate < 0 ||
        bonusRate > 10000 ||
        factor < 0 ||
        factor > 10000 ||
        (target == 'salary' && (bonusBasis != 'fixed' || factor != 10000)) ||
        (bonusBasis != 'fixed' && gross)) {
      throw const FormatException(
        'База премии — фиксированная или зарплата на руки; коэффициенты 0–100%, зарплата без коэффициента премии',
      );
    }
    if (!['period', 'calendar', 'working'].contains(proration) ||
        fraction < 0 ||
        fraction > 10000 ||
        !['calendar', 'working'].contains(employmentCalendar)) {
      throw const FormatException(
        'Проверьте ставку и календарь пропорционального расчёта',
      );
    }
    if (!incomeTargets.containsKey(target) ||
        (dateKey(incomePeriod(target, date).$1) != from &&
            (target != 'salary' || proration == 'period'))) {
      throw const FormatException(
        'Правила действуют с первого дня расчётного месяца, квартала или года',
      );
    }
    if (amount <= 0 ||
        amount > maxMoney ||
        deduction < 0 ||
        deduction > 10000 ||
        offset < 0 ||
        offset > 12 ||
        !['floor', 'nearest', 'ceil'].contains(rounding) ||
        !['none', 'previous', 'next'].contains(shift)) {
      throw const FormatException(
        'Проверьте базу, удержания, сдвиг выплаты и округление',
      );
    }
    if (payments.isEmpty ||
        payments.keys.any((d) => d < 1 || d > 31) ||
        payments.values.any((v) => v <= 0 || v > 10000) ||
        payments.values.fold<int>(0, (sum, v) => sum + v) != 10000) {
      throw const FormatException('Даты выплат: дни 1–31, доли в сумме 100%');
    }
    if (weekdays.isEmpty ||
        weekdays.toSet().length != weekdays.length ||
        weekdays.any((d) => d < 1 || d > 7) ||
        holidays.toSet().length != holidays.length ||
        workdays.toSet().length != workdays.length ||
        holidays.length > 730 ||
        workdays.length > 730 ||
        holidays.any(workdays.contains)) {
      throw const FormatException(
        'Проверьте рабочую неделю и исключения календаря',
      );
    }
    for (final date in [...holidays, ...workdays]) {
      parseDate(date);
    }
    if (effects.length < 2 ||
        effects.length > 3 ||
        effects.keys.any((key) => !absenceTypes.containsKey(key)) ||
        !effects.containsKey('vacation') ||
        !effects.containsKey('sick')) {
      throw const FormatException(
        'Зависимости разрешены от отпуска, больничного и неоплачиваемых дней; циклы запрещены',
      );
    }
    for (final effect in effects.values) {
      effect.validate();
    }
  }

  bool working(DateTime date) =>
      workdays.contains(dateKey(date)) ||
      (weekdays.contains(date.weekday) && !holidays.contains(dateKey(date)));
  int round(int value, int numerator, int denominator) {
    final product = BigInt.from(value.abs()) * BigInt.from(numerator),
        divisor = BigInt.from(denominator);
    final adjustment = rounding == 'ceil'
        ? divisor - BigInt.one
        : rounding == 'nearest'
        ? divisor ~/ BigInt.two
        : BigInt.zero;
    final result = (product + adjustment) ~/ divisor;
    if (result > BigInt.from(maxMoney)) {
      throw const FormatException('Результат превышает допустимую сумму');
    }
    return result.toInt() * (value < 0 ? -1 : 1);
  }
}

(DateTime, DateTime) incomePeriod(String target, DateTime date) {
  final month = target == 'annual'
      ? 1
      : target == 'quarterly'
      ? ((date.month - 1) ~/ 3) * 3 + 1
      : date.month;
  final length = target == 'annual'
      ? 12
      : target == 'quarterly'
      ? 3
      : 1;
  return (
    DateTime(date.year, month, 1),
    DateTime(date.year, month + length, 1),
  );
}

class IncomePreview {
  final String source, target, period, signature;
  final List<String> explanation, problems;
  final List<Map<String, dynamic>> payments;
  IncomePreview(
    this.source,
    this.target,
    this.period,
    this.signature,
    this.explanation,
    this.problems,
    this.payments,
  );
}

extension IncomePlanning on Budget {
  String incomeSource(String name, {String? id, String? start, String? end}) {
    if (name.trim().isEmpty) {
      throw const FormatException('Укажите название источника дохода');
    }
    final previous = id == null ? <String, dynamic>{} : record(id).data;
    start ??= previous['start'] as String?;
    end ??= previous['end'] as String?;
    if (start != null && start.isNotEmpty) parseDate(start);
    if (end != null && end.isNotEmpty) parseDate(end);
    if (start != null &&
        end != null &&
        start.isNotEmpty &&
        end.isNotEmpty &&
        start.compareTo(end) > 0) {
      throw const FormatException('Окончание работы раньше начала');
    }
    return _put('incomeSource', {
      'name': name.trim(),
      if (start != null && start.isNotEmpty) 'start': start,
      if (end != null && end.isNotEmpty) 'end': end,
    }, id: id);
  }

  void incomeRule(IncomeRule rule) {
    rule.validate();
    if (record(rule.source).kind != 'incomeSource') {
      throw const FormatException('Источник дохода не найден');
    }
    _put(
      'incomeRule',
      rule.toJson(),
      id: 'rule:${rule.source}:${rule.target}:${rule.from}',
    );
  }

  String incomeAbsence(
    String source,
    String type,
    String start,
    String end, {
    String? id,
    bool cancelled = false,
    AbsenceBenefit? benefit,
  }) {
    if (record(source).kind != 'incomeSource' ||
        !absenceTypes.containsKey(type) ||
        parseDate(end).isBefore(parseDate(start))) {
      throw const FormatException('Проверьте источник, тип и даты отсутствия');
    }
    benefit ??= id == null || record(id).data['benefit'] == null
        ? null
        : AbsenceBenefit.fromJson(record(id).data['benefit'] as Map);
    if (type == 'unpaid' && benefit?.paid == true) {
      throw const FormatException(
        'Для неоплачиваемых дней выберите «Без оплаты»',
      );
    }
    benefit?.validate(start, end);
    final next = copy();
    final result = next._put('incomeAbsence', {
      'source': source,
      'type': type,
      'start': start,
      'end': end,
      'cancelled': cancelled,
      if (benefit != null) 'benefit': benefit.toJson(),
    }, id: id);
    if (benefit != null) {
      next.refreshAbsence(result);
    }
    merge(next.events);
    return result;
  }

  String get incomeSignature => sha256
      .convert(
        utf8.encode((events.map((e) => e.id).toList()..sort()).join(',')),
      )
      .toString();

  IncomePreview incomePreview(
    String source,
    String target,
    String month, {
    Set<String> reset = const {},
  }) {
    final chosen = parseDate('$month-01');
    final (start, end) = incomePeriod(target, chosen);
    final period = monthKey(start),
        explanation = <String>[],
        problems = <String>[],
        payouts = <Map<String, dynamic>>[];
    IncomePreview result() => IncomePreview(
      source,
      target,
      period,
      incomeSignature,
      explanation,
      problems,
      payouts,
    );
    if (record(source).kind != 'incomeSource' ||
        !incomeTargets.containsKey(target)) {
      throw const FormatException('Выберите источник и вид выплаты');
    }
    if (conflicts.isNotEmpty) {
      problems.add('Сначала разрешите конфликты изменений');
      return result();
    }
    final versions =
        records('incomeRule')
            .where(
              (e) =>
                  e.data['source'] == source &&
                  e.data['target'] == target &&
                  (e.data['from'] as String).compareTo(
                        dateKey(
                          target == 'salary'
                              ? DateTime(end.year, end.month, end.day - 1)
                              : start,
                        ),
                      ) <=
                      0,
            )
            .toList()
          ..sort(
            (a, b) =>
                (a.data['from'] as String).compareTo(b.data['from'] as String),
          );
    if (versions.isEmpty) {
      problems.add('Нет правил на начало периода ${dateKey(start)}');
      return result();
    }
    final version = versions.last, rule = IncomeRule.fromJson(version.data);
    explanation.add(
      'Период ${dateKey(start)} — ${dateKey(DateTime(end.year, end.month, end.day - 1))}; правила с ${rule.from}',
    );
    rule.validate();
    final absence = records('incomeAbsence')
        .where(
          (e) =>
              e.data['source'] == source &&
              parseDate(e.data['start'] as String).isBefore(end) &&
              !parseDate(e.data['end'] as String).isBefore(start),
        )
        .toList();
    for (final item in absence.where((e) => e.data['benefit'] != null)) {
      final d = item.data,
          benefit = AbsenceBenefit.fromJson(item.data['benefit'] as Map);
      explanation.add(
        '${absenceTypes[d['type']]} ${d['start']} — ${d['end']}: отдельная компенсация ${rub(benefit.total(d['start'] as String, d['end'] as String))}; '
        '${benefit.parts.isEmpty ? benefit.date : benefit.parts.map((p) => p['date']).join(', ')}; '
        '${benefit.confirmed && !benefit.provisional ? 'подтверждена' : 'предварительная оценка сроков и суммы'}',
      );
    }
    final provisional = absence.any(
      (e) => (e.data['benefit'] as Map?)?['provisional'] == true,
    );
    if (provisional) {
      explanation.add(
        'Окончание отсутствия предварительное: зарплата и премии требуют уточнения',
      );
    }
    final used = <String>{},
        absent = <String, Set<String>>{
          for (final key in absenceTypes.keys) key: {},
        };
    for (final item in absence) {
      final first = parseDate(item.data['start'] as String),
          last = parseDate(item.data['end'] as String);
      for (
        var date = first.isBefore(start) ? start : first;
        date.isBefore(end) && !date.isAfter(last);
        date = DateTime(date.year, date.month, date.day + 1)
      ) {
        final key = dateKey(date), sourceData = record(source).data;
        if ((sourceData['start'] != null &&
                key.compareTo(sourceData['start'] as String) < 0) ||
            (sourceData['end'] != null &&
                key.compareTo(sourceData['end'] as String) > 0)) {
          continue;
        }
        if (!used.add(key)) {
          problems.add('Пересечение отсутствий $key: уточните периоды');
          return result();
        }
        absent[item.data['type'] as String]!.add(key);
      }
    }
    var base = rule.amount;
    if (target != 'salary' && rule.bonusBasis != 'fixed' && rule.enabled) {
      var salary = 0;
      for (
        var month = start;
        month.isBefore(end);
        month = DateTime(month.year, month.month + 1)
      ) {
        final date = rule.bonusBasis == 'start' ? start : month;
        try {
          final salaryResult = salaryAmount(
            source,
            date,
            absences: false,
            employment: rule.prorateEmployment,
            atStart: rule.bonusBasis == 'start',
          );
          salary += salaryResult.net;
          explanation.add(
            'Зарплатная база ${monthKey(month)}: ${rub(salaryResult.net)} на руки; ${salaryResult.explanation.join('; ')}',
          );
        } on FormatException catch (e) {
          problems.add(e.message);
          return result();
        }
      }
      if (salary > maxMoney) {
        problems.add('Зарплатная база превышает допустимую сумму');
        return result();
      }
      base = rule.round(salary, rule.bonusRate, 10000);
      explanation.add(
        'База премии: ${rule.bonusBasis == 'start' ? 'зарплата на начало периода × месяцы' : 'сумма зарплат по месяцам'}; '
        'до влияния отсутствий, без других премий; ${rub(salary)} × ${rule.bonusRate / 100}% = ${rub(base)}',
      );
    }
    if (target != 'salary' &&
        rule.prorateEmployment &&
        rule.bonusBasis != 'monthly') {
      final d = record(source).data;
      var count = 0, total = 0;
      for (
        var day = start;
        day.isBefore(end);
        day = DateTime(day.year, day.month, day.day + 1)
      ) {
        if (rule.employmentCalendar == 'working' && !rule.working(day)) {
          continue;
        }
        total++;
        final key = dateKey(day);
        if ((d['start'] == null || key.compareTo(d['start'] as String) >= 0) &&
            (d['end'] == null || key.compareTo(d['end'] as String) <= 0)) {
          count++;
        }
      }
      if (total == 0) {
        problems.add('Нет расчётных дней работы для премии');
        return result();
      }
      base = rule.round(base, count, total);
      explanation.add(
        'Неполный период работы: $count/$total ${rule.employmentCalendar} дней, база ${rub(base)}',
      );
    }
    base = rule.enabled ? rule.round(base, rule.factor, 10000) : 0;
    explanation.add(
      'Включено: ${rule.enabled}; коэффициент ${rule.factor / 100}%; база после коэффициента ${rub(base)}',
    );
    SalaryAmount? salaryResult;
    final sourceData = record(source).data;
    if (target == 'salary' &&
        (sourceData['start'] != null ||
            sourceData['end'] != null ||
            versions.any(
              (e) =>
                  (e.data['proration'] ?? 'period') != 'period' ||
                  (e.data['fraction'] ?? 10000) != 10000,
            ))) {
      salaryResult = salaryAmount(source, start);
      explanation.addAll(salaryResult.explanation);
    }
    var grossChange = 0, netChange = 0;
    final originalNet = rule.gross
        ? rule.round(base, 10000 - rule.deduction, 10000)
        : base;
    explanation.add(
      'База ${rub(base)} ${rule.gross ? 'до удержаний' : 'на руки'}, удержания ${rule.gross ? rule.deduction / 100 : 0}%',
    );
    if (salaryResult == null) {
      for (final entry in rule.effects.entries) {
        final effect = entry.value;
        var denominator = 0, count = 0;
        for (
          var date = start;
          date.isBefore(end);
          date = DateTime(date.year, date.month, date.day + 1)
        ) {
          final sourceData = record(source).data, key = dateKey(date);
          final employed =
              (sourceData['start'] == null ||
                  key.compareTo(sourceData['start'] as String) >= 0) &&
              (sourceData['end'] == null ||
                  key.compareTo(sourceData['end'] as String) <= 0);
          if ((target == 'salary' || !rule.prorateEmployment || employed) &&
              (effect.calendar == 'calendar' || rule.working(date))) {
            denominator++;
            if (absent[entry.key]!.contains(dateKey(date))) count++;
          }
        }
        var delta = 0;
        if (effect.mode != 'none' && absent[entry.key]!.isNotEmpty) {
          if (effect.mode == 'manual') {
            delta = effect.amount;
          } else if (denominator == 0) {
            problems.add('Нет расчётных дней для ${absenceTypes[entry.key]}');
            return result();
          } else {
            delta = -rule.round(
              effect.basis == 'gross' ? base : originalNet,
              count * effect.rate,
              denominator * 10000,
            );
          }
        }
        if (effect.basis == 'gross') {
          grossChange += delta;
        } else {
          netChange += delta;
        }
        explanation.add(
          '${absenceTypes[entry.key]}: ${incomeModes[effect.mode]}, $count/$denominator ${effect.calendar == 'working' ? 'рабочих' : 'календарных'} дней, поправка ${rub(delta)} (${effect.basis == 'gross' ? 'к базе' : 'на руки'})',
        );
      }
    }
    final adjusted = max(0, base + grossChange);
    if (adjusted > maxMoney) {
      problems.add('Расчётная база превышает допустимую сумму');
      return result();
    }
    final net =
        salaryResult?.net ??
        max(
          0,
          (rule.gross
                  ? rule.round(adjusted, 10000 - rule.deduction, 10000)
                  : adjusted) +
              netChange,
        );
    if (net > maxMoney) {
      problems.add('Итоговая сумма превышает допустимую сумму');
      return result();
    }
    explanation.add(
      'Итого на руки ${rub(net)}; округление ${incomeRoundings[rule.rounding]}; календарь задан пользователем',
    );
    final schedule = rule.payments.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final old = records('expected')
        .where(
          (e) =>
              e.data['source'] == source &&
              e.data['target'] == target &&
              e.data['period'] == period,
        )
        .toList();
    final ids = {
      for (final slot in schedule) 'earned:$source:$target:$period:${slot.key}',
    };
    for (final item in old.where((e) => !ids.contains(e.entity))) {
      if (received(item.entity) > 0) {
        problems.add(
          'Для периода с фактическими выплатами сохраните прежний график; новый задайте со следующего периода',
        );
        return result();
      }
      if (item.data['manual'] == true &&
          item.data['closed'] != true &&
          !reset.contains(item.entity)) {
        problems.add(
          'Закройте или сбросьте ручную выплату ${item.data['date']} перед удалением из графика',
        );
        return result();
      }
      payouts.add({
        'entity': item.entity,
        'before': item.data,
        'after': {...item.data, 'suppressed': true, 'manual': false},
        'computed': 0,
      });
    }
    var share = 0, allocated = 0;
    for (final slot in schedule) {
      share += slot.value;
      final cumulative = rule.round(net, share, 10000),
          amount = cumulative - allocated;
      allocated = cumulative;
      final payMonth = DateTime(end.year, end.month - 1 + rule.offset, 1);
      var date = DateTime(
        payMonth.year,
        payMonth.month,
        min(slot.key, DateTime(payMonth.year, payMonth.month + 1, 0).day),
      );
      if (rule.shift != 'none') {
        var attempts = 0;
        while (!rule.working(date)) {
          if (++attempts > 366) {
            problems.add('Не найдена рабочая дата выплаты в пределах года');
            return result();
          }
          date = DateTime(
            date.year,
            date.month,
            date.day + (rule.shift == 'previous' ? -1 : 1),
          );
        }
      }
      parseDate(dateKey(date));
      final id = 'earned:$source:$target:$period:${slot.key}',
          previous = heads[id]?.first;
      final keep = previous?.data['manual'] == true && !reset.contains(id);
      final after = keep
          ? previous!.data
          : <String, dynamic>{
              'amount': amount,
              'date': dateKey(date),
              'source': source,
              'target': target,
              'period': period,
              'day': slot.key,
              'rule': version.entity,
              'ruleVersion': version.id,
              'confirmed':
                  rule.confirmed &&
                  !provisional &&
                  (salaryResult?.confirmed ?? true),
              'manual': false,
              'suppressed': amount == 0,
              'calculation': explanation.join('\n'),
              if (previous?.data['closed'] != null)
                'closed': previous!.data['closed'],
            };
      payouts.add({
        'entity': id,
        'before': previous?.data,
        'after': after,
        'computed': amount,
        'manual': keep,
      });
    }
    return result();
  }

  void applyIncomePreview(IncomePreview preview) {
    if (preview.signature != incomeSignature) {
      throw const FormatException('Данные изменились. Обновите предпросмотр');
    }
    if (preview.problems.isNotEmpty) {
      throw FormatException(preview.problems.join('\n'));
    }
    for (final row in preview.payments) {
      final id = row['entity'] as String,
          data = Map<String, dynamic>.from(row['after'] as Map);
      if (heads[id] != null &&
          _canonical(record(id).data) == _canonical(data)) {
        continue;
      }
      _put('expected', data, id: id);
    }
  }

  void resetIncomeOverride(String id) {
    final d = record(id).data;
    if (d['absence'] != null) {
      final next = copy();
      next._put('expected', {...d, 'manual': false}, id: id);
      next.refreshAbsence(d['absence'] as String);
      merge(next.events);
      return;
    }
    if (d['source'] == null) throw const FormatException('Это ручное ожидание');
    final preview = incomePreview(
      d['source'] as String,
      d['target'] as String,
      d['period'] as String,
      reset: {id},
    );
    final selected = preview.payments
        .where((row) => row['entity'] == id)
        .toList();
    applyIncomePreview(
      IncomePreview(
        preview.source,
        preview.target,
        preview.period,
        preview.signature,
        preview.explanation,
        preview.problems,
        selected,
      ),
    );
  }
}
