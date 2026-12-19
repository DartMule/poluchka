import 'package:flutter/material.dart';
import 'budget.dart';
import 'dashboard.dart';
import 'design_system.dart';
import 'entry_dialog.dart';
import 'repository.dart';

List<FieldSpec> interestFields(Budget b, {Revision? account}) {
  final t = account?.terms;
  final now = DateTime.now();
  bool savings(Map<String, String> v) =>
      (account?.accountType.name ?? v['kind']) == 'savings';
  bool active(Map<String, String> v) =>
      account != null || v['kind'] == 'deposit' || savings(v);
  bool enabled(Map<String, String> v) => active(v) && v['interest'] == 'yes';
  bool minimum(Map<String, String> v) => savings(v) && v['basis'] == 'minimum';
  return [
    FieldSpec(
      'interest',
      'Начислять проценты',
      toggle: true,
      value: t != null || account != null ? 'yes' : 'no',
      visibleWhen: active,
    ),
    FieldSpec(
      'rate',
      'Ставка годовых, %',
      numeric: true,
      value: t?.rate.toStringAsFixedKopecks().replaceAll('.', ',') ?? '',
      visibleWhen: enabled,
    ),
    FieldSpec(
      'start',
      'Дата открытия',
      isDate: true,
      value: t?.start ?? dateKey(now),
      visibleWhen: enabled,
    ),
    FieldSpec(
      'end',
      'Дата окончания',
      isDate: true,
      value: t?.end ?? '',
      visibleWhen: (v) => enabled(v) && !savings(v),
    ),
    FieldSpec(
      'basis',
      'Начисление',
      choices: const {
        'daily': 'На ежедневный остаток',
        'minimum': 'На минимум за месяц · выплата в конце месяца',
      },
      value: t?.minimum == true ? 'minimum' : 'daily',
      visibleWhen: (v) => enabled(v) && savings(v),
    ),
    for (final deposit in [true, false])
      FieldSpec(
        deposit ? 'frequency' : 'savingFrequency',
        'Выплата процентов',
        choices: {
          for (final p in Payout.values)
            if (deposit || p != Payout.maturity) p.name: p.label,
        },
        value: (t?.payout ?? Payout.monthly).name,
        visibleWhen: (v) => enabled(v) && savings(v) != deposit && !minimum(v),
      ),
    FieldSpec(
      'day',
      'День выплаты · 31 — конец месяца',
      numeric: true,
      value: (t?.day ?? 31).toString(),
      visibleWhen: (v) =>
          enabled(v) &&
          !minimum(v) &&
          v[savings(v) ? 'savingFrequency' : 'frequency'] == 'monthly',
    ),
    FieldSpec(
      'target',
      'Зачислять проценты',
      value: t?.target ?? 'self',
      choices: {
        'self': 'На этот счёт · капитализация',
        for (final a in b.records('account'))
          if (a.entity != account?.entity) a.entity: a.accountLabel,
      },
      visibleWhen: enabled,
    ),
    FieldSpec(
      'topUp',
      'Разрешить пополнение',
      toggle: true,
      value: t?.topUp == false ? 'no' : 'yes',
      visibleWhen: enabled,
    ),
    FieldSpec(
      'withdraw',
      'Разрешить частичное снятие',
      toggle: true,
      value: t?.withdraw == false ? 'no' : 'yes',
      visibleWhen: enabled,
    ),
  ];
}

InterestTerms? readInterest(Map<String, String> v, AccountType type) {
  if (!type.isSavings || v['interest'] != 'yes') return null;
  final deposit = type == AccountType.deposit;
  final minimum = !deposit && v['basis'] == 'minimum';
  final payout = minimum
      ? Payout.monthly
      : Payout.values.byName(v[deposit ? 'frequency' : 'savingFrequency']!);
  if (v['rate']!.trim().isEmpty) {
    throw const FormatException('Укажите годовую ставку');
  }
  return InterestTerms(
    rate: percentage(v['rate']!),
    start: v['start']!,
    end: deposit && v['end']!.isNotEmpty ? v['end'] : null,
    payout: payout,
    day: payout == Payout.monthly && !minimum
        ? int.tryParse(v['day']!) ?? 0
        : 31,
    target: v['target'] == 'self' ? null : v['target'],
    minimum: minimum,
    topUp: v['topUp'] == 'yes',
    withdraw: v['withdraw'] == 'yes',
  )..validate(type);
}

