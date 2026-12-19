part of 'budget.dart';

enum Payout {
  daily('Ежедневно'),
  monthly('Ежемесячно'),
  maturity('В конце срока');

  const Payout(this.label);
  final String label;
}

class InterestTerms {
  const InterestTerms({
    required this.rate,
    required this.start,
    this.end,
    this.payout = Payout.monthly,
    this.day = 31,
    this.target,
    this.minimum = false,
    this.topUp = true,
    this.withdraw = true,
  });
  final int rate, day;
  final String start;
  final String? end, target;
  final Payout payout;
  final bool minimum, topUp, withdraw;

  factory InterestTerms.fromJson(Map data) => InterestTerms(
    rate: data['rate'] as int,
    start: data['start'] as String,
    end: data['end'] as String?,
    payout: Payout.values.byName(data['payout'] as String),
    day: data['day'] as int,
    target: data['target'] as String?,
    minimum: data['minimum'] as bool,
    topUp: data['topUp'] as bool,
    withdraw: data['withdraw'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'rate': rate,
    'start': start,
    'end': ?end,
    'payout': payout.name,
    'day': day,
    'target': ?target,
    'minimum': minimum,
    'topUp': topUp,
    'withdraw': withdraw,
  };

  void validate(AccountType type) {
    if (!type.isSavings) {
      throw const FormatException('Выберите вклад или накопительный счёт');
    }
    if (rate <= 0 || rate > 10000) {
      throw const FormatException('Ставка должна быть больше 0 и не выше 100%');
    }
    final opened = parseDate(start);
    if (opened.year < 1900 || opened.year > 2200) {
      throw const FormatException('Проверьте дату открытия');
    }
    if (end != null &&
        (!parseDate(end!).isAfter(opened) || parseDate(end!).year > 2200)) {
      throw const FormatException(
        'Дата окончания должна быть позже открытия и не позднее 2200 года',
      );
    }
    if ((type == AccountType.deposit || payout == Payout.maturity) &&
        end == null) {
      throw const FormatException('Укажите дату окончания');
    }
    if (day < 1 || day > 31) {
      throw const FormatException('Укажите день выплаты от 1 до 31');
    }
    if (minimum &&
        (type != AccountType.savings ||
            payout != Payout.monthly ||
            day != 31)) {
      throw const FormatException(
        'Для минимального остатка выберите выплату в конце месяца',
      );
    }
  }
}

extension AccountInterest on Revision {
  InterestTerms? get terms => data['interest'] == null
      ? null
      : InterestTerms.fromJson(data['interest'] as Map);
  bool canMove(bool withdrawing, String date) {
    final t = terms;
    if (t == null) return true;
    if (date.compareTo(t.start) < 0) return false;
    if (t.end != null && date.compareTo(t.end!) >= 0) return withdrawing;
    return withdrawing ? t.withdraw : t.topUp;
  }
}

typedef InterestPayment = ({String date, int amount});

class InterestReport {
  const InterestReport(this.accrued, this.next, this.income, this.finalBalance);
  final int accrued, income, finalBalance;
  final InterestPayment? next;
}

String _interestPrefix(String id) =>
    'interest:${sha256.convert(utf8.encode(id))}:';

extension InterestBudget on Budget {
  void setInterest(String id, InterestTerms? terms) {
    final a = record(id);
    if (a.kind != 'account' || !a.accountType.isSavings) {
      throw const FormatException('Выберите вклад или накопительный счёт');
    }
    terms?.validate(a.accountType);
    if (terms?.target != null &&
        (terms!.target == id || record(terms.target!).kind != 'account')) {
      throw const FormatException('Проверьте счёт для выплаты');
    }
    final data = Map<String, dynamic>.from(a.data)..remove('interest');
    if (terms != null) data['interest'] = terms.toJson();
    _put('account', data, id: id);
  }

