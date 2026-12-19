import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

part 'income_rules.dart';
part 'interest.dart';
part 'absence.dart';
part 'cash_flow.dart';
part 'event_expenses.dart';
part 'employment.dart';

const maxMoney = 9000000000000;
const receiptTypes = ['refund', 'reimbursement'];
const incomingTypes = ['income', ...receiptTypes];
int money(String value) {
  if (value.length > 32) throw const FormatException('Слишком большая сумма');
  final normalized = value
      .trim()
      .replaceFirst(RegExp(r'\s*₽$'), '')
      .replaceFirst('−', '-')
      .replaceAll(',', '.');
  final text =
      RegExp(
        r'^-?\d{1,3}([ \u00a0\u202f]\d{3})+(\.\d{1,2})?$',
      ).hasMatch(normalized)
      ? normalized.replaceAll(RegExp(r'[ \u00a0\u202f]'), '')
      : normalized;
  return _hundredths(text, 'Укажите рубли и не более двух знаков копеек');
}

int percentage(String value) => _hundredths(
  value.trim().replaceAll(',', '.'),
  'Укажите процент с точностью до двух знаков',
);

int _hundredths(String text, String error) {
  if (text.length > 32 || !RegExp(r'^-?\d+(\.\d{1,2})?$').hasMatch(text)) {
    throw FormatException(error);
  }
  final parts = text.replaceFirst('-', '').split('.');
  final parsed =
      BigInt.parse(parts[0]) * BigInt.from(100) +
      BigInt.parse(parts.length == 1 ? '0' : parts[1].padRight(2, '0'));
  if (parsed > BigInt.from(maxMoney)) {
    throw const FormatException('Слишком большая сумма');
  }
  final amount = parsed.toInt();
  return text.startsWith('-') ? -amount : amount;
}

String rub(int value) =>
    '${value < 0 ? '-' : ''}${value.abs() ~/ 100},${(value.abs() % 100).toString().padLeft(2, '0')} ₽';
String dateKey(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
String monthKey(DateTime date) => dateKey(date).substring(0, 7);
DateTime parseDate(String text) {
  final value = DateTime.tryParse(text);
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ||
      value == null ||
      dateKey(value) != text) {
    throw const FormatException('Дата: ГГГГ-ММ-ДД');
  }
  return value;
}

