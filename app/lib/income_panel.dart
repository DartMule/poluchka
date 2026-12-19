import 'package:flutter/material.dart';
import 'budget.dart';
import 'budget_views.dart' show chooseMonth;
import 'design_system.dart';
import 'repository.dart';
import 'entry_dialog.dart';

class IncomePanel extends StatefulWidget {
  final Repository repository;
  const IncomePanel({super.key, required this.repository});
  @override
  State<IncomePanel> createState() => _IncomePanelState();
}

class _IncomePanelState extends State<IncomePanel> {
  Budget get b => widget.repository.budget;
  final month = TextEditingController(text: monthKey(DateTime.now()));
  String? selectedSource, error, status;
  String target = 'salary';
  IncomePreview? preview;
  bool busy = false;
  Map<String, String> get sources => {
    for (final e in b.records('incomeSource'))
      e.entity: e.data['name'] as String,
  };
  String get source => sources.containsKey(selectedSource)
      ? selectedSource!
      : sources.keys.firstOrNull ?? '';
  @override
  void dispose() {
    month.dispose();
    super.dispose();
  }

  Future<void> editSource([Revision? item]) => edit(
    context,
    'Источник дохода',
    [
      FieldSpec(
        'income-name',
        'Работодатель / источник',
        value: item?.data['name'] as String? ?? '',
      ),
      FieldSpec(
        'source-start',
        'Начало работы',
        isDate: true,
        value: item?.data['start'] as String? ?? '',
      ),
      FieldSpec(
        'source-end',
        'Последний день работы',
        isDate: true,
        value: item?.data['end'] as String? ?? '',
      ),
    ],
    (v) => widget.repository.change((b) {
      b.incomeSource(
        v['income-name']!,
        id: item?.entity,
        start: v['source-start']!,
        end: v['source-end']!,
      );
    }),
  );

