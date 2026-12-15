import 'package:flutter/material.dart';
import 'budget.dart';
import 'design_system.dart';
import 'repository.dart';
import 'entry_dialog.dart';

class EventExpensesPanel extends StatefulWidget {
  final Repository repository;
  const EventExpensesPanel({super.key, required this.repository});
  @override
  State<EventExpensesPanel> createState() => _EventExpensesPanelState();
}

class _EventExpensesPanelState extends State<EventExpensesPanel> {
  Budget get b => widget.repository.budget;
  String? selected;
  Map<String, String> get events => {
    for (final e in b.records('incomeAbsence', includeCancelled: true))
      e.entity:
          '${absenceTypes[e.data['type']]} ${e.data['start']} — ${e.data['end']}${e.data['cancelled'] == true ? ' · отменено' : ''}',
  };
  String get event =>
      events.containsKey(selected) ? selected! : events.keys.first;
  Future<void> link() => edit(
    context,
    'Связать запись с событием',
    [
      FieldSpec(
        'event-record',
        'Существующая запись',
        choices: {
          for (final e
              in b
                  .records('operation')
                  .where((e) => e.data['type'] == 'expense'))
            e.entity:
                'Расход ${e.data['date']} · ${e.data['category']} · ${rub(e.data['amount'] as int)}',
          for (final e
              in b
                  .records('payment')
                  .where(
                    (e) =>
                        e.data['monthly'] != true &&
                        e.data['yearly'] != true &&
                        e.data['template'] == null,
                  ))
            e.entity: 'План ${e.data['name']} · ${e.data['date']}',
          for (final e in b.expectations.where(
            (e) => e.data['source'] == null && e.data['absence'] == null,
          ))
            e.entity:
                'Компенсация ${e.data['date']} · ${rub(e.data['amount'] as int)}',
        },
      ),
      const FieldSpec('event-label', 'Описание / плательщик'),
    ],
    (v) => widget.repository.change(
      (b) => b.linkEvent(v['event-record']!, event, label: v['event-label']!),
    ),
  );
  Future<void> planned() => edit(
    context,
    'Расход события',
    [
      const FieldSpec('event-name', 'Название / категория'),
      const FieldSpec('event-amount', 'Сумма, RUB', numeric: true),
      FieldSpec(
        'event-date',
        'Дата, ГГГГ-ММ-ДД',
        value: dateKey(DateTime.now()),
      ),
      FieldSpec(
        'event-goal',
        'Резерв цели',
        value: 'none',
        choices: {
          'none': 'Без цели',
          for (final e in b.records('goal')) e.entity: e.data['name'] as String,
        },
      ),
    ],
    (v) => widget.repository.change((b) {
      final id = b.payment(
        v['event-name']!,
        money(v['event-amount']!),
        v['event-date']!,
        monthly: false,
        goal: v['event-goal'] == 'none' ? null : v['event-goal'],
      );
      b.linkEvent(id, event);
    }),
  );
  Future<void> compensation() => edit(
    context,
    'Ожидаемая компенсация',
    [
      const FieldSpec('event-payer', 'Работодатель / страховая / плательщик'),
      const FieldSpec('event-amount', 'Сумма, RUB', numeric: true),
      FieldSpec(
        'event-date',
        'Дата, ГГГГ-ММ-ДД',
        value: dateKey(DateTime.now()),
      ),
      const FieldSpec(
        'event-confirmed',
        'Определённость',
        value: 'no',
        choices: {'no': 'Предварительная', 'yes': 'Подтверждённая'},
      ),
    ],
    (v) => widget.repository.change((b) {
      final id = b.expected(
        money(v['event-amount']!),
        v['event-date']!,
        confirmed: v['event-confirmed'] == 'yes',
      );
      b.linkEvent(id, event, label: v['event-payer']!);
    }),
  );
  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const SizedBox.shrink();
    final costs = b.eventCosts(event, DateTime.now());
    return Column(
      spacing: 16,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const SectionHeading('Расходы отпуска и болезни'),
        DropdownButtonFormField<String>(
          key: ValueKey('event:$event'),
          initialValue: event,
          isExpanded: true,
          items: [
            for (final e in events.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() => selected = v),
        ),
        Text(
          'План ${rub(costs.plan)} · факт ${rub(costs.actual)} · возвраты/возмещения расходов ${rub(costs.refunded)} · другие полученные компенсации ${rub(costs.compensationReceived)}\nОсталось оплатить ${rub(costs.remaining)} · резервы целей ${rub(costs.reserves)}',
        ),
        const Text(
          'Ожидания не увеличивают деньги. Факт расхода привязывается без повторной записи. Отмена события сохраняет обязательства: оплату и компенсации нужно отдельно отменить или перенести. Для полученной компенсации используйте «Возмещение» и связь с ожиданием.',
        ),
        for (final p in costs.planned)
          Text(
            '${p['name']} · ${p['date']} · ${rub(p['amount'] as int)} · ${p['paid'] == true ? 'оплачено' : 'ожидается оплата'}',
          ),
        for (final e in costs.expenses)
          Text(
            'Факт ${e.data['date']} · ${e.data['category']} · ${rub(e.data['amount'] as int)}',
          ),
        for (final e in costs.compensations)
          Text(
            '${b.heads['eventlink:${e.entity}']!.first.data['label']} · ${e.data['date']} · ${rub(e.data['amount'] as int)} · ${b.expectedStatus(e, DateTime.now())} · получено ${rub(b.received(e.entity))}${e.data['confirmed'] == false ? ' · предварительно' : ''}',
          ),
        for (final e in costs.benefits)
          Text(
            'Выплата за событие ${e.data['date']} · ${rub(e.data['amount'] as int)} · ${b.expectedStatus(e, DateTime.now())}',
          ),
        const Text(
          'Уменьшение зарплаты и премий показано в предпросмотре доходов по правилам источника.',
        ),
        OutlinedButton(
          onPressed: planned,
          child: const Text('Добавить плановый расход события'),
        ),
        OutlinedButton(
          onPressed: link,
          child: const Text('Привязать существующую запись'),
        ),
        OutlinedButton(
          onPressed: compensation,
          child: const Text('Добавить компенсацию события'),
        ),
      ],
    );
  }
}
