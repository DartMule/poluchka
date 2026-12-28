import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'budget.dart';
import 'design_system.dart';

const dashboardBreakpoint = 760.0;

const monthNames = [
  'Январь',
  'Февраль',
  'Март',
  'Апрель',
  'Май',
  'Июнь',
  'Июль',
  'Август',
  'Сентябрь',
  'Октябрь',
  'Ноябрь',
  'Декабрь',
];
const monthDates = [
  'января',
  'февраля',
  'марта',
  'апреля',
  'мая',
  'июня',
  'июля',
  'августа',
  'сентября',
  'октября',
  'ноября',
  'декабря',
];

String dashboardMoney(int value) {
  final whole = (value.abs() ~/ 100).toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]} ',
  );
  final cents = value.abs() % 100;
  return '${value < 0 ? '−' : ''}$whole${cents == 0 ? '' : ',${cents.toString().padLeft(2, '0')}'} ₽';
}

class BudgetDashboard extends StatelessWidget {
  final Budget budget;
  final DateTime now;
  final String month;
  final ValueChanged<String> onMonth;
  final ValueChanged<int> onNavigate;
  final ValueChanged<Revision> onOperation;
  final Widget? quickExpenses;
  final ValueChanged<Revision>? onRepeat;
  final VoidCallback onAccount;
  final VoidCallback? onSetup;
  final VoidCallback? onExpense, onIncome, onPlan, onExpected;
  final Map<String, String> operationLabels;
  const BudgetDashboard({
    super.key,
    required this.budget,
    required this.now,
    required this.month,
    required this.onMonth,
    required this.onNavigate,
    required this.onOperation,
    this.quickExpenses,
    this.onRepeat,
    required this.onAccount,
    this.onSetup,
    this.onExpense,
    this.onIncome,
    this.onPlan,
    this.onExpected,
    required this.operationLabels,
  });