  Future<void> editRule([Revision? item]) {
    final rule = item == null
        ? IncomeRule(
            source: source,
            target: target,
            from: dateKey(incomePeriod(target, DateTime.now()).$1),
            amount: 0,
          )
        : IncomeRule.fromJson(item.data);
    final fields = <FieldSpec>[
      if (item == null)
        FieldSpec('rule-source', 'Источник', value: source, choices: sources),
      if (item == null)
        FieldSpec(
          'rule-target',
          'Вид выплаты',
          value: target,
          choices: incomeTargets,
        ),
      FieldSpec('rule-from', 'Действует с', isDate: true, value: rule.from),
      FieldSpec(
        'rule-proration',
        'Деление месяца для зарплаты',
        value: rule.proration,
        choices: const {
          'period': 'Только с начала периода',
          'calendar': 'По календарным дням',
          'working': 'По рабочим дням',
        },
      ),
      FieldSpec(
        'rule-fraction',
        'Доля ставки зарплаты, %',
        value: rule.fraction.toStringAsFixedKopecks(),
        numeric: true,
      ),
      FieldSpec(
        'rule-employment',
        'Премия за неполный период',
        value: rule.prorateEmployment ? 'yes' : 'no',
        choices: const {
          'no': 'Не уменьшать за неполный период',
          'yes': 'Учитывать даты начала и окончания',
        },
      ),
      FieldSpec(
        'rule-employment-calendar',
        'Календарь для премии',
        value: rule.employmentCalendar,
        choices: const {
          'calendar': 'Календарные дни',
          'working': 'Рабочие дни',
        },
      ),
      FieldSpec(
        'rule-amount',
        'База за полный расчётный период, RUB',
        value: rule.amount.toStringAsFixedKopecks(),
        monetary: true,
      ),
      FieldSpec(
        'rule-enabled',
        'Выплата включена',
        value: rule.enabled ? 'yes' : 'no',
        choices: const {'yes': 'Включена', 'no': 'Отключена'},
      ),
      ...[
        FieldSpec(
          'rule-bonus-basis',
          'База премии (без других премий и до влияния отсутствий)',
          value: rule.bonusBasis,
          choices: const {
            'fixed': 'Фиксированная сумма',
            'start': 'Зарплата на руки на начало × месяцы',
            'monthly': 'Сумма зарплат на руки по месяцам',
          },
        ),
        FieldSpec(
          'rule-bonus-rate',
          'Доля зарплатной базы, %',
          value: rule.bonusRate.toStringAsFixedKopecks(),
          numeric: true,
        ),
        FieldSpec(
          'rule-factor',
          'Коэффициент выполнения условий, %',
          value: rule.factor.toStringAsFixedKopecks(),
          numeric: true,
        ),
      ],
      FieldSpec(
        'rule-gross',
        'Как задана база',
        value: rule.gross ? 'yes' : 'no',
        choices: const {'no': 'Сумма на руки', 'yes': 'До удержаний'},
      ),
      FieldSpec(
        'rule-deduction',
        'Удержания, % (для суммы до удержаний)',
        value: rule.deduction.toStringAsFixedKopecks(),
        numeric: true,
      ),
      FieldSpec(
        'rule-payments',
        'День=доля в %; например 5=40; 20=60',
        value: rule.payments.entries
            .map((e) => '${e.key}=${e.value.toStringAsFixedKopecks()}')
            .join('; '),
      ),
      FieldSpec(
        'rule-offset',
        'Месяцев после последнего месяца периода (0–12)',
        value: '${rule.offset}',
        numeric: true,
      ),
      FieldSpec(
        'rule-shift',
        'Выплата в нерабочий день',
        value: rule.shift,
        choices: const {
          'none': 'Оставить дату',
          'previous': 'Перенести на предыдущий рабочий',
          'next': 'Перенести на следующий рабочий',
        },
      ),
      FieldSpec(
        'rule-weekdays',
        'Рабочие дни недели: 1 — пн, 7 — вс',
        value: rule.weekdays.join(','),
      ),
      FieldSpec(
        'rule-holidays',
        'Нерабочие даты через запятую, ГГГГ-ММ-ДД',
        value: rule.holidays.join(','),
      ),
      FieldSpec(
        'rule-workdays',
        'Дополнительные рабочие даты через запятую',
        value: rule.workdays.join(','),
      ),
      FieldSpec(
        'rule-rounding',
        'Округление до копейки',
        value: rule.rounding,
        choices: const {
          'floor': 'Вниз',
          'nearest': 'До ближайшей, половина вверх',
          'ceil': 'Вверх',
        },
      ),
      FieldSpec(
        'rule-confirmed',
        'Определённость поступления',
        value: rule.confirmed ? 'yes' : 'no',
        choices: const {
          'no': 'Предварительная оценка',
          'yes': 'Подтверждено для горизонта покупки',
        },
      ),
      for (final type in absenceTypes.keys) ...[
        FieldSpec(
          '$type-mode',
          '${absenceTypes[type]}: влияние',
          detail: true,
          value: (rule.effects[type] ?? const IncomeEffect()).mode,
          choices: const {
            'none': 'Не влияет',
            'proportional': 'Уменьшает пропорционально дням',
            'manual': 'Ручная поправка за период',
          },
        ),
        FieldSpec(
          '$type-basis',
          '${absenceTypes[type]}: база поправки',
          detail: true,
          value: (rule.effects[type] ?? const IncomeEffect()).basis,
          choices: const {
            'gross': 'К заданной исходной базе',
            'net': 'К исходной сумме на руки',
          },
        ),
        FieldSpec(
          '$type-calendar',
          '${absenceTypes[type]}: какие дни учитывать',
          detail: true,
          value: (rule.effects[type] ?? const IncomeEffect()).calendar,
          choices: const {
            'working': 'Рабочие по заданному календарю',
            'calendar': 'Календарные',
          },
        ),
        FieldSpec(
          '$type-rate',
          '${absenceTypes[type]}: доля уменьшения, %',
          detail: true,
          value: (rule.effects[type] ?? const IncomeEffect()).rate
              .toStringAsFixedKopecks(),
          numeric: true,
        ),
        FieldSpec(
          '$type-amount',
          '${absenceTypes[type]}: ручная поправка, RUB (+/−)',
          detail: true,
          value: (rule.effects[type] ?? const IncomeEffect()).amount
              .toStringAsFixedKopecks(),
          monetary: true,
        ),
      ],
    ];
    return edit(
      context,
      'Правила расчёта выплаты',
      fields,
      (v) => widget.repository.change((b) {
        final payments = <int, int>{};
        for (final entry
            in v['rule-payments']!
                .split(';')
                .where((e) => e.trim().isNotEmpty)) {
          final pair = entry.trim().split('=');
          if (pair.length != 2) {
            throw const FormatException('График: день=процент; день=процент');
          }
          final day = int.parse(pair[0].trim());
          if (payments.containsKey(day)) {
            throw const FormatException('Дни выплат не должны повторяться');
          }
          payments[day] = percentage(pair[1]);
        }
        List<String> dates(String key) => v[key]!
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        b.incomeRule(
          IncomeRule(
            source: item == null ? v['rule-source']! : rule.source,
            target: item == null ? v['rule-target']! : rule.target,
            from: v['rule-from']!,
            proration: v['rule-proration']!,
            fraction: percentage(v['rule-fraction']!),
            prorateEmployment: v['rule-employment'] == 'yes',
            employmentCalendar: v['rule-employment-calendar']!,
            amount: money(v['rule-amount']!),
            enabled: v['rule-enabled'] == 'yes',
            bonusBasis: v['rule-bonus-basis'] ?? 'fixed',
            bonusRate: percentage(v['rule-bonus-rate'] ?? '100'),
            factor: percentage(v['rule-factor'] ?? '100'),
            gross: v['rule-gross'] == 'yes',
            deduction: percentage(v['rule-deduction']!),
            payments: payments,
            offset: int.parse(v['rule-offset']!),
            shift: v['rule-shift']!,
            rounding: v['rule-rounding']!,
            confirmed: v['rule-confirmed'] == 'yes',
            weekdays: dates('rule-weekdays').map(int.parse).toList(),
            holidays: dates('rule-holidays'),
            workdays: dates('rule-workdays'),
            effects: {
              for (final type in absenceTypes.keys)
                type: IncomeEffect(
                  mode: v['$type-mode']!,
                  basis: v['$type-basis']!,
                  calendar: v['$type-calendar']!,
                  rate: percentage(v['$type-rate']!),
                  amount: money(v['$type-amount']!),
                ),
            },
          ),
        );
      }),
      detailsLabel: 'Как учитывать отсутствие',
      icon: Icons.calculate_outlined,
    );
  }

