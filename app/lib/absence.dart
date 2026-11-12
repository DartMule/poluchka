part of 'budget.dart';

class AbsenceBenefit {
  final bool paid, confirmed, provisional;
  final int amount, daily, rate, minimum, maximum;
  final List<Map<String, dynamic>> parts;
  final String date;
  final List<String> excluded;
  const AbsenceBenefit({
    this.provisional = false,
    this.rate = 10000,
    this.minimum = 0,
    this.maximum = maxMoney,
    this.parts = const [],
    this.paid = true,
    this.confirmed = false,
    this.amount = 0,
    this.daily = 0,
    required this.date,
    this.excluded = const [],
  });
  factory AbsenceBenefit.fromJson(Map d) => AbsenceBenefit(
    provisional: d['provisional'] as bool? ?? false,
    rate: d['rate'] as int? ?? 10000,
    minimum: d['minimum'] as int? ?? 0,
    maximum: d['maximum'] as int? ?? maxMoney,
    parts: [
      for (final p in d['parts'] as List? ?? [])
        Map<String, dynamic>.from(p as Map),
    ],
    paid: d['paid'] as bool,
    confirmed: d['confirmed'] as bool,
    amount: d['amount'] as int,
    daily: d['daily'] as int,
    date: d['date'] as String,
    excluded: List<String>.from(d['excluded'] as List),
  );
  Map<String, dynamic> toJson() => {
    'provisional': provisional,
    'rate': rate,
    'minimum': minimum,
    'maximum': maximum,
    'parts': parts,
    'paid': paid,
    'confirmed': confirmed,
    'amount': amount,
    'daily': daily,
    'date': date,
    'excluded': excluded,
  };
  void validate(String start, String end) {
    parseDate(date);
    if (rate < 0 ||
        rate > 10000 ||
        minimum < 0 ||
        maximum > maxMoney ||
        maximum < minimum ||
        parts.length > 31) {
      throw const FormatException(
        'Проверьте процент, минимум, максимум и число частей (до 31)',
      );
    }
    var allocated = 0;
    for (var i = 0; i < parts.length; i++) {
      final p = parts[i];
      parseDate(p['date'] as String);
      final value = p['amount'] as int;
      if (value < 0 ||
          value > maxMoney ||
          (value == 0 && i != parts.length - 1) ||
          p.length != 2) {
        throw const FormatException(
          'Части: дата=сумма; 0 разрешён последней части для остатка',
        );
      }
      allocated += value;
    }
    final sum = total(start, end);
    if (parts.isNotEmpty &&
        (allocated > sum || (parts.last['amount'] != 0 && allocated != sum))) {
      throw const FormatException(
        'Сумма частей должна совпасть с выплатой; последняя часть 0 получает остаток',
      );
    }
    if (amount < 0 ||
        amount > maxMoney ||
        daily < 0 ||
        daily > maxMoney ||
        (daily > 0 && amount > 0) ||
        excluded.toSet().length != excluded.length ||
        excluded.length > 730 ||
        parseDate(end).difference(parseDate(start)).inDays > 730) {
      throw const FormatException(
        'Задайте ручную сумму или дневную базу; период до 731 дня',
      );
    }
    for (final day in excluded) {
      parseDate(day);
      if (day.compareTo(start) < 0 || day.compareTo(end) > 0) {
        throw const FormatException('Исключаемый день вне периода');
      }
    }
  }

  int days(String start, String end) =>
      DateTime.utc(
            parseDate(end).year,
            parseDate(end).month,
            parseDate(end).day,
          )
          .difference(
            DateTime.utc(
              parseDate(start).year,
              parseDate(start).month,
              parseDate(start).day,
            ),
          )
          .inDays +
      1 -
      excluded.length;
  int total(String start, String end) {
    final raw = !paid
        ? 0
        : daily > 0
        ? daily * days(start, end)
        : amount;
    final scaled =
        (BigInt.from(raw) * BigInt.from(rate) + BigInt.from(5000)) ~/
        BigInt.from(10000);
    final result = !paid
        ? 0
        : daily > 0
        ? (scaled > BigInt.from(maximum)
              ? maximum
              : scaled < BigInt.from(minimum)
              ? minimum
              : scaled.toInt())
        : raw;
    if (result > maxMoney) {
      throw const FormatException('Выплата превышает допустимую сумму');
    }
    return result;
  }
}

extension AbsencePlanning on Budget {
  void refreshAbsence(String id) {
    final item = record(id),
        d = item.data,
        benefit = AbsenceBenefit.fromJson(d['benefit'] as Map),
        sum = benefit.total(d['start'] as String, d['end'] as String),
        parts = benefit.parts.isEmpty
            ? <Map<String, dynamic>>[
                {'date': benefit.date, 'amount': sum},
              ]
            : benefit.parts;
    var allocated = 0;
    final old = expectations.where((e) => e.data['absence'] == id).toList();
    final count = max(
      parts.length,
      old.fold<int>(0, (n, e) => max(n, (e.data['part'] as int) + 1)),
    );
    for (var i = 0; i < count; i++) {
      final expectedId = 'absencepay:$id:$i',
          previous = heads[expectedId]?.first;
      final part = i < parts.length ? parts[i] : null;
      final computed = part == null
          ? 0
          : part['amount'] == 0
          ? sum - allocated
          : part['amount'] as int;
      allocated += computed;
      final amount = d['cancelled'] == true ? 0 : computed;
      if (previous?.data['manual'] == true && amount > 0) continue;
      final data = <String, dynamic>{
        'absence': id,
        'part': i,
        'amount': amount,
        'date': part?['date'] ?? previous!.data['date'],
        'confirmed': benefit.confirmed && !benefit.provisional && sum > 0,
        'suppressed': amount == 0,
        'manual': false,
        'calculation':
            '${absenceTypes[d['type']]} ${d['start']} — ${d['end']}; '
            '${benefit.days(d['start'] as String, d['end'] as String)} оплачиваемых дней, дневная база ${rub(benefit.daily)}, '
            '${benefit.rate / 100}%, ограничения ${rub(benefit.minimum)} — ${rub(benefit.maximum)}, ручная сумма ${rub(benefit.amount)}; '
            '${benefit.provisional ? 'окончание и сроки предварительные' : 'окончание известно'}; '
            '${sum == 0 && benefit.paid ? 'сумма не определена; уточните параметры' : 'всего ${rub(sum)}'}. '
            'Зарплата и премии — отдельно по правилам; часть ${i + 1}.',
        if (previous?.data['closed'] != null)
          'closed': previous!.data['closed'],
      };
      if (previous == null || _canonical(previous.data) != _canonical(data)) {
        _put('expected', data, id: expectedId);
      }
    }
    if (d['cancelled'] != true) {
      for (final other in records('incomeAbsence')) {
        if (other.entity != id &&
            other.data['source'] == d['source'] &&
            (other.data['start'] as String).compareTo(d['end'] as String) <=
                0 &&
            (other.data['end'] as String).compareTo(d['start'] as String) >=
                0) {
          throw const FormatException(
            'Пересечение отсутствий: измените даты или отмените заменяемый период',
          );
        }
      }
    }
    final periods = <String, Revision>{};
    for (final e in expectations.where(
      (e) => e.data['source'] == d['source'],
    )) {
      periods['${e.data['target']}:${e.data['period']}'] = e;
    }
    for (final e in periods.values) {
      final preview = incomePreview(
        d['source'] as String,
        e.data['target'] as String,
        e.data['period'] as String,
      );
      applyIncomePreview(preview);
    }
  }
}