  InterestReport interestReport(String id, DateTime now) {
    final account = record(id);
    final t = account.terms!;
    final today = DateTime.utc(now.year, now.month, now.day);
    final start = DateTime.parse('${t.start}T00:00:00Z');
    final anchor = today.isBefore(start) ? start : today;
    final until = t.end != null
        ? DateTime.parse('${t.end}T00:00:00Z')
        : DateTime.utc(anchor.year, anchor.month + 2, 0);
    final changes = <String, int>{}, paid = <String, int>{};
    final prefix = _interestPrefix(id);
    for (final op in records('operation')) {
      final d = op.data,
          date = d['date'] as String,
          amount = d['amount'] as int;
      if (op.entity.startsWith(prefix)) {
        paid[op.entity.substring(prefix.length)] = amount;
      }
      final delta = d['account'] == id
          ? (d['type'] == 'expense' || d['type'] == 'transfer'
                ? -amount
                : amount)
          : d['to'] == id
          ? amount
          : 0;
      if (delta != 0) changes[date] = (changes[date] ?? 0) + delta;
    }
    // Изменение графика не открывает заново уже оплаченные периоды.
    final lastPaid = paid.keys
        .where((key) => key.compareTo(t.start) > 0)
        .fold(t.start, (a, b) => a.compareTo(b) > 0 ? a : b);
    var balance = account.data['opening'] as int;
    for (final e in changes.entries) {
      if (e.key.compareTo(t.start) <= 0) balance += e.value;
    }
    var minimum = balance, income = 0, unpaid = 0, accrued = 0;
    InterestPayment? next;
    // Общий знаменатель для обычного и високосного года. Округление только в день выплаты.
    final divisor = BigInt.from(10000 * 365 * 366);
    var units = BigInt.zero;
    int rounded() =>
        ((units * BigInt.from(t.rate) + (divisor >> 1)) ~/ divisor).toInt();
    var days = 0;
    for (
      var d = start.add(const Duration(days: 1));
      !d.isAfter(until);
      d = d.add(const Duration(days: 1))
    ) {
      final key = dateKey(d);
      if (key.compareTo(lastPaid) <= 0) {
        income += paid[key] ?? 0;
        balance += changes[key] ?? 0;
        continue;
      }
      final last = DateTime.utc(d.year, d.month + 1, 0).day;
      final weight = DateTime.utc(d.year, 2, 29).month == 2 ? 365 : 366;
      final base = max(0, balance);
      if (t.minimum) {
        minimum = days == 0 ? base : min(minimum, base);
        days++;
        units = BigInt.from(minimum) * BigInt.from(days * weight);
      } else {
        units += BigInt.from(base) * BigInt.from(weight);
      }
      balance += changes[key] ?? 0;
      final due =
          t.payout == Payout.daily ||
          t.payout == Payout.monthly && d.day == min(last, t.day) ||
          key == t.end;
      if (due) {
        final amount = rounded();
        if (amount > maxMoney ||
            balance > maxMoney ||
            income > maxMoney - amount) {
          throw const FormatException('Сумма прогноза слишком велика');
        }
        income += amount;
        if (amount > 0) {
          next ??= (amount: amount, date: key);
          if (!d.isAfter(today)) unpaid += amount;
          if (t.target == null) balance += amount;
        }
        units = BigInt.zero;
        days = 0;
      }
      if (!d.isAfter(today)) accrued = unpaid + rounded();
      if (t.end == null && !d.isBefore(today) && next != null) break;
    }
    return InterestReport(accrued, next, income, balance);
  }

  void confirmInterest(
    String id,
    InterestPayment payment,
    int actual,
    String date,
    DateTime now,
  ) {
    final a = record(id);
    final t = a.terms;
    final today = dateKey(now);
    if (t == null ||
        interestReport(id, now).next != payment ||
        payment.date.compareTo(today) > 0) {
      throw const FormatException('Проверьте дату и сумму ближайшей выплаты');
    }
    parseDate(date);
    if (date.compareTo(payment.date) < 0 || date.compareTo(today) > 0) {
      throw const FormatException(
        'Укажите дату от дня выплаты до сегодняшнего дня',
      );
    }
    operation(
      'income',
      t.target ?? id,
      actual,
      date,
      id: '${_interestPrefix(id)}${payment.date}',
      category: 'Проценты',
      note: '${a.data['name']} · выплата за ${payment.date}',
    );
  }
}