  Future<void> editAbsence([Revision? item]) => edit(
    context,
    'Период отсутствия',
    [
      if (item == null)
        FieldSpec(
          'absence-source',
          'Источник',
          value: source,
          choices: sources,
        ),
      FieldSpec(
        'absence-type',
        'Причина',
        value: item?.data['type'] as String? ?? 'vacation',
        choices: absenceTypes,
      ),
      FieldSpec(
        'absence-start',
        'Первый день',
        isDate: true,
        value: item?.data['start'] as String? ?? dateKey(DateTime.now()),
      ),
      FieldSpec(
        'absence-end',
        'Последний день включительно',
        isDate: true,
        value: item?.data['end'] as String? ?? dateKey(DateTime.now()),
      ),
      FieldSpec(
        'benefit-paid',
        'Оплата периода',
        value: (item?.data['benefit'] as Map?)?['paid'] == false ? 'no' : 'yes',
        choices: const {'yes': 'Оплачиваемый', 'no': 'Без оплаты'},
      ),
      FieldSpec(
        'benefit-amount',
        'Ручная сумма на руки, RUB (0 при дневной базе)',
        value: ((item?.data['benefit'] as Map?)?['amount'] as int? ?? 0)
            .toStringAsFixedKopecks(),
        monetary: true,
      ),
      FieldSpec(
        'benefit-daily',
        'Дневная база на руки, RUB (0 при ручной сумме)',
        value: ((item?.data['benefit'] as Map?)?['daily'] as int? ?? 0)
            .toStringAsFixedKopecks(),
        monetary: true,
      ),
      FieldSpec(
        'benefit-date',
        'Дата выплаты',
        isDate: true,
        value:
            (item?.data['benefit'] as Map?)?['date'] as String? ??
            dateKey(DateTime.now()),
      ),
      FieldSpec(
        'benefit-excluded',
        'Неоплачиваемые даты через запятую',
        value: ((item?.data['benefit'] as Map?)?['excluded'] as List? ?? [])
            .join(','),
      ),
      FieldSpec(
        'benefit-confirmed',
        'Определённость выплаты',
        value: (item?.data['benefit'] as Map?)?['confirmed'] == true
            ? 'yes'
            : 'no',
        choices: const {'no': 'Предварительная оценка', 'yes': 'Подтверждено'},
      ),
      FieldSpec(
        'benefit-provisional',
        'Дата окончания',
        value: (item?.data['benefit'] as Map?)?['provisional'] == true
            ? 'yes'
            : 'no',
        choices: const {
          'no': 'Окончание известно',
          'yes': 'Предполагаемая дата; окончание неизвестно',
        },
      ),
      FieldSpec(
        'benefit-rate',
        'Доля оплаты дневной базы, %',
        detail: true,
        value: ((item?.data['benefit'] as Map?)?['rate'] as int? ?? 10000)
            .toStringAsFixedKopecks(),
        numeric: true,
      ),
      FieldSpec(
        'benefit-min',
        'Минимум итоговой оценки, RUB',
        detail: true,
        value: ((item?.data['benefit'] as Map?)?['minimum'] as int? ?? 0)
            .toStringAsFixedKopecks(),
        monetary: true,
      ),
      FieldSpec(
        'benefit-max',
        'Максимум итоговой оценки, RUB',
        detail: true,
        value: ((item?.data['benefit'] as Map?)?['maximum'] as int? ?? maxMoney)
            .toStringAsFixedKopecks(),
        monetary: true,
      ),
      FieldSpec(
        'benefit-parts',
        'Части: дата=RUB; дата=RUB (0 последней — остаток); пусто — одна выплата',
        detail: true,
        value: [
          for (final part
              in (item?.data['benefit'] as Map?)?['parts'] as List? ?? [])
            '${part['date']}=${(part['amount'] as int).toStringAsFixedKopecks()}',
        ].join('; '),
      ),
      FieldSpec(
        'absence-state',
        'Состояние',
        value: item?.data['cancelled'] == true ? 'cancelled' : 'active',
        choices: const {
          'active': 'Учитывать период',
          'cancelled': 'Отменить период',
        },
      ),
    ],
    (v) => widget.repository.change((b) {
      b.incomeAbsence(
        item?.data['source'] as String? ?? v['absence-source']!,
        v['absence-type']!,
        v['absence-start']!,
        v['absence-end']!,
        id: item?.entity,
        cancelled: v['absence-state'] == 'cancelled',
        benefit: AbsenceBenefit(
          provisional: v['benefit-provisional'] == 'yes',
          rate: percentage(v['benefit-rate']!),
          minimum: money(v['benefit-min']!),
          maximum: money(v['benefit-max']!),
          parts: v['benefit-parts']!
              .split(';')
              .where((e) => e.trim().isNotEmpty)
              .map((e) {
                final pair = e.trim().split('=');
                if (pair.length != 2) {
                  throw const FormatException('Части: дата=сумма; дата=сумма');
                }
                return <String, dynamic>{
                  'date': pair[0].trim(),
                  'amount': money(pair[1]),
                };
              })
              .toList(),
          paid: v['benefit-paid'] == 'yes',
          amount: money(v['benefit-amount']!),
          daily: money(v['benefit-daily']!),
          date: v['benefit-date']!,
          excluded: v['benefit-excluded']!
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList(),
          confirmed: v['benefit-confirmed'] == 'yes',
        ),
      );
    }),
    detailsLabel: 'Ставка, границы и части выплаты',
    icon: Icons.event_busy_outlined,
  );