  @override
  Widget build(BuildContext context) {
    if (budget.records('account').isEmpty) {
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SignalPanel(
            padding: 24,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Text(
                  'На счетах ${dashboardMoney(budget.total)}',
                  key: const Key('total'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                Text(
                  'Начните со счёта',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Text(
                  'Укажите, сколько сейчас на карте или наличными. Этот остаток не считается доходом.',
                ),
                FilledButton.icon(
                  onPressed: onAccount,
                  icon: const Icon(Icons.add),
                  label: const Text('Добавить счёт'),
                ),
                if (onSetup != null)
                  TextButton.icon(
                    icon: const Icon(Icons.checklist),
                    label: const Text('Настроить бюджет по шагам'),
                    onPressed: onSetup,
                  ),
                const Divider(height: 1),
                const SignalLabel(
                  'Прогноз расходов',
                  key: Key('spending-capacity'),
                ),
                const Text(
                  'После добавления счёта можно сразу записывать расходы. План и дату дохода можно указать позже.',
                ),
              ],
            ),
          ),
        ),
      );
    }
    final capacity = budget.spendingCapacity(now);
    final income = budget.nextIncome(now);
    final monthOptions = {
      for (final date in List.generate(
        12,
        (offset) => DateTime(now.year, now.month - offset),
      ))
        monthKey(date): '${monthNames[date.month - 1]} ${date.year}',
    };
    final start = parseDate('$month-01');
    final days = DateTime(start.year, start.month + 1, 0).day;
    final through = month == monthKey(now) ? now.day : days;
    final points = [
      0,
      for (var day = 1; day <= through; day++)
        budget.planExpensesThrough(DateTime(start.year, start.month, day)),
    ];
    final plan = budget.monthPlan(month)?.data['total'] as int?;
    final limits = budget.limits(month).entries.toList();
    // В пределах дня сначала показываем последнюю добавленную версию.
    final recent =
        budget
            .records('operation')
            .indexed
            .where((row) => (row.$2.data['date'] as String).startsWith(month))
            .toList()
          ..sort((a, b) {
            final byDate = (b.$2.data['date'] as String).compareTo(
              a.$2.data['date'] as String,
            );
            return byDate == 0 ? b.$1.compareTo(a.$1) : byDate;
          });
    final conflicts = budget.conflicts.map((item) => item.entity).toSet();
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= dashboardBreakpoint;
        final balance = SignalPanel(
          highlight: true,
          child: Column(
            key: const Key('dashboard-balance'),
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              if (capacity.available != null)
                SignalReadout(
                  label: 'Можно потратить',
                  value: dashboardMoney(capacity.available!),
                  valueKey: const Key('spending-capacity'),
                )
              else ...[
                SignalReadout(
                  label: budget.savingsAccounts.isEmpty
                      ? 'На счетах'
                      : 'На каждый день',
                  value: dashboardMoney(budget.everydayTotal),
                  valueKey: const Key('total'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Можно потратить',
                  key: const Key('spending-capacity'),
                  style: text.titleMedium,
                ),
              ],
              if (income != null && capacity.available != null)
                Text(
                  'до получки ${income.day} ${monthDates[income.month - 1]}',
                  style: text.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              if (budget.allowance(now, capacity: capacity)
                  case final limit?) ...[
                TextButton.icon(
                  icon: const Icon(Icons.info_outline, size: 16),
                  label: Text('На сегодня · ${dashboardMoney(limit.daily)}'),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      title: const Text('Как рассчитана сумма'),
                      scrollable: true,
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          Text(
                            'На повседневных счетах ${dashboardMoney(budget.everydayTotal)}',
                          ),
                          Text(
                            'Платежи, цели и подушка −${dashboardMoney(budget.reserved(now))}',
                          ),
                          Text(
                            'Остаток плана на месяц ${dashboardMoney(budget.remaining(monthKey(now)))}',
                          ),
                          Text(
                            'С учётом расходов до дохода доступно ${dashboardMoney(limit.total)}. Делим на ${limit.days} дн. с сегодняшнего дня, округляем вниз до копеек. Лимиты категорий проверяются отдельно.',
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Закрыть'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (capacity.available == null)
                Text(capacity.reasons.join('. '), style: text.bodySmall),
              if (!capacity.fresh && capacity.available != null)
                Text(
                  'Оценка по внесённым данным. Подтвердите актуальность в обзоре.',
                  style: text.bodySmall,
                ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 16,
                runSpacing: 4,
                children: [
                  if (capacity.available == null)
                    TextButton.icon(
                      onPressed: () => onNavigate(6),
                      icon: const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 18,
                      ),
                      label: const Text('Мои счета'),
                    )
                  else
                    InkWell(
                      onTap: () => onNavigate(6),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          '${budget.savingsAccounts.isEmpty ? 'На счетах' : 'На каждый день'} ${dashboardMoney(budget.everydayTotal)}',
                          key: const Key('total'),
                          style: text.bodySmall,
                        ),
                      ),
                    ),
                  if (budget.savingsAccounts.isNotEmpty)
                    TextButton(
                      onPressed: () => onNavigate(6),
                      child: Text(
                        'Накопления ${dashboardMoney(budget.savingsTotal)}',
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'В резерве ${dashboardMoney(budget.reserved(now))}',
                      style: text.bodySmall,
                    ),
                  ),
                ],
              ),
              if (income == null && onExpected != null)
                OutlinedButton.icon(
                  onPressed: onExpected,
                  icon: const Icon(Icons.event_outlined),
                  label: const Text('Указать доход'),
                ),
              if (budget.monthPlan(monthKey(now)) == null && onPlan != null)
                OutlinedButton.icon(
                  onPressed: onPlan,
                  icon: const Icon(Icons.calendar_today_outlined),
                  label: const Text('Задать план месяца'),
                ),
            ],
          ),
        );
        final spending = SignalPanel(
          child: Column(
            key: const Key('dashboard-spending'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  if (signalOriginal(context))
                    Tooltip(
                      message: 'Выбрать месяц обзора',
                      child: TextButton.icon(
                        onPressed: () async {
                          final selected = await showSignalSelection<String>(
                            context,
                            label: 'Месяц обзора',
                            value: month,
                            items: monthOptions,
                          );
                          if (context.mounted && selected != null) {
                            onMonth(selected);
                          }
                        },
                        icon: const Icon(Icons.arrow_drop_down),
                        label: Text(
                          '${monthNames[start.month - 1]} ${start.year}',
                          style: text.titleMedium,
                        ),
                      ),
                    )
                  else
                    PopupMenuButton<String>(
                      tooltip: 'Выбрать месяц обзора',
                      onSelected: onMonth,
                      itemBuilder: (_) => [
                        for (final option in monthOptions.entries)
                          PopupMenuItem(
                            value: option.key,
                            child: Text(option.value),
                          ),
                      ],
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                monthNames[start.month - 1],
                                style: text.titleLarge,
                              ),
                            ),
                            const Icon(Icons.expand_more, size: 18),
                          ],
                        ),
                      ),
                    ),
                  Text(
                    dashboardMoney(points.last),
                    key: const Key('month-spending'),
                    style: text.titleLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              if (plan != null && plan > 0) ...[
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    Text('Повседневные расходы', style: text.bodySmall),
                    Text(
                      '${(points.last * 100 / plan).round()}% плана',
                      style: text.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                SignalMeter(
                  value: points.last / plan,
                  label: 'Доля месячного плана',
                  color: points.last > plan
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ] else
                Text('Повседневные расходы', style: text.bodySmall),
              SpendingChart(
                points: points,
                days: days,
                limit: plan,
                height: desktop ? 160 : 68,
              ),
              LayoutBuilder(
                builder: (context, bounds) {
                  final compact =
                      bounds.maxWidth <
                      MediaQuery.textScalerOf(context).scale(132);
                  final monthNumber = start.month.toString().padLeft(2, '0');
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final day in [1, days])
                        Text(
                          compact ? '$day' : '$day.$monthNumber',
                          semanticsLabel: '$day ${monthDates[start.month - 1]}',
                          style: text.bodySmall,
                        ),
                    ],
                  );
                },
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (plan != null)
                    Text('План ${dashboardMoney(plan)}', style: text.bodySmall),
                  SpendingStatus(
                    spent: points.last,
                    limit: plan,
                    elapsed: through,
                    days: days,
                  ),
                ],
              ),
            ],
          ),
        );
        final budgets = SignalPanel(
          child: Column(
            key: const Key('dashboard-budgets'),
            spacing: 4,
            children: [
              DashboardHeading(title: 'Бюджеты', onAll: () => onNavigate(2)),
              if (limits.isEmpty)
                DashboardPrompt(
                  message: 'Лимитов категорий пока нет',
                  action: 'Настроить бюджет',
                  onPressed: () => onNavigate(2),
                ),
              for (var i = 0; i < math.min(3, limits.length); i++)
                CategoryBudgetRow(
                  name: limits[i].key,
                  limit: limits[i].value,
                  remaining: budget.remaining(month, limits[i].key),
                  index: i,
                ),
            ],
          ),
        );
        final transactions = SignalPanel(
          child: Column(
            key: const Key('dashboard-transactions'),
            spacing: 4,
            children: [
              DashboardHeading(
                title: 'Последние операции',
                onAll: () => onNavigate(1),
              ),
              if (quickExpenses != null) quickExpenses!,
              if (recent.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('За выбранный месяц операций пока нет'),
                ),
              for (final (_, op) in recent.take(3))
                DashboardOperation(
                  operation: op,
                  onRepeat:
                      onRepeat != null &&
                          op.data['type'] == 'expense' &&
                          op.data['payment'] == null &&
                          !conflicts.contains(op.entity)
                      ? () => onRepeat!(op)
                      : null,
                  budget: budget,
                  now: now,
                  label: operationLabels[op.data['type']] ?? 'Операция',
                  onTap:
                      op.data['type'] == 'adjustment' &&
                          (op.data['amount'] as int) >= 0
                      ? null
                      : () => onOperation(op),
                ),
            ],
          ),
        );
        final shortcuts = signalOriginal(context)
            ? Row(
                children: [
                  if (onIncome != null) ...[
                    Expanded(
                      child: SignalDialogAction(
                        'Записать доход',
                        onPressed: onIncome,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: SignalDialogAction(
                      'Проверить покупку',
                      onPressed: () => onNavigate(3),
                    ),
                  ),
                ],
              )
            : ActionGrid(
                children: [
                  if (onIncome != null)
                    OutlinedButton(
                      onPressed: onIncome,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Записать доход'),
                    ),
                  OutlinedButton(
                    onPressed: () => onNavigate(3),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('Проверить покупку'),
                  ),
                ],
              );
        if (desktop) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    balance,
                    if (onExpense != null)
                      SignalGlow(
                        child: FilledButton.icon(
                          onPressed: onExpense,
                          icon: const Icon(Icons.add),
                          label: const Text('Записать расход'),
                        ),
                      ),
                    shortcuts,
                    spending,
                  ],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [transactions, budgets],
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [balance, shortcuts, spending],
            ),
            transactions,
            budgets,
          ],
        );
      },
    );
  }
}

