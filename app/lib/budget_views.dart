import 'package:flutter/material.dart';
import 'budget.dart';
import 'dashboard.dart';
import 'interest_panel.dart';
import 'repository.dart';
import 'design_system.dart';

Future<String?> chooseMonth(BuildContext context, DateTime date) =>
    showDialog<String>(
      context: context,
      builder: (_) => _MonthPicker(date: date),
    );

class MonthControl extends StatelessWidget {
  final String month;
  final ValueChanged<String> onMonth;
  const MonthControl({super.key, required this.month, required this.onMonth});

  @override
  Widget build(BuildContext context) {
    final date = parseDate('$month-01');
    final console = signalOriginal(context);
    final row = Row(
      children: [
        IconButton(
          tooltip: 'Предыдущий месяц',
          icon: const Icon(Icons.chevron_left),
          onPressed: () =>
              onMonth(monthKey(DateTime(date.year, date.month - 1))),
        ),
        Expanded(
          child: TextButton.icon(
            onPressed: () async {
              final selected = await chooseMonth(context, date);
              if (context.mounted && selected != null) onMonth(selected);
            },
            icon: console
                ? null
                : const Icon(Icons.calendar_month_outlined, size: 18),
            label: Text(
              '${monthNames[date.month - 1]} ${date.year}',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Следующий месяц',
          icon: const Icon(Icons.chevron_right),
          onPressed: () =>
              onMonth(monthKey(DateTime(date.year, date.month + 1))),
        ),
      ],
    );
    if (!console) return row;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: row,
    );
  }
}

class _MonthPicker extends StatefulWidget {
  const _MonthPicker({required this.date});
  final DateTime date;
  @override
  State<_MonthPicker> createState() => _MonthPickerState();
}

class _MonthPickerState extends State<_MonthPicker> {
  late int year = widget.date.year;
  @override
  Widget build(BuildContext context) {
    final console = signalOriginal(context);
    final yearRow = Row(
      children: [
        IconButton(
          tooltip: 'Предыдущий год',
          onPressed: () => setState(() => year--),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(child: Text('$year', textAlign: TextAlign.center)),
        IconButton(
          tooltip: 'Следующий год',
          onPressed: () => setState(() => year++),
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
    final months = SizedBox(
      width: 300,
      child: Table(
        children: [
          for (var row = 0; row < 4; row++)
            TableRow(
              children: [
                for (var i = row * 3; i < row * 3 + 3; i++)
                  TextButton(
                    style: TextButton.styleFrom(
                      shape: console ? const RoundedRectangleBorder() : null,
                      side: console
                          ? BorderSide(
                              color: Theme.of(
                                context,
                              ).colorScheme.outlineVariant,
                            )
                          : null,
                      foregroundColor:
                          console &&
                              year == widget.date.year &&
                              i + 1 == widget.date.month
                          ? Colors.black
                          : null,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      backgroundColor:
                          year == widget.date.year && i + 1 == widget.date.month
                          ? console
                                ? Theme.of(context).colorScheme.primary
                                : Theme.of(context).colorScheme.primaryContainer
                          : null,
                    ),
                    onPressed: () =>
                        Navigator.pop(context, monthKey(DateTime(year, i + 1))),
                    child: Text(
                      monthNames[i].substring(0, 3),
                      semanticsLabel: monthNames[i],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
    if (console) {
      return SignalDialog(
        title: 'Выбор месяца',
        content: Column(children: [yearRow, months]),
        actions: [
          SignalDialogAction('Отмена', onPressed: () => Navigator.pop(context)),
          SignalDialogAction(
            'Текущий месяц',
            primary: true,
            onPressed: () => Navigator.pop(context, monthKey(DateTime.now())),
          ),
        ],
      );
    }
    return AlertDialog(
      scrollable: true,
      title: yearRow,
      content: months,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, monthKey(DateTime.now())),
          child: const Text('Текущий месяц'),
        ),
      ],
    );
  }
}

class HistoryView extends StatefulWidget {
  final Budget budget;
  final String month;
  final List<Revision> operations;
  final Map<String, String> labels;
  final ValueChanged<String> onMonth;
  final ValueChanged<Revision> onOperation;
  const HistoryView({
    super.key,
    required this.budget,
    required this.month,
    required this.operations,
    required this.labels,
    required this.onMonth,
    required this.onOperation,
  });
  @override
  State<HistoryView> createState() => _HistoryViewState();
}

bool matchesHistory(Revision op, String query) {
  final d = op.data;
  final date = (d['date'] as String).split('-').reversed.join('.');
  final text = '${d['category']} ${d['note'] ?? ''} ${d['date']} $date'
      .toLowerCase();
  final q = query.trim().toLowerCase();
  if (text.contains(q)) return true;
  try {
    return money(q) == (d['amount'] as int).abs();
  } on FormatException {
    return false;
  }
}

class _HistoryViewState extends State<HistoryView> {
  String query = '';
  String? kind;
  @override
  Widget build(BuildContext context) {
    final HistoryView(
      :budget,
      :operations,
      :labels,
      :month,
      :onMonth,
      :onOperation,
    ) = widget;
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final refunds = budget.receiptTotal(month, 'refund');
    final reimbursements = budget.receiptTotal(month, 'reimbursement');
    final groups = <String, List<Revision>>{};
    for (final op in operations) {
      if (kind != null && op.data['type'] != kind) continue;
      if (!matchesHistory(op, query)) continue;
      groups.putIfAbsent(op.data['date'] as String, () => []).add(op);
    }
    return AdaptiveColumns(
      primary: Column(
        key: const Key('history-summary'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          MonthControl(month: month, onMonth: onMonth),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Поиск за месяц',
              hintText: 'Категория, заметка, дата или сумма',
            ),
            onChanged: (value) => setState(() => query = value),
          ),
          Wrap(
            spacing: 6,
            children: [
              for (final entry in labels.entries)
                if (operations.any((op) => op.data['type'] == entry.key) ||
                    kind == entry.key)
                  ChoiceChip(
                    label: Text('Тип · ${entry.value}'),
                    selected: kind == entry.key,
                    onSelected: (selected) =>
                        setState(() => kind = selected ? entry.key : null),
                  ),
            ],
          ),
          if (query.isNotEmpty || kind != null)
            const Text('Итоги за весь месяц'),
          MetricPanel(
            children: [
              MoneyMetric.inline(
                label: 'Расходы',
                value: dashboardMoney(budget.expenses(month)),
                emphasized: true,
              ),
              MoneyMetric.inline(
                label: 'Доходы',
                value: dashboardMoney(budget.income(month)),
              ),
              if (refunds != 0)
                MoneyMetric.inline(
                  label: 'Возвраты',
                  value: dashboardMoney(refunds),
                ),
              if (reimbursements != 0)
                MoneyMetric.inline(
                  label: 'Возмещения',
                  value: dashboardMoney(reimbursements),
                ),
            ],
          ),
        ],
      ),
      secondary: Column(
        key: const Key('history-journal'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (groups.isEmpty && operations.isNotEmpty)
            const Text('Нет совпадений. Измените запрос или снимите фильтр.'),
          if (operations.isEmpty)
            const EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Здесь будет ваша история',
              message: 'В этом месяце операций пока нет',
            ),
          for (final day in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: signalOriginal(context)
                  ? SignalSectionTitle(
                      day.key == dateKey(now)
                          ? 'Сегодня'
                          : day.key == dateKey(yesterday)
                          ? 'Вчера'
                          : budgetDate(day.key),
                    )
                  : Text(
                      day.key == dateKey(now)
                          ? 'Сегодня'
                          : day.key == dateKey(yesterday)
                          ? 'Вчера'
                          : budgetDate(day.key),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            for (final op in day.value)
              HistoryOperation(
                budget: budget,
                operation: op,
                label: labels[op.data['type']] ?? 'Операция',
                onEdit: onOperation,
              ),
            const Divider(height: 1),
          ],
        ],
      ),
    );
  }
}

class HistoryOperation extends StatelessWidget {
  final Budget budget;
  final Revision operation;
  final String label;
  final ValueChanged<Revision> onEdit;
  const HistoryOperation({
    super.key,
    required this.budget,
    required this.operation,
    required this.label,
    required this.onEdit,
  });
  @override
  Widget build(BuildContext context) {
    final d = operation.data;
    final type = d['type'];
    final amount = d['amount'] as int;
    final signed = type == 'expense' || type == 'transfer' ? -amount : amount;
    final category = d['category'] as String? ?? '';
    final account = budget.record(d['account'] as String).data['name'];
    final details = [
      '$label · $account${d['to'] == null ? '' : ' → ${budget.record(d['to'] as String).data['name']}'}',
      if ((d['note'] as String? ?? '').isNotEmpty) d['note'] as String,
      if (type == 'expense' && budget.credited(operation.entity) != 0)
        'Возвращено/возмещено ${dashboardMoney(budget.credited(operation.entity))}',
      for (final entry in (d['allocations'] as Map? ?? {}).entries)
        '${budget.record(entry.key as String).data['date']} · ${budget.record(entry.key as String).data['category']} · ${dashboardMoney(entry.value as int)}',
    ];
    return DetailRow(
      key: ValueKey('history-operation:${operation.entity}'),
      movement: type as String,
      icon: type == 'expense'
          ? Icons.shopping_bag_outlined
          : type == 'transfer'
          ? Icons.swap_horiz
          : Icons.south_west,
      title: category.isEmpty ? label : category,
      value: '${signed > 0 ? '+' : ''}${dashboardMoney(signed)}',
      details: details.join('\n'),
      cancelled: d['cancelled'] == true,
      onTap: type == 'adjustment' && amount >= 0
          ? null
          : () => onEdit(operation),
    );
  }
}

class PlanView extends StatelessWidget {
  final Budget budget;
  final DateTime now;
  final String month;
  final List<Map<String, dynamic>> payments;
  final ValueChanged<String> onMonth;
  final VoidCallback onPlan, onExpected, onPayment, onGoal;
  final ValueChanged<Revision> onEditExpected, onContribute;
  final void Function(Map<String, dynamic>, bool) onPay;
  final Widget incomeSettings;
  const PlanView({
    super.key,
    required this.budget,
    required this.now,
    required this.month,
    required this.payments,
    required this.onMonth,
    required this.onPlan,
    required this.onExpected,
    required this.onPayment,
    required this.onGoal,
    required this.onEditExpected,
    required this.onContribute,
    required this.onPay,
    required this.incomeSettings,
  });
  @override
  Widget build(BuildContext context) {
    final plan = budget.monthPlan(month);
    final limits = budget.limits(month).entries.toList();
    return AdaptiveColumns(
      primary: Column(
        key: const Key('plan-budget'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              MonthControl(month: month, onMonth: onMonth),
              if (plan == null)
                const Text('Месячный план пока не задан')
              else ...[
                MetricPanel(
                  children: [
                    MoneyMetric.inline(
                      label: 'Осталось по плану',
                      value: dashboardMoney(budget.remaining(month)),
                      emphasized: true,
                    ),
                    MoneyMetric.inline(
                      label: 'Потрачено',
                      value: dashboardMoney(budget.planExpenses(month)),
                    ),
                  ],
                ),
                Text(
                  'План ${dashboardMoney(plan.data['total'] as int)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                for (var i = 0; i < limits.length; i++)
                  CategoryBudgetRow(
                    name: limits[i].key,
                    limit: limits[i].value,
                    remaining: budget.remaining(month, limits[i].key),
                    index: i,
                  ),
              ],
              FilledButton.icon(
                onPressed: onPlan,
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Настроить месячный план'),
              ),
            ],
          ),
          SignalDisclosure(
            title: const Text('Настроить расчёт доходов'),
            leading: const Icon(Icons.calculate_outlined, size: 20),
            children: [incomeSettings],
          ),
        ],
      ),
      secondary: Column(
        key: const Key('plan-obligations'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 28,
        children: [
          ContentSection(
            title: 'Ожидаемые доходы',
            icon: Icons.south_west,
            children: [
              Text(
                'Деньги ещё не поступили на счета',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (budget.expectations.isEmpty)
                Text(
                  'Добавьте ближайшее поступление, чтобы оценивать доступную сумму.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              for (final item in budget.expectations)
                ExpectedIncomeRow(
                  budget: budget,
                  item: item,
                  now: now,
                  onTap: () => onEditExpected(item),
                ),
              TextButton.icon(
                onPressed: onExpected,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Добавить ожидаемый доход'),
              ),
            ],
          ),
          ContentSection(
            title: 'Обязательные платежи',
            icon: Icons.event_note_outlined,
            children: [
              if (payments.isEmpty)
                Text(
                  'Предстоящих платежей пока нет',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              for (final item in payments) ...[
                DetailRow(
                  key: ValueKey('payment:${item['key']}'),
                  icon: Icons.receipt_long_outlined,
                  title: item['name'] as String,
                  value: dashboardMoney(item['amount'] as int),
                  details:
                      '${budgetDate(item['date'] as String)} · ${item['yearly'] == true
                          ? 'Ежегодно'
                          : item['monthly'] == true
                          ? 'Ежемесячно'
                          : 'Один раз'}${item['goal'] == null ? '' : '\nРезерв ${dashboardMoney(item['funded'] as int)} · не хватает ${dashboardMoney(item['missing'] as int)}\nРекомендация ${dashboardMoney(item['recommended'] as int)} в месяц · ${budget.record(item['goal'] as String).data['name']}'}',
                  onTap: () => onPay(item, true),
                  action: TextButton(
                    onPressed: () => onPay(item, false),
                    child: const Text('Оплатить'),
                  ),
                ),
                if (item['goal'] != null)
                  TextButton(
                    onPressed: () =>
                        onContribute(budget.record(item['goal'] as String)),
                    child: const Text('Зарезервировать на платёж'),
                  ),
              ],
              TextButton.icon(
                onPressed: onPayment,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Добавить платёж'),
              ),
            ],
          ),
          ContentSection(
            title: 'Цели накоплений',
            icon: Icons.flag_outlined,
            children: [
              if (budget.records('goal').isEmpty)
                Text(
                  'На что хотите накопить?',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              for (final item in budget.records('goal'))
                GoalRow(
                  budget: budget,
                  item: item,
                  now: now,
                  onTap: () => onContribute(item),
                ),
              TextButton.icon(
                onPressed: onGoal,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Добавить цель'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ExpectedIncomeRow extends StatelessWidget {
  final Budget budget;
  final Revision item;
  final DateTime now;
  final VoidCallback onTap;
  const ExpectedIncomeRow({
    super.key,
    required this.budget,
    required this.item,
    required this.now,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => DetailRow(
    key: ValueKey('expected:${item.entity}'),
    icon: item.data['confirmed'] == false
        ? Icons.schedule_outlined
        : Icons.south_west,
    title: budgetDate(item.data['date'] as String),
    value: dashboardMoney(item.data['amount'] as int),
    details:
        '${item.data['confirmed'] == false ? 'Предварительно · ' : ''}${budget.expectedStatus(item, now)}${item.data['manual'] == true ? ' · ручная правка' : ''}\n'
        'Получено ${dashboardMoney(budget.received(item.entity))} · ${budget.expectedDifference(item.entity) < 0 ? 'переплата' : 'недополучено'} ${dashboardMoney(budget.expectedDifference(item.entity).abs())}'
        '${budget.receivedIncomes(item.entity).map((op) => '\n${op.data['date']} · ${dashboardMoney(op.data['amount'] as int)} · ${budget.record(op.data['account'] as String).data['name']}').join()}',
    onTap: onTap,
    action: item.data['calculation'] == null
        ? null
        : TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (ctx) => signalOriginal(ctx)
                  ? SignalDialog(
                      title: 'Основание расчёта',
                      content: Text(item.data['calculation'] as String),
                      actions: [
                        SignalDialogAction(
                          'Закрыть',
                          primary: true,
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    )
                  : AlertDialog(
                      title: const Text('Основание расчёта'),
                      content: SingleChildScrollView(
                        child: Text(item.data['calculation'] as String),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Закрыть'),
                        ),
                      ],
                    ),
            ),
            child: const Text('Расчёт'),
          ),
  );
}

class GoalRow extends StatelessWidget {
  final Budget budget;
  final Revision item;
  final DateTime now;
  final VoidCallback onTap;
  const GoalRow({
    super.key,
    required this.budget,
    required this.item,
    required this.now,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final saved = budget.saved(item.entity),
        target = item.data['target'] as int;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        DetailRow(
          key: ValueKey('goal:${item.entity}'),
          icon: Icons.flag_outlined,
          title: item.data['name'] as String,
          value: '${dashboardMoney(saved)} / ${dashboardMoney(target)}',
          details: item.data['deadline'] == null
              ? 'Без срока'
              : 'До ${budgetDate(item.data['deadline'] as String)} · ${dashboardMoney(budget.recommended(item.entity, now))} в месяц',
          onTap: onTap,
        ),
        if (signalOriginal(context))
          SignalMeter(
            label: 'Накоплено на ${item.data['name']}',
            value: (saved / target).clamp(0, 1),
          )
        else
          LinearProgressIndicator(
            value: (saved / target).clamp(0, 1),
            minHeight: 5,
            borderRadius: BorderRadius.circular(4),
            backgroundColor: Theme.of(context).colorScheme.outlineVariant,
          ),
      ],
    );
  }
}

String syncLabel(String? value) {
  final date = DateTime.tryParse(value ?? '')?.toLocal();
  if (date == null) return 'Ещё не выполнялась';
  return '${date.day} ${monthDates[date.month - 1]} ${date.year}, ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

String budgetDate(String value) {
  final date = parseDate(value);
  return '${date.day} ${monthDates[date.month - 1]}${date.year == DateTime.now().year ? '' : ' ${date.year}'}';
}

class AccountsView extends StatelessWidget {
  final Repository repository;
  Budget get budget => repository.budget;
  final DateTime now;
  final VoidCallback onAccount;
  final ValueChanged<Revision> onReconcile;
  final void Function(Revision account, bool withdraw) onMove;
  final Widget operations, buffer;
  const AccountsView({
    super.key,
    required this.repository,
    required this.now,
    required this.onAccount,
    required this.onReconcile,
    required this.onMove,
    required this.operations,
    required this.buffer,
  });
  @override
  Widget build(BuildContext context) => AdaptiveColumns(
    primary: Column(
      key: const Key('accounts-summary'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        SignalPanel(
          highlight: true,
          child: SignalReadout(
            valueKey: const Key('total'),
            label: 'На всех счетах',
            value: dashboardMoney(budget.total),
          ),
        ),
        for (final savings in [
          false,
          if (budget.savingsAccounts.isNotEmpty) true,
        ])
          ContentSection(
            title: budget.savingsAccounts.isEmpty
                ? 'Остатки по счетам'
                : savings
                ? 'Накопления и вклады'
                : 'На каждый день',
            icon: savings ? Icons.savings_outlined : Icons.credit_card_outlined,
            children: [
              if ((savings ? budget.savingsAccounts : budget.everydayAccounts)
                      .length >
                  1)
                Text(
                  dashboardMoney(
                    savings ? budget.savingsTotal : budget.everydayTotal,
                  ),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              if (!savings && budget.everydayAccounts.isEmpty)
                const EmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Добавьте счёт для расходов',
                  message: 'Укажите остаток на карте или сумму наличных.',
                ),
              for (final account
                  in savings
                      ? budget.savingsAccounts
                      : budget.everydayAccounts) ...[
                DetailRow(
                  key: ValueKey('account:${account.entity}'),
                  icon: switch (account.accountType) {
                    AccountType.cash => Icons.payments_outlined,
                    AccountType.account => Icons.credit_card_outlined,
                    AccountType.deposit => Icons.account_balance_outlined,
                    AccountType.savings => Icons.savings_outlined,
                  },
                  title: account.data['name'] as String,
                  value: dashboardMoney(budget.balance(account.entity)),
                  details: account.accountType.label,
                  onTap: () => onReconcile(account),
                ),
                if (savings)
                  InterestPanel(
                    account: account,
                    repository: repository,
                    now: now,
                  ),
                if (savings && budget.everydayAccounts.isNotEmpty)
                  Row(
                    spacing: 8,
                    children: [
                      for (final withdraw in [false, true])
                        Expanded(
                          child: OutlinedButton.icon(
                            key: ValueKey(
                              '${withdraw ? 'withdraw' : 'deposit'}:${account.entity}',
                            ),
                            onPressed:
                                !account.canMove(withdraw, dateKey(now)) ||
                                    withdraw &&
                                        budget.balance(account.entity) <= 0
                                ? null
                                : () => onMove(account, withdraw),
                            icon: Icon(
                              withdraw ? Icons.north_east : Icons.south_west,
                              size: 16,
                            ),
                            label: Text(withdraw ? 'Снять' : 'Пополнить'),
                            style: OutlinedButton.styleFrom(
                              shape: signalOriginal(context)
                                  ? const RoundedRectangleBorder()
                                  : null,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
              if (!savings)
                TextButton.icon(
                  onPressed: onAccount,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Добавить счёт'),
                ),
            ],
          ),
      ],
    ),
    secondary: Column(
      key: const Key('accounts-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 28,
      children: [
        ContentSection(
          title: 'Операции',
          icon: Icons.swap_horiz,
          children: [operations],
        ),
        ContentSection(
          title: 'Резервы',
          icon: Icons.lock_outline,
          children: [
            DetailRow(
              icon: Icons.lock_outline,
              title: 'В резервах',
              value: dashboardMoney(budget.reserved(now)),
              details: 'Цели, обязательные платежи и подушка',
            ),
            DetailRow(
              icon: Icons.payments_outlined,
              title: 'После резервов',
              value: dashboardMoney(
                budget.everydayTotal - budget.reserved(now),
              ),
              details: 'Без вычета повседневного плана до дохода',
            ),
            if (budget.everydayTotal - budget.reserved(now) < 0)
              const StatusNotice(
                title: 'В плане есть дефицит',
                message: 'Проверьте остатки и пересмотрите резервы.',
                warning: true,
              ),
          ],
        ),
        buffer,
      ],
    ),
  );
}

class ReviewView extends StatelessWidget {
  final Budget budget;
  final DateTime now, weekStart;
  final String month;
  final List<Revision> operations;
  final Map<String, String> labels;
  final VoidCallback onConfirm, onComplete, onPlan;
  final ValueChanged<Revision> onOperation;
  final Widget companion;
  const ReviewView({
    super.key,
    required this.budget,
    required this.now,
    required this.weekStart,
    required this.month,
    required this.operations,
    required this.labels,
    required this.onConfirm,
    required this.onComplete,
    required this.onPlan,
    required this.onOperation,
    required this.companion,
  });
  @override
  Widget build(BuildContext context) {
    final completed = budget
        .records('review')
        .any((e) => e.data['week'] == dateKey(weekStart));
    return AdaptiveColumns(
      primary: Column(
        key: const Key('review-summary'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          ContentSection(
            title: 'Неделя с ${budgetDate(dateKey(weekStart))}',
            icon: Icons.favorite_outline,
            children: [
              MetricPanel(
                children: [
                  MoneyMetric.inline(
                    label: 'Расходы месяца',
                    value: dashboardMoney(budget.expenses(month)),
                    emphasized: true,
                  ),
                  if (budget.monthPlan(month) != null)
                    MoneyMetric.inline(
                      label: 'Осталось по плану',
                      value: dashboardMoney(budget.remaining(month)),
                    ),
                ],
              ),
              if (budget.monthPlan(month) == null)
                Text(
                  'Задайте месячный план, чтобы видеть остаток.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              StatusNotice(
                title: budget.freshDate == dateKey(now)
                    ? 'Данные актуальны на сегодня'
                    : 'Проверьте записи',
                message: budget.freshDate == null
                    ? 'Убедитесь, что все доходы и расходы внесены.'
                    : 'Последняя сверка: ${budgetDate(budget.freshDate!)}',
              ),
              if (budget.freshDate != dateKey(now))
                OutlinedButton.icon(
                  onPressed: onConfirm,
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Всё внесено на сегодня'),
                ),
              if (!completed)
                FilledButton.icon(
                  onPressed: onComplete,
                  icon: const Icon(Icons.done_all, size: 18),
                  label: const Text('Завершить обзор'),
                ),
              if (completed) const Text('Обзор этой недели завершён'),
              TextButton.icon(
                onPressed: onPlan,
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('Изменить план'),
              ),
            ],
          ),
        ],
      ),
      secondary: Column(
        key: const Key('review-operations'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 28,
        children: [
          ContentSection(
            title: 'Операции недели',
            icon: Icons.receipt_long_outlined,
            children: [
              if (operations.isEmpty)
                Text(
                  'За эту неделю операций пока нет',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              for (final op in operations)
                HistoryOperation(
                  budget: budget,
                  operation: op,
                  label: labels[op.data['type']] ?? 'Операция',
                  onEdit: onOperation,
                ),
            ],
          ),
          companion,
          if (budget.records('review').isNotEmpty)
            SignalDisclosure(
              title: const Text('Завершённые обзоры'),
              leading: const Icon(Icons.history, size: 20),
              children: [
                for (final review in budget.records('review').reversed)
                  DetailRow(
                    icon: Icons.check_circle_outline,
                    title:
                        'Неделя с ${budgetDate(review.data['week'] as String)}',
                    value: '',
                    details:
                        'Завершён ${budgetDate(review.data['completed'] as String)}',
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