  @override
  Widget build(BuildContext context) => Column(
    spacing: 16,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionHeading('Расчёт ожидаемых доходов'),
      const Text(
        'Календарь и формулы задаются вручную. Изменение отсутствия обновляет его выплаты и уже рассчитанные периоды зарплаты и премий. Сохранение применяет пересчёт; пересечения нужно устранить изменением дат. Полученные деньги сохраняются.',
      ),
      for (final item in b.records('incomeSource'))
        ListTile(
          title: Text(item.data['name'] as String),
          onTap: () => editSource(item),
        ),
      OutlinedButton(
        onPressed: busy ? null : editSource,
        child: const Text('Добавить источник дохода'),
      ),
      if (sources.isNotEmpty) ...[
        FormSelect(
          key: ValueKey('income-source:$source'),
          label: 'Источник для расчёта',
          value: source,
          items: sources,
          onChanged: busy
              ? null
              : (value) => setState(() {
                  selectedSource = value;
                  preview = null;
                }),
        ),
        FormSelect(
          key: const Key('income-target'),
          label: 'Вид выплаты',
          value: target,
          items: incomeTargets,
          onChanged: busy
              ? null
              : (value) => setState(() {
                  target = value;
                  preview = null;
                }),
        ),
        for (final item
            in b
                .records('incomeRule')
                .where(
                  (e) =>
                      e.data['source'] == source && e.data['target'] == target,
                ))
          ListTile(
            title: Text(
              'С ${item.data['from']} · ${rub(item.data['amount'] as int)}',
            ),
            onTap: () => editRule(item),
          ),
        OutlinedButton(
          onPressed: busy ? null : editRule,
          child: const Text('Добавить правила дохода'),
        ),
        for (final item
            in b
                .records('incomeAbsence', includeCancelled: true)
                .where((e) => e.data['source'] == source))
          ListTile(
            title: Text(
              '${item.data['cancelled'] == true ? 'Отменено · ' : ''}${absenceTypes[item.data['type']]} · ${item.data['start']} — ${item.data['end']}',
            ),
            subtitle: Text(
              item.data['benefit'] == null
                  ? 'Оплата не настроена'
                  : (item.data['benefit'] as Map)['paid'] == false
                  ? 'Без оплаты'
                  : 'Выплата ${(item.data['benefit'] as Map)['date']}; влияние на зарплату и премии — по правилам',
            ),
            onTap: () => editAbsence(item),
          ),
        OutlinedButton(
          onPressed: busy ? null : editAbsence,
          child: const Text('Добавить период отсутствия'),
        ),
        SignalField(
          label: 'Расчётный месяц',
          child: TextField(
            key: const Key('income-month'),
            controller: month,
            enabled: !busy,
            decoration: signalOriginal(context)
                ? signalInput(
                    context,
                    hint: 'ГГГГ-ММ',
                    suffixIcon: IconButton(
                      tooltip: 'Выбрать месяц',
                      icon: const Icon(Icons.calendar_month_outlined),
                      onPressed: busy
                          ? null
                          : () async {
                              FocusScope.of(context).unfocus();
                              final picked = await chooseMonth(
                                context,
                                DateTime.tryParse('${month.text.trim()}-01') ??
                                    DateTime.now(),
                              );
                              if (mounted && picked != null) {
                                setState(() {
                                  month.text = picked;
                                  preview = null;
                                });
                              }
                            },
                    ),
                  )
                : const InputDecoration(
                    labelText: 'Месяц в расчётном периоде, ГГГГ-ММ',
                  ),
            onChanged: (_) => setState(() => preview = null),
          ),
        ),
        OutlinedButton(
          onPressed: busy
              ? null
              : () {
                  setState(() {
                    error = null;
                    status = null;
                    try {
                      preview = b.incomePreview(
                        source,
                        target,
                        month.text.trim(),
                      );
                    } catch (e) {
                      preview = null;
                      error = e.toString();
                    }
                  });
                },
          child: const Text('Предпросмотр доходов'),
        ),
      ],
      if (error != null) Text(error!, key: const Key('income-error')),
      if (status != null) Text(status!),
      if (preview case final IncomePreview p) ...[
        for (final text in p.explanation) Text(text),
        for (final text in p.problems) Text(text),
        for (final row in p.payments)
          Text(
            'Было ${row['before'] == null ? 'не задано' : '${(row['before'] as Map)['date']} · ${rub((row['before'] as Map)['amount'] as int)}'} → '
            '${(row['after'] as Map)['suppressed'] == true ? 'исключено из плана' : '${(row['after'] as Map)['date']} · ${rub((row['after'] as Map)['amount'] as int)}'}'
            '${row['manual'] == true ? ' · ручная правка сохранена, по расчёту ${rub(row['computed'] as int)}' : ''}',
          ),
        FilledButton(
          onPressed: busy || p.problems.isNotEmpty
              ? null
              : () async {
                  setState(() => busy = true);
                  try {
                    await widget.repository.change(
                      (b) => b.applyIncomePreview(p),
                    );
                    if (mounted) {
                      setState(() {
                        preview = null;
                        error = null;
                        status = 'План доходов обновлён';
                      });
                    }
                  } catch (e) {
                    if (mounted) setState(() => error = e.toString());
                  } finally {
                    if (mounted) setState(() => busy = false);
                  }
                },
          child: const Text('Применить расчёт доходов'),
        ),
      ],
    ],
  );
}