class DashboardHeading extends StatelessWidget {
  final String title;
  final VoidCallback onAll;
  const DashboardHeading({super.key, required this.title, required this.onAll});
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: signalOriginal(context)
            ? SignalSectionTitle(title)
            : Text(title, style: Theme.of(context).textTheme.titleLarge),
      ),
      TextButton(onPressed: onAll, child: const Text('Все →')),
    ],
  );
}

class DashboardPrompt extends StatelessWidget {
  final String message, action;
  final VoidCallback onPressed;
  const DashboardPrompt({
    super.key,
    required this.message,
    required this.action,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Column(
      spacing: 4,
      children: [
        Text(message, style: Theme.of(context).textTheme.bodySmall),
        TextButton(onPressed: onPressed, child: Text(action)),
      ],
    ),
  );
}

class CategoryBudgetRow extends StatelessWidget {
  final String name;
  final int limit, remaining, index;
  const CategoryBudgetRow({
    super.key,
    required this.name,
    required this.limit,
    required this.remaining,
    required this.index,
  });
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = [scheme.primary, scheme.secondary, scheme.onSurface];
    final color = colors[index % colors.length];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (signalOriginal(context))
            ExcludeSemantics(
              child: Text(
                (index + 1).toString().padLeft(2, '0'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  letterSpacing: 1,
                ),
              ),
            )
          else
            DecoratedBox(
              decoration: signalPlate(
                context,
                color.withValues(alpha: .14),
                12,
                accent: color,
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Icon(
                  RegExp('продукт|еда', caseSensitive: false).hasMatch(name)
                      ? Icons.shopping_basket_outlined
                      : RegExp('кафе|кофе', caseSensitive: false).hasMatch(name)
                      ? Icons.coffee_outlined
                      : RegExp(
                          'транспорт|проезд',
                          caseSensitive: false,
                        ).hasMatch(name)
                      ? Icons.directions_bus_outlined
                      : Icons.category_outlined,
                  size: 20,
                  color: color,
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 9,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      remaining < 0
                          ? 'Перерасход ${dashboardMoney(-remaining)}'
                          : '${dashboardMoney(remaining)} осталось',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: remaining < 0
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
                SignalMeter(
                  label:
                      '$name: лимит ${dashboardMoney(limit)}, остаток ${dashboardMoney(remaining)}',
                  value: limit == 0
                      ? (remaining < 0 ? 1 : 0)
                      : (limit - remaining) / limit,
                  color: remaining < 0
                      ? Theme.of(context).colorScheme.error
                      : color,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class DashboardOperation extends StatelessWidget {
  final Revision operation;
  final Budget budget;
  final DateTime now;
  final String label;
  final VoidCallback? onTap, onRepeat;
  const DashboardOperation({
    super.key,
    required this.operation,
    required this.budget,
    required this.now,
    required this.label,
    required this.onTap,
    this.onRepeat,
  });
  @override
  Widget build(BuildContext context) {
    final d = operation.data, type = d['type'];
    final amount = d['amount'] as int;
    final category = d['category'] as String? ?? '';
    final date = parseDate(d['date'] as String);
    final account = budget.record(d['account'] as String).data['name'];
    final signed = type == 'expense' || type == 'transfer' ? -amount : amount;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(signalOriginal(context) ? 0 : 12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (signalOriginal(context))
              SignalRowMark(movement: type as String)
            else
              MovementIcon(type as String),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 3,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        category.isEmpty ? label : category,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${signed > 0 ? '+' : ''}${dashboardMoney(signed)}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color:
                                  signalOriginal(context) || type != 'expense'
                                  ? signalMovementColor(context, type)
                                  : null,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ],
                  ),
                  Text(
                    '${dateKey(date) == dateKey(now) ? 'Сегодня' : '${date.day} ${monthDates[date.month - 1]}'} · $account${type == 'transfer' ? ' → ${budget.record(d['to'] as String).data['name']}' : ''}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            if (onRepeat != null)
              IconButton(
                tooltip: 'Повторить расход',
                key: ValueKey('repeat:${operation.entity}'),
                icon: const Icon(Icons.repeat_rounded, size: 20),
                onPressed: onRepeat,
              ),
          ],
        ),
      ),
    );
  }
}

class SpendingStatus extends StatelessWidget {
  final int spent, elapsed, days;
  final int? limit;
  const SpendingStatus({
    super.key,
    required this.spent,
    required this.limit,
    required this.elapsed,
    required this.days,
  });
  @override
  Widget build(BuildContext context) {
    final over = limit != null && spent * days > limit! * elapsed;
    final scheme = Theme.of(context).colorScheme;
    final original =
        SignalScreen.maybeOf(context)?.style.mode == SignalMode.original;
    final color = limit == null
        ? scheme.onSurface
        : over
        ? scheme.error
        : scheme.secondary;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: limit == null
            ? Theme.of(context).colorScheme.outlineVariant
            : over
            ? Theme.of(context).colorScheme.errorContainer
            : Theme.of(context).colorScheme.secondaryContainer,
        border: original
            ? Border.all(color: color.withValues(alpha: .55))
            : null,
        borderRadius: BorderRadius.circular(original ? 0 : 20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(
          limit == null
              ? 'Месячный план не задан'
              : over
              ? 'Выше темпа плана'
              : 'В темпе плана',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class SpendingChart extends StatelessWidget {
  final List<int> points;
  final int days;
  final int? limit;
  final double height;
  const SpendingChart({
    super.key,
    required this.points,
    required this.days,
    required this.limit,
    this.height = 68,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Повседневные расходы: ${dashboardMoney(points.last)}. ${limit == null ? 'План не задан' : 'Месячный план ${dashboardMoney(limit!)}. Пунктир — равномерный темп плана.'}',
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: SpendingChartPainter(
          glow: SignalGlow.active(context),
          scheme: Theme.of(context).colorScheme,
          points: points,
          days: days,
          limit: limit,
        ),
      ),
    ),
  );
}

class SpendingChartPainter extends CustomPainter {
  final List<int> points;
  final int days;
  final int? limit;
  final ColorScheme scheme;
  final bool glow;
  SpendingChartPainter({
    required this.glow,
    required this.scheme,
    required this.points,
    required this.days,
    required this.limit,
  });
  @override
  void paint(Canvas canvas, Size size) {
    final minimum = math.min(0, points.reduce(math.min));
    final maximum = math.max(1, math.max(limit ?? 0, points.reduce(math.max)));
    double y(num value) =>
        size.height -
        5 -
        (value - minimum) / (maximum - minimum) * (size.height - 10);
    double x(num day) => day / days * size.width;
    final baseline = Paint()
      ..color = scheme.outlineVariant
      ..strokeWidth = 1;
    final grid = Paint()..color = scheme.outlineVariant.withValues(alpha: .35);
    for (var i = 1; i < 4; i++) {
      final x = size.width * i / 4, y = size.height * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), baseline);
    if (limit != null) {
      final paint = Paint()
        ..color = scheme.onSurfaceVariant.withValues(alpha: .5)
        ..strokeWidth = 1.2;
      for (double at = 0; at < size.width; at += 8) {
        final end = math.min(at + 4, size.width);
        canvas.drawLine(
          Offset(at, y(limit! * at / size.width)),
          Offset(end, y(limit! * end / size.width)),
          paint,
        );
      }
    }
    final line = Path()..moveTo(0, y(points.first));
    for (var i = 1; i < points.length; i++) {
      line.lineTo(x(i), y(points[i]));
    }
    final fill = Path.from(line)
      ..lineTo(x(points.length - 1), y(0))
      ..lineTo(0, y(0))
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            scheme.primary.withValues(alpha: .32),
            scheme.primary.withValues(alpha: .02),
          ],
        ).createShader(Offset.zero & size),
    );
    if (glow) {
      canvas.drawPath(
        line,
        Paint()
          ..color = scheme.primary.withValues(alpha: .70)
          ..strokeWidth = 5
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = scheme.primary
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      Offset(x(points.length - 1), y(points.last)),
      3,
      Paint()..color = scheme.primary,
    );
  }

  @override
  bool shouldRepaint(covariant SpendingChartPainter oldDelegate) =>
      oldDelegate.glow != glow ||
      oldDelegate.scheme != scheme ||
      oldDelegate.points != points ||
      oldDelegate.days != days ||
      oldDelegate.limit != limit;
}