String newId() {
  final random = Random.secure();
  return List.generate(
    24,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

enum AccountType {
  account('Обычный счёт'),
  cash('Наличные'),
  savings('Накопительный счёт'),
  deposit('Вклад');

  const AccountType(this.label);
  final String label;
  bool get isSavings => this == savings || this == deposit;
  Map<String, dynamic> get fields => {
    'cash': this == cash,
    if (isSavings) 'savingType': name,
  };
}

class Revision {
  AccountType get accountType => switch (data['savingType']) {
    'savings' => AccountType.savings,
    'deposit' => AccountType.deposit,
    _ => data['cash'] == true ? AccountType.cash : AccountType.account,
  };
  String get accountLabel => accountType.isSavings
      ? '${data['name']} · ${accountType.label}'
      : data['name'] as String;

  final String id, entity, kind;
  final List<String> parents;
  final Map<String, dynamic> data;
  Revision(this.id, this.entity, this.kind, this.parents, this.data);
  factory Revision.fromJson(Map<String, dynamic> json) => Revision(
    json['id'] as String,
    json['entity'] as String,
    json['kind'] as String,
    List<String>.from(json['parents'] as List),
    Map<String, dynamic>.from(json['data'] as Map),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'entity': entity,
    'kind': kind,
    'parents': parents,
    'data': data,
  };
}

class Purchase {
  final int? available;
  final String? horizon;
  final List<String> reasons;
  final bool allowed, fresh;
  Purchase(
    this.available,
    this.horizon,
    this.reasons,
    this.allowed,
    this.fresh,
  );
}

class BufferDay {
  final String date;
  final int? balance, missing;
  final String? note;
  BufferDay(this.date, this.balance, this.missing, [this.note]);
}

class Budget {
  final List<Revision> events;
  Budget([List<Revision>? events]) : events = events ?? [];
  Budget copy() => Budget.fromJson(jsonDecode(jsonEncode(toJson())) as List);
  factory Budget.fromJson(List<dynamic> data) => Budget(
    data
        .map((e) => Revision.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
  );
  List<Map<String, dynamic>> toJson() => events.map((e) => e.toJson()).toList();
  Map<String, List<Revision>> get heads {
    final superseded = events.expand((e) => e.parents).toSet(),
        result = <String, List<Revision>>{};
    for (final e in events) {
      if (!superseded.contains(e.id)) (result[e.entity] ??= []).add(e);
    }
    for (final versions in result.values) {
      versions.sort((a, b) => a.id.compareTo(b.id));
    }
    return result;
  }

  List<Revision> get conflicts =>
      heads.values.where((v) => v.length > 1).expand((v) => v).toList();
  List<Revision> records(String kind, {bool includeCancelled = false}) => heads
      .values
      .map((v) => v.first)
      .where(
        (e) =>
            e.kind == kind && (includeCancelled || e.data['cancelled'] != true),
      )
      .toList();
  Revision record(String id) =>
      heads[id]?.first ?? (throw const FormatException('Запись не найдена'));
  void merge(List<Revision> incoming) {
    final known = {for (final e in events) e.id: e};
    for (final e in incoming) {
      if (known.containsKey(e.id)) {
        if (_canonical(known[e.id]!.toJson()) != _canonical(e.toJson())) {
          throw const FormatException('Повторный идентификатор версии');
        }
        continue;
      }
      if (e.parents.any(
        (p) => known[p]?.entity != e.entity || known[p]?.kind != e.kind,
      )) {
        throw const FormatException('Неполная история версий');
      }
      events.add(e);
      known[e.id] = e;
    }
  }

  String _put(String kind, Map<String, dynamic> data, {String? id}) {
    for (final field in data.entries) {
      if (field.key != 'signature' &&
          field.value is String &&
          utf8.encode(field.value as String).length >
              (kind == 'expected' && field.key == 'calculation'
                  ? 32000
                  : 4000)) {
        throw const FormatException('Сократите название или заметку');
      }
    }
    if (data['limits'] is Map &&
        (data['limits'] as Map).keys.any(
          (key) => utf8.encode(key as String).length > 4000,
        )) {
      throw const FormatException('Сократите название категории');
    }
    id ??= newId();
    final previous = heads[id] ?? [];
    if (previous.isNotEmpty && previous.first.kind != kind) {
      throw const FormatException('Нельзя менять тип записи');
    }
    if (previous.length > 1) {
      throw const FormatException('Сначала выберите версию конфликта');
    }
    events.add(
      Revision(
        newId(),
        id,
        kind,
        previous.map((e) => e.id).toList(),
        Map.from(data),
      ),
    );
    return id;
  }

  void resolve(String entity, String version) {
    final versions = heads[entity] ?? [],
        selected = versions.firstWhere((e) => e.id == version);
    events.add(
      Revision(
        newId(),
        entity,
        selected.kind,
        versions.map((e) => e.id).toList(),
        Map.from(selected.data),
      ),
    );
  }

  void _amount(int value, {bool signed = false}) {
    if (value.abs() > maxMoney || (!signed && value <= 0)) {
      throw const FormatException('Укажите положительную сумму');
    }
  }

  String account(
    String name,
    int opening, {
    bool cash = false,
    AccountType type = AccountType.account,
  }) {
    if (cash && type.isSavings) {
      throw const FormatException('Наличные не могут быть вкладом');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('Укажите название счёта');
    }
    _amount(opening, signed: true);
    return _put('account', {
      'name': name.trim(),
      'opening': opening,
      ...(cash ? AccountType.cash : type).fields,
    });
  }

  void changeAccountType(String id, AccountType type) {
    final current = record(id);
    if (current.kind != 'account') throw const FormatException('Выберите счёт');
    if (current.accountType == type) return;
    final data = Map<String, dynamic>.from(current.data)
      ..remove('savingType')
      ..remove('interest')
      ..addAll(type.fields);
    _put('account', data, id: id);
  }

  List<Revision> get everydayAccounts =>
      records('account').where((a) => !a.accountType.isSavings).toList();
  List<Revision> get savingsAccounts =>
      records('account').where((a) => a.accountType.isSavings).toList();
  int get everydayTotal =>
      everydayAccounts.fold(0, (sum, a) => sum + balance(a.entity));
  int get savingsTotal =>
      savingsAccounts.fold(0, (sum, a) => sum + balance(a.entity));

  String operation(
    String type,
    String account,
    int amount,
    String date, {
    String category = '',
    String note = '',
    String? to,
    String? id,
    String? payment,
    String? expected,
    String? goal,
    Map<String, int>? allocations,
    bool cancelled = false,
  }) {
    parseDate(date);
    _amount(amount, signed: type == 'adjustment');
    if (record(account).kind != 'account') {
      throw const FormatException('Выберите счёт');
    }
    if (![
      'expense',
      'income',
      'transfer',
      'adjustment',
      ...receiptTypes,
    ].contains(type)) {
      throw const FormatException('Неизвестный тип');
    }
    if (type == 'expense' &&
        record(account).accountType.isSavings &&
        (id == null || heads[id]?.first.data['account'] != account)) {
      throw const FormatException('Сначала переведите деньги на обычный счёт');
    }
    if (type == 'expense' && category.trim().isEmpty) {
      throw const FormatException('Выберите категорию');
    }
    if (payment != null && type != 'expense') {
      throw const FormatException('Оплата обязательства должна быть расходом');
    }
    if (type == 'transfer' &&
        (to == account || to == null || record(to).kind != 'account')) {
      throw const FormatException('Выберите другой счёт получения');
    }
    if (type == 'transfer' && !cancelled) {
      final old = id == null ? null : heads[id]?.first.data;
      if (old == null ||
          old['amount'] != amount ||
          old['date'] != date ||
          old['account'] != account ||
          old['to'] != to) {
        if (!record(account).canMove(true, date)) {
          throw const FormatException(
            'Условия счёта не разрешают снятие в эту дату',
          );
        }
        if (!record(to!).canMove(false, date)) {
          throw const FormatException(
            'Условия счёта не разрешают пополнение в эту дату',
          );
        }
        if (record(account).terms != null &&
            amount >
                balance(account) +
                    (old?['account'] == account && old?['cancelled'] != true
                        ? (old!['amount'] as int)
                        : 0)) {
          throw const FormatException('Недостаточно денег на счёте');
        }
      }
    }
    if (expected != null &&
        (!incomingTypes.contains(type) ||
            record(expected).kind != 'expected')) {
      throw const FormatException(
        'Связать с ожиданием можно только поступление',
      );
    }
    if (id != null &&
        credited(id) > 0 &&
        (type != 'expense' || cancelled || amount < credited(id))) {
      throw const FormatException(
        'Сначала исправьте или отмените связанные возвраты и возмещения',
      );
    }
    if (receiptTypes.contains(type)) {
      if (allocations == null ||
          allocations.isEmpty ||
          (type == 'refund' && allocations.length != 1) ||
          allocations.values.fold<int>(0, (sum, value) => sum + value) !=
              amount) {
        throw const FormatException('Распределите сумму по исходным расходам');
      }
      for (final entry in allocations.entries) {
        _amount(entry.value);
        final source = record(entry.key);
        if (entry.key == id ||
            source.kind != 'operation' ||
            source.data['type'] != 'expense') {
          throw const FormatException('Выберите исходный расход');
        }
        if (!cancelled &&
            (source.data['cancelled'] == true ||
                entry.value + credited(entry.key, except: id) >
                    (source.data['amount'] as int))) {
          throw const FormatException(
            'Возвраты и возмещения не могут превышать исходный расход',
          );
        }
      }
    } else if (allocations != null) {
      throw const FormatException(
        'Распределение доступно только для возвратов и возмещений',
      );
    }
    final released = <String, int>{};
    if (goal != null) {
      if (type != 'expense' || payment == null || record(goal).kind != 'goal') {
        throw const FormatException(
          'Резерв цели используется при оплате платежа',
        );
      }
      final previous = id == null ? null : heads[id]?.first.data;
      if (previous?['goal'] == goal && previous?['amount'] == amount) {
        released.addAll(
          Map<String, int>.from(previous?['released'] as Map? ?? {}),
        );
      } else {
        var remaining = amount;
        for (final entry in _goalFunds(goal, except: id).entries) {
          final used = min(remaining, entry.value);
          if (used > 0) released[entry.key] = used;
          remaining -= used;
          if (remaining == 0) break;
        }
      }
    }
    return _put('operation', {
      'type': type,
      'account': account,
      'amount': amount,
      'date': date,
      'category': category.trim(),
      'note': note,
      'to': ?to,
      'payment': ?payment,
      'expected': ?expected,
      'goal': ?goal,
      if (goal != null) 'released': released,
      'allocations': ?allocations,
      if (cancelled) 'cancelled': true,
    }, id: id);
  }

  void editOperation(
    String id, {
    int? amount,
    String? category,
    String? date,
    String? account,
    String? note,
  }) {
    final d = record(id).data;
    operation(
      d['type'] as String,
      account ?? d['account'] as String,
      amount ?? d['amount'] as int,
      date ?? d['date'] as String,
      category: category ?? d['category'] as String,
      note: note ?? d['note'] as String,
      to: d['to'] as String?,
      id: id,
      payment: d['payment'] as String?,
      expected: d['expected'] as String?,
      goal: d['goal'] as String?,
      allocations: d['allocations'] == null
          ? null
          : Map<String, int>.from(d['allocations'] as Map),
      cancelled: d['cancelled'] == true,
    );
  }

  int credited(String expense, {String? except}) => records('operation')
      .where((e) => e.entity != except && receiptTypes.contains(e.data['type']))
      .fold(
        0,
        (sum, e) =>
            sum + ((e.data['allocations'] as Map)[expense] as int? ?? 0),
      );

  int receiptTotal(String month, String type) => records('operation')
      .where(
        (e) =>
            e.data['type'] == type &&
            (e.data['date'] as String).startsWith(month),
      )
      .fold(0, (sum, e) => sum + (e.data['amount'] as int));

  List<String> get receiptProblems {
    final result = <String>{};
    for (final op in records(
      'operation',
    ).where((e) => receiptTypes.contains(e.data['type']))) {
      for (final id in (op.data['allocations'] as Map).keys.cast<String>()) {
        final source = heads[id]?.first;
        if (source == null ||
            source.data['type'] != 'expense' ||
            source.data['cancelled'] == true ||
            credited(id) > (source.data['amount'] as int)) {
          result.add(
            'Уточните возвраты и возмещения для расхода ${source?.data['date'] ?? ''} · ${source?.data['category'] ?? ''}',
          );
        }
      }
    }
    return result.toList();
  }

  void cancelOperation(String id, {bool cancelled = true}) {
    final op = record(id), d = op.data;
    if (op.kind != 'operation') {
      throw const FormatException('Выберите операцию');
    }
    operation(
      d['type'] as String,
      d['account'] as String,
      d['amount'] as int,
      d['date'] as String,
      category: d['category'] as String,
      note: d['note'] as String,
      to: d['to'] as String?,
      id: id,
      payment: d['payment'] as String?,
      expected: d['expected'] as String?,
      goal: d['goal'] as String?,
      allocations: d['allocations'] == null
          ? null
          : Map<String, int>.from(d['allocations'] as Map),
      cancelled: cancelled,
    );
  }

  void linkIncome(String id, String? expected) {
    final op = record(id), d = op.data;
    if (op.kind != 'operation' || !incomingTypes.contains(d['type'])) {
      throw const FormatException('Выберите поступление');
    }
    operation(
      d['type'] as String,
      d['account'] as String,
      d['amount'] as int,
      d['date'] as String,
      category: d['category'] as String,
      note: d['note'] as String,
      id: id,
      expected: expected,
      allocations: d['allocations'] == null
          ? null
          : Map<String, int>.from(d['allocations'] as Map),
      cancelled: d['cancelled'] == true,
    );
  }

  int balance(String account) {
    var value = record(account).data['opening'] as int;
    for (final op in records('operation')) {
      final d = op.data, amount = d['amount'] as int;
      if (d['account'] == account) {
        value += ['expense', 'transfer'].contains(d['type']) ? -amount : amount;
      }
      if (d['type'] == 'transfer' && d['to'] == account) value += amount;
    }
    return value;
  }

  int get total =>
      records('account').fold(0, (sum, a) => sum + balance(a.entity));
  int expenses(String month, [String? category]) =>
      _sumExpenses(month, category, false);
  int planExpenses(String month, [String? category]) =>
      _sumExpenses(month, category, true);
  int planExpensesThrough(DateTime day) =>
      _sumExpenses(monthKey(day), null, true, through: dateKey(day));
  int _sumExpenses(
    String month,
    String? category,
    bool everyday, {
    String? through,
  }) => records('operation').fold(0, (sum, op) {
    final d = op.data;
    if (everyday && d['payment'] != null) return sum;
    if (!(d['date'] as String).startsWith(month)) return sum;
    if (through != null && (d['date'] as String).compareTo(through) > 0) {
      return sum;
    }
    if (receiptTypes.contains(d['type'])) {
      for (final entry in Map<String, int>.from(
        d['allocations'] as Map,
      ).entries) {
        final source = heads[entry.key]?.first;
        if (source == null || source.data['type'] != 'expense') continue;
        if (everyday && source.data['payment'] != null) continue;
        if (category == null || source.data['category'] == category) {
          sum -= entry.value;
        }
      }
      return sum;
    }
    final unresolved = d['type'] == 'adjustment' && (d['amount'] as int) < 0;
    if (category != null &&
        (unresolved ? 'Неразобранное' : d['category']) != category) {
      return sum;
    }
    return sum +
        (d['type'] == 'expense'
            ? d['amount'] as int
            : unresolved
            ? -(d['amount'] as int)
            : 0);
  });
  int income(String month) => records('operation')
      .where(
        (o) =>
            o.data['type'] == 'income' &&
            (o.data['date'] as String).startsWith(month),
      )
      .fold(0, (s, o) => s + (o.data['amount'] as int));
  String reconcile(
    String account,
    int actual,
    String date, {
    String note = '',
  }) => operation(
    'adjustment',
    account,
    actual - balance(account),
    date,
    note: note,
  );
  void clarify(String adjustment, String category, {String? note}) {
    final d = record(adjustment).data;
    if (d['type'] != 'adjustment' || (d['amount'] as int) >= 0) {
      throw const FormatException('Выберите отрицательную корректировку');
    }
    operation(
      'expense',
      d['account'] as String,
      -(d['amount'] as int),
      d['date'] as String,
      category: category,
      note: '${d['note']}\nУточнение сверки. ${note ?? ''}',
      id: adjustment,
    );
  }

  void plan(String month, int total, Map<String, int> limits) {
    if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(month)) {
      throw const FormatException('Месяц: ГГГГ-ММ');
    }
    parseDate('$month-01');
    _amount(total, signed: true);
    if (total < 0 ||
        limits.keys.any((k) => k.trim().isEmpty) ||
        limits.values.any((v) => v < 0 || v > maxMoney) ||
        limits.values.fold(0, (a, b) => a + b) > total) {
      throw const FormatException('Лимиты должны входить в общий бюджет');
    }
    _put('plan', {
      'month': month,
      'total': total,
      'limits': limits,
    }, id: 'plan:$month');
  }

  Revision? monthPlan(String month) => heads['plan:$month']?.first;
  Map<String, int> limits(String month) =>
      Map<String, int>.from(monthPlan(month)?.data['limits'] as Map? ?? {});
  int remaining(String month, [String? category]) {
    final p = monthPlan(month);
    if (p == null) throw const FormatException('Задайте месячный план');
    return category == null
        ? (p.data['total'] as int) - planExpenses(month)
        : (limits(month)[category] ?? p.data['total'] as int) -
              planExpenses(month, category);
  }

  void reallocate(String month, String from, String to, int amount) {
    _amount(amount);
    final values = limits(month);
    if (from == to ||
        !values.containsKey(from) ||
        !values.containsKey(to) ||
        remaining(month, from) < amount) {
      throw const FormatException('Недостаточно свободного лимита');
    }
    values[from] = values[from]! - amount;
    values[to] = values[to]! + amount;
    plan(month, monthPlan(month)!.data['total'] as int, values);
  }

  String goal(String name, int target, {String? deadline}) {
    _amount(target);
    if (name.trim().isEmpty) {
      throw const FormatException('Укажите название цели');
    }
    if (deadline != null && deadline.isNotEmpty) parseDate(deadline);
    return _put('goal', {
      'name': name,
      'target': target,
      if (deadline != null && deadline.isNotEmpty) 'deadline': deadline,
    });
  }

  void contribute(String goal, int amount, String date) {
    _amount(amount);
    final now = parseDate(date);
    if (record(goal).kind != 'goal') {
      throw const FormatException('Цель не найдена');
    }
    final through = nextIncome(now) ?? DateTime(now.year, now.month + 1, 0);
    final assigned =
        paymentPlan(now, through)
            .where(
              (item) =>
                  item['goal'] == goal &&
                  !parseDate(item['date'] as String).isAfter(through),
            )
            .fold<int>(0, (sum, item) => sum + (item['missing'] as int)) +
        (goal == bufferGoal ? max(0, bufferTarget - saved(goal)) : 0);
    if (amount > max(0, everydayTotal - reserved(now) + assigned)) {
      throw const FormatException(
        'Недостаточно существующих денег для резерва',
      );
    }
    _put('contribution', {'goal': goal, 'amount': amount, 'date': date});
  }

  Map<String, int> _goalFunds(String goal, {String? except}) {
    final funds = {
      for (final e in records(
        'contribution',
      ).where((e) => e.data['goal'] == goal))
        e.entity: e.data['amount'] as int,
    };
    // Привязка к взносам не позволяет двум автономным оплатам поглотить будущие накопления.
    for (final op in records(
      'operation',
    ).where((e) => e.entity != except && e.data['goal'] == goal)) {
      final used = Map<String, int>.from(op.data['released'] as Map? ?? {});
      for (final entry in used.entries) {
        if (funds.containsKey(entry.key)) {
          funds[entry.key] = max(0, funds[entry.key]! - entry.value);
        }
      }
    }
    return funds;
  }

  int saved(String goal) =>
      _goalFunds(goal).values.fold(0, (sum, value) => sum + value);
  int recommended(String goal, DateTime now) {
    final d = record(goal).data,
        missing = max(0, (d['target'] as int) - saved(goal));
    if (d['deadline'] == null) return 0;
    final end = parseDate(d['deadline'] as String),
        months = max(1, (end.year - now.year) * 12 + end.month - now.month + 1);
    return (missing + months - 1) ~/ months;
  }

  String expected(
    int amount,
    String date, {
    String? id,
    bool? closed,
    bool? confirmed,
  }) {
    final previous = id == null ? <String, dynamic>{} : record(id).data;
    _amount(
      amount,
      signed: previous['source'] != null || previous['absence'] != null,
    );
    if (amount < 0) {
      throw const FormatException(
        'Ожидаемая сумма не может быть отрицательной',
      );
    }
    parseDate(date);
    return _put('expected', {
      ...previous,
      'amount': amount,
      'date': date,
      'closed': ?closed,
      'confirmed': ?confirmed,
      if (previous['source'] != null || previous['absence'] != null)
        'suppressed': amount == 0,
      if ((previous['source'] != null || previous['absence'] != null) &&
          (previous['amount'] != amount ||
              previous['date'] != date ||
              (confirmed != null && confirmed != previous['confirmed'])))
        'manual': true,
    }, id: id);
  }

  List<Revision> receivedIncomes(String expected) => records('operation')
      .where(
        (e) =>
            incomingTypes.contains(e.data['type']) &&
            e.data['expected'] == expected,
      )
      .toList();
  int received(String expected) => receivedIncomes(
    expected,
  ).fold(0, (sum, e) => sum + (e.data['amount'] as int));
  int expectedDifference(String expected) =>
      (record(expected).data['amount'] as int) - received(expected);
  String expectedStatus(Revision item, DateTime today) {
    final difference = expectedDifference(item.entity);
    if (item.data['closed'] == true) return 'Закрыто';
    if (item.data['suppressed'] == true) return 'Исключено из расчёта';
    if (difference < 0) return 'Переплата';
    if (difference == 0) return 'Получено';
    if ((item.data['date'] as String).compareTo(dateKey(today)) < 0) {
      return 'Задержано — уточните дату';
    }
    return received(item.entity) > 0 ? 'Получено частично' : 'Ожидается';
  }

  List<Revision> get expectations => records('expected')
    ..sort(
      (a, b) => (a.data['date'] as String).compareTo(b.data['date'] as String),
    );
  DateTime? nextIncome(DateTime today) {
    final dates = expectations.where(
      (e) =>
          e.data['closed'] != true &&
          e.data['suppressed'] != true &&
          e.data['confirmed'] != false &&
          expectedDifference(e.entity) > 0 &&
          (e.data['date'] as String).compareTo(dateKey(today)) >= 0,
    );
    return dates.isEmpty ? null : parseDate(dates.first.data['date'] as String);
  }

  String payment(
    String name,
    int amount,
    String date, {
    bool monthly = true,
    bool yearly = false,
    String? goal,
  }) {
    _amount(amount);
    parseDate(date);
    if (name.trim().isEmpty) {
      throw const FormatException('Укажите название платежа');
    }
    if (goal != null && record(goal).kind != 'goal') {
      throw const FormatException('Цель не найдена');
    }
    if (goal != null && goal == bufferGoal) {
      throw const FormatException(
        'Цель подушки нельзя одновременно использовать для платежей',
      );
    }
    return _put('payment', {
      'name': name,
      'amount': amount,
      'date': date,
      'monthly': monthly && !yearly,
      if (yearly) 'yearly': true,
      'goal': ?goal,
    });
  }

  List<Map<String, dynamic>> duePayments(DateTime through) {
    final result = <Map<String, dynamic>>[];
    for (final p in records(
      'payment',
    ).where((p) => p.data['template'] == null)) {
      final start = parseDate(p.data['date'] as String);
      var found = false;
      for (var i = 0; i < 1200; i++) {
        final month = DateTime(
              start.year,
              start.month + i * (p.data['yearly'] == true ? 12 : 1),
              1,
            ),
            day = min(start.day, DateTime(month.year, month.month + 1, 0).day);
        final date = DateTime(month.year, month.month, day),
            key = '${p.entity}:${dateKey(date)}';
        final override = heads['payment:$key']?.first.data;
        final item = <String, dynamic>{
          ...p.data,
          'date': dateKey(date),
          ...?override,
          'key': key,
          'template': p.entity,
        };
        if ((heads['paid:$key'] == null ||
                heads['paid:$key']!.first.data['cancelled'] == true) &&
            (!parseDate(item['date'] as String).isAfter(through) || !found)) {
          result.add(item);
          found = true;
        }
        if ((!date.isBefore(through) && found) ||
            (p.data['monthly'] != true && p.data['yearly'] != true)) {
          break;
        }
      }
    }
    return result..sort((a, b) {
      final byDate = (a['date'] as String).compareTo(b['date'] as String);
      return byDate != 0
          ? byDate
          : (a['key'] as String).compareTo(b['key'] as String);
    });
  }

  List<Map<String, dynamic>> paymentPlan(DateTime now, DateTime through) {
    final available = <String, int>{};
    return duePayments(through).map((item) {
      final goal = item['goal'] as String?;
      var funded = 0;
      if (goal != null) {
        available.putIfAbsent(goal, () => saved(goal));
        funded = min(item['amount'] as int, available[goal]!);
        available[goal] = available[goal]! - funded;
      }
      final date = parseDate(item['date'] as String),
          months = max(
            1,
            (date.year - now.year) * 12 + date.month - now.month + 1,
          ),
          missing = (item['amount'] as int) - funded;
      return {
        ...item,
        'funded': funded,
        'missing': missing,
        'recommended': (missing + months - 1) ~/ months,
      };
    }).toList();
  }

  void changePayment(
    Map<String, dynamic> item,
    int amount,
    String date, {
    String? goal,
    bool clearGoal = false,
  }) {
    _amount(amount);
    parseDate(date);
    final selectedGoal = clearGoal ? null : goal ?? item['goal'] as String?;
    if (selectedGoal != null && record(selectedGoal).kind != 'goal') {
      throw const FormatException('Цель не найдена');
    }
    if (selectedGoal != null && selectedGoal == bufferGoal) {
      throw const FormatException(
        'Цель подушки нельзя одновременно использовать для платежей',
      );
    }
    _put('payment', {
      'name': item['name'],
      'amount': amount,
      'date': date,
      'monthly': item['monthly'] == true,
      if (item['yearly'] == true) 'yearly': true,
      'template': item['template'],
      'key': item['key'],
      'goal': selectedGoal,
    }, id: 'payment:${item['key']}');
  }

  void pay(Map<String, dynamic> item, String account, int actual, String date) {
    final id = 'paid:${item['key']}';
    if (heads.containsKey(id) && record(id).data['cancelled'] != true) return;
    operation(
      'expense',
      account,
      actual,
      date,
      category: 'Обязательные платежи',
      note: item['name'] as String,
      id: id,
      payment: item['key'] as String,
      goal: item['goal'] as String?,
    );
  }

  int _assignedReserves(DateTime now) {
    final through = nextIncome(now) ?? DateTime(now.year, now.month + 1, 0);
    return records(
          'goal',
        ).fold<int>(0, (sum, goal) => sum + saved(goal.entity)) +
        paymentPlan(now, through).fold<int>(
          0,
          (sum, item) =>
              sum +
              (item['goal'] != null &&
                      parseDate(item['date'] as String).isAfter(through)
                  ? 0
                  : item['missing'] as int),
        );
  }

  int get bufferTarget => preferences['bufferTarget'] as int? ?? 0;
  String? get bufferGoal =>
      bufferTarget > 0 ? preferences['bufferGoal'] as String? : null;
  bool get bufferOverlap =>
      bufferGoal != null &&
      records('payment').any((e) => e.data['goal'] == bufferGoal);
  void configureBuffer(int target, {String? goal}) {
    _amount(target, signed: true);
    if (target < 0) {
      throw const FormatException('Подушка не может быть отрицательной');
    }
    if (target > 0 &&
        goal != null &&
        (record(goal).kind != 'goal' ||
            records('payment').any((e) => e.data['goal'] == goal))) {
      throw const FormatException(
        'Для подушки выберите цель без связанных платежей',
      );
    }
    settings({'bufferTarget': target, 'bufferGoal': target == 0 ? null : goal});
  }

  int reserved(DateTime now) =>
      _assignedReserves(now) +
      max(0, bufferTarget - (bufferGoal == null ? 0 : saved(bufferGoal!)));
  int bufferFunded(DateTime now) =>
      min(bufferTarget, max(0, everydayTotal - (reserved(now) - bufferTarget)));
  int bufferMissing(DateTime now) => bufferTarget - bufferFunded(now);

  List<BufferDay> bufferCalendar(DateTime now) {
    if (bufferTarget == 0) return [];
    if (bufferOverlap || conflicts.isNotEmpty || receiptProblems.isNotEmpty) {
      return [
        BufferDay(
          dateKey(now),
          null,
          null,
          'Сначала устраните конфликты и пересечение резервов',
        ),
      ];
    }
    final today = DateTime(now.year, now.month, now.day),
        income = nextIncome(today),
        limit = DateTime(today.year, today.month, today.day + 30),
        end = income != null && income.isBefore(limit) ? income : limit;
    final payments = paymentPlan(today, end),
        due = <String, List<Map<String, dynamic>>>{};
    for (final item in payments) {
      final date = parseDate(item['date'] as String);
      if (!date.isBefore(end)) continue;
      final key = date.isBefore(today) ? dateKey(today) : dateKey(date);
      (due[key] ??= []).add(item);
    }
    int cash = everydayTotal;
    int otherGoals =
        records('goal').fold<int>(0, (sum, goal) => sum + saved(goal.entity)) -
        (bufferGoal == null ? 0 : min(bufferTarget, saved(bufferGoal!)));
    final result = <BufferDay>[];
    var month = '';
    int plan = 0, elapsed = 0, days = 1;
    String? missingMonth;
    for (
      var date = today;
      date.isBefore(end);
      date = DateTime(date.year, date.month, date.day + 1)
    ) {
      final key = monthKey(date);
      if (key != month) {
        month = key;
        if (monthPlan(key) == null) missingMonth ??= key;
        if (missingMonth == null) plan = max(0, remaining(key));
        elapsed = 0;
        days = DateTime(date.year, date.month + 1, 0).day - date.day + 1;
      }
      if (missingMonth != null) {
        result.add(
          BufferDay(
            dateKey(date),
            null,
            null,
            'Нет месячного плана на $missingMonth',
          ),
        );
        continue;
      }
      // Разница накопленных округлений сохраняет точную сумму плана за месяц.
      cash -=
          (plan * (elapsed + 1) + days - 1) ~/ days -
          (plan * elapsed + days - 1) ~/ days;
      elapsed++;
      for (final item in due[dateKey(date)] ?? <Map<String, dynamic>>[]) {
        cash -= item['amount'] as int;
        otherGoals -= item['funded'] as int;
      }
      result.add(
        BufferDay(
          dateKey(date),
          cash,
          min(bufferTarget, max(0, bufferTarget + otherGoals - cash)),
        ),
      );
    }
    return result;
  }

  String get operationSignature => sha256
      .convert(
        utf8.encode(
          ([
            for (final e in records('operation')) e.id,
            for (final a in savingsAccounts) a.id,
          ]..sort()).join(','),
        ),
      )
      .toString();
  void confirmFresh(DateTime now) => _put('freshness', {
    'date': dateKey(now),
    'signature': operationSignature,
  });
  String? get freshDate {
    final signature = operationSignature;
    final dates =
        records('freshness')
            .where((e) => e.data['signature'] == signature)
            .map((e) => e.data['date'] as String)
            .toList()
          ..sort();
    return dates.isEmpty ? null : dates.last;
  }

  void completeReview(DateTime now) {
    final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(Duration(days: now.weekday - 1)),
        id = 'review:${dateKey(start)}';
    if (!heads.containsKey(id)) {
      _put('review', {
        'week': dateKey(start),
        'completed': dateKey(now),
      }, id: id);
    }
  }

  void settings(Map<String, dynamic> values) =>
      _put('settings', {...preferences, ...values}, id: 'settings');
  Map<String, dynamic> get preferences => heads['settings']?.first.data ?? {};
  Purchase purchase(int amount, String category, DateTime today) {
    _amount(amount);
    category = category.trim();
    if (category.isEmpty) {
      throw const FormatException('Укажите категорию покупки');
    }
    return _purchase(amount, category, today);
  }

  // Общая оценка без привязки к лимиту отдельной категории.
  Purchase spendingCapacity(DateTime today) => _purchase(1, null, today);

  Purchase _purchase(int amount, String? category, DateTime today) {
    final reasons = <String>[...receiptProblems],
        income = nextIncome(today),
        horizon = income ?? DateTime(today.year, today.month + 1, 1);
    if (income == null) reasons.add('Укажите дату следующего дохода');
    if (income == null &&
        expectations.any(
          (e) =>
              e.data['confirmed'] == false &&
              e.data['suppressed'] != true &&
              e.data['closed'] != true &&
              expectedDifference(e.entity) > 0 &&
              (e.data['date'] as String).compareTo(dateKey(today)) >= 0,
        )) {
      reasons.add(
        'Предварительные поступления не задают надёжный горизонт покупки',
      );
    }
    if (bufferOverlap) reasons.add('Разделите цель подушки и резервы платежей');
    if (conflicts.isNotEmpty) {
      reasons.add('Разрешите конфликты перед достоверной оценкой');
    }
    final current = monthKey(today);
    if (monthPlan(current) == null) reasons.add('Нет плана на $current');
    var month = DateTime(today.year, today.month, 1);
    while (month.isBefore(horizon)) {
      if (monthKey(month) != current && monthPlan(monthKey(month)) == null) {
        reasons.add('Нет плана на ${monthKey(month)}');
      }
      month = DateTime(month.year, month.month + 1, 1);
    }
    final fresh = freshDate == dateKey(today);
    if (reasons.isNotEmpty) {
      return Purchase(null, dateKey(horizon), reasons, false, fresh);
    }
    final free = everydayTotal - reserved(today),
        general = remaining(current),
        categoryLeft = limits(current).containsKey(category)
            ? remaining(current, category)
            : general;
    int provision(int cost) {
      var sum = 0, start = DateTime(today.year, today.month, today.day);
      while (start.isBefore(horizon)) {
        final end = DateTime(start.year, start.month + 1, 1),
            segmentEnd = horizon.isBefore(end) ? horizon : end;
        final days = DateTime.utc(
          segmentEnd.year,
          segmentEnd.month,
          segmentEnd.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
        final remainingDays = DateTime.utc(
          end.year,
          end.month,
          end.day,
        ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
        final left = max(
          0,
          remaining(monthKey(start)) - (monthKey(start) == current ? cost : 0),
        );
        sum += (left * days + remainingDays - 1) ~/ remainingDays;
        start = end;
      }
      return sum;
    }

    var low = 0, high = max(0, min(free, min(general, categoryLeft)));
    if (free < provision(0)) high = 0;
    while (low < high) {
      final mid = (low + high + 1) ~/ 2;
      if (free - mid >= provision(mid)) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    if (amount > free) reasons.add('Не хватает денег после резервов');
    if (bufferTarget > 0 &&
        (amount > free || free - amount < provision(amount))) {
      reasons.add('Покупка нарушает защищённую финансовую подушку');
    }
    if (amount > general) reasons.add('Превышается общий месячный бюджет');
    if (amount > categoryLeft) reasons.add('Не хватает лимита категории');
    if (free - amount < provision(amount)) {
      reasons.add('Не хватает на повседневные расходы до дохода');
    }
    return Purchase(low, dateKey(horizon), reasons, reasons.isEmpty, fresh);
  }

  Map<String, dynamic> export(String budget, String? syncedAt) => {
    'format': 'poluchka',
    'version': 1,
    'currency': 'RUB',
    'moneyUnit': 'kopeck',
    'budget': budget,
    'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'lastSyncedAt': syncedAt,
    'events': toJson(),
    'conflicts': conflicts.map((e) => e.id).toList(),
  };
}

String _canonical(dynamic value) {
  if (value is Map) {
    final keys = value.keys.map((e) => e.toString()).toList()..sort();
    return '{${keys.map((k) => '${jsonEncode(k)}:${_canonical(value[k])}').join(',')}}';
  }
  if (value is List) return '[${value.map(_canonical).join(',')}]';
  return jsonEncode(value);
}

extension KopecksText on int {
  String toStringAsFixedKopecks() =>
      '${this < 0 ? '-' : ''}${abs() ~/ 100}.${(abs() % 100).toString().padLeft(2, '0')}';
}