class InterestPanel extends StatelessWidget {
  const InterestPanel({
    super.key,
    required this.account,
    required this.repository,
    required this.now,
  });
  final Revision account;
  final Repository repository;
  final DateTime now;
  Budget get budget => repository.budget;
  Future<void> configure(BuildContext context) => edit(
    context,
    'Проценты · ${account.data['name']}',
    interestFields(budget, account: account),
    (v) => repository.change((b) {
      if (b.record(account.entity).id != account.id) {
        throw const FormatException(
          'Счёт изменился. Откройте настройки заново.',
        );
      }
      b.setInterest(account.entity, readInterest(v, account.accountType));
    }),
    description:
        'Проценты считаются со следующего дня после открытия. Подтверждённые выплаты сохранятся.',
  );
  Future<void> confirm(BuildContext context, InterestPayment payment) => edit(
    context,
    'Зачисление процентов',
    [
      FieldSpec(
        'amount',
        'Банк зачислил, ₽',
        value: payment.amount.toStringAsFixedKopecks(),
        monetary: true,
        prominent: true,
      ),
      FieldSpec('date', 'Дата зачисления', isDate: true, value: payment.date),
    ],
    (v) => repository.change((b) {
      if (b.record(account.entity).id != account.id) {
        throw const FormatException('Условия изменились. Проверьте выплату.');
      }
      b.confirmInterest(
        account.entity,
        payment,
        money(v['amount']!),
        v['date']!,
        DateTime.now(),
      );
    }),
    description:
        '${account.data['name']} · по расчёту ${dashboardMoney(payment.amount)} за ${payment.date}. Счёт зачисления — ${budget.record(account.terms!.target ?? account.entity).data['name']}. Сверьте с банком.',
  );
  @override
  Widget build(BuildContext context) {
    final t = account.terms;
    final settings = TextButton.icon(
      key: ValueKey('terms:${account.entity}'),
      onPressed: () => configure(context),
      icon: const Icon(Icons.percent, size: 17),
      label: Text(t == null ? 'Настроить проценты' : 'Изменить условия'),
    );
    if (t == null) {
      return Align(alignment: Alignment.centerLeft, child: settings);
    }
    InterestReport r;
    try {
      r = budget.interestReport(account.entity, now);
    } on FormatException catch (e) {
      return Column(
        children: [
          StatusNotice(title: e.message, warning: true),
          settings,
        ],
      );
    }
    final next = r.next;
    final due = next != null && next.date.compareTo(dateKey(now)) <= 0;
    final style = Theme.of(context).textTheme;
    final rate = t.rate
        .toStringAsFixedKopecks()
        .replaceAll('.00', '')
        .replaceAll('.', ',');
    String shortDate(String key) => key.split('-').reversed.join('.');
    final rows = {
      'Начислено по расчёту': dashboardMoney(r.accrued),
      if (next != null)
        'Выплата ${shortDate(next.date)}': dashboardMoney(next.amount),
      if (t.end != null) 'Доход за срок · прогноз': dashboardMoney(r.income),
      if (t.end != null)
        'Остаток к ${shortDate(t.end!)}': dashboardMoney(r.finalBalance),
    };
    return SignalPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            '$rate% годовых · ${t.minimum ? 'минимум за месяц' : t.payout.label.toLowerCase()}',
            style: style.titleMedium,
          ),
          Text(
            t.target == null
                ? 'С капитализацией'
                : 'Зачисление на «${budget.record(t.target!).data['name']}»',
            style: style.bodySmall,
          ),
          for (final row in rows.entries)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(row.key),
                Text(row.value, style: style.titleMedium),
              ],
            ),
          if (!t.topUp || !t.withdraw)
            Text(
              [
                if (!t.topUp) 'Без пополнения',
                if (!t.withdraw) 'Без частичного снятия',
              ].join(' · '),
              style: style.bodySmall,
            ),
          if (due)
            FilledButton(
              key: ValueKey('confirm:${account.entity}'),
              onPressed: () => confirm(context, next),
              child: const Text('Подтвердить зачисление'),
            ),
          settings,
        ],
      ),
    );
  }
}
