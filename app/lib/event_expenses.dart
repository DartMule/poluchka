part of 'budget.dart';

class EventCosts {
  final List<Revision> expenses, compensations, benefits;
  final List<Map<String, dynamic>> planned;
  final int plan, actual, refunded, compensationReceived, reserves, remaining;
  EventCosts(
    this.expenses,
    this.compensations,
    this.benefits,
    this.planned,
    this.plan,
    this.actual,
    this.refunded,
    this.compensationReceived,
    this.reserves,
    this.remaining,
  );
}

extension EventExpenses on Budget {
  void linkEvent(String entity, String event, {String label = ''}) {
    final item = record(entity);
    if (record(event).kind != 'incomeAbsence' ||
        !(item.kind == 'operation' && item.data['type'] == 'expense' ||
            item.kind == 'payment' &&
                item.data['monthly'] != true &&
                item.data['yearly'] != true &&
                item.data['template'] == null ||
            item.kind == 'expected' &&
                item.data['source'] == null &&
                item.data['absence'] == null)) {
      throw const FormatException(
        'Свяжите расход, разовый платёж или ручное ожидание компенсации',
      );
    }
    _put('eventLink', {
      'event': event,
      'record': entity,
      'label': label.trim(),
    }, id: 'eventlink:$entity');
  }

  String? eventForRecord(String id) {
    final direct = heads['eventlink:$id']?.first.data['event'] as String?;
    if (direct != null) return direct;
    final item = heads[id]?.first;
    final payment = item?.data['payment'] as String?;
    if (payment != null && payment.contains(':')) {
      return heads['eventlink:${payment.substring(0, payment.lastIndexOf(':'))}']
              ?.first
              .data['event']
          as String?;
    }
    return null;
  }

  EventCosts eventCosts(String event, DateTime now) {
    if (record(event).kind != 'incomeAbsence') {
      throw const FormatException('Выберите событие');
    }
    final expenses = records('operation')
        .where(
          (e) =>
              e.data['type'] == 'expense' && eventForRecord(e.entity) == event,
        )
        .toList();
    final compensations = expectations
        .where((e) => eventForRecord(e.entity) == event)
        .toList();
    final benefits = expectations
        .where((e) => e.data['absence'] == event)
        .toList();
    final templates = records(
      'payment',
    ).where((e) => eventForRecord(e.entity) == event).toList();
    final planned = <Map<String, dynamic>>[];
    var plan = 0,
        actual = 0,
        refunded = 0,
        compensationReceived = 0,
        reserves = 0,
        remaining = 0;

    for (final t in templates) {
      final key = '${t.entity}:${t.data['date']}',
          d = {...t.data, ...?heads['payment:$key']?.first.data};
      final paid =
          heads['paid:$key'] != null &&
          heads['paid:$key']!.first.data['cancelled'] != true;
      plan += d['amount'] as int;
      if (!paid) remaining += d['amount'] as int;

      planned.add({...d, 'paid': paid, 'entity': t.entity});
    }
    for (final e in expenses) {
      actual += e.data['amount'] as int;
      refunded += credited(e.entity);
    }
    final receipts = <String>{};
    for (final e in compensations) {
      for (final op in receivedIncomes(e.entity)) {
        if (!receipts.add(op.entity)) continue;
        compensationReceived += op.data['amount'] as int;
        // Распределённые возмещения уже включены в credited исходного расхода.
        if (receiptTypes.contains(op.data['type'])) {
          for (final expense in expenses) {
            final allocation =
                (op.data['allocations'] as Map?)?[expense.entity] as int? ?? 0;
            compensationReceived -= allocation;
          }
        }
      }
    }
    if (planned.isNotEmpty) {
      final dates = planned.map((p) => p['date'] as String).toList()..sort();
      for (final p in paymentPlan(now, parseDate(dates.last))) {
        if (templates.any((t) => t.entity == p['template'])) {
          reserves += p['funded'] as int;
        }
      }
    }
    return EventCosts(
      expenses,
      compensations,
      benefits,
      planned,
      plan,
      actual,
      refunded,
      compensationReceived,
      reserves,
      remaining,
    );
  }
}
