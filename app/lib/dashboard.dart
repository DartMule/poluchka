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
  final VoidCallback onAccount;
  final VoidCallback? onExpense;
  final Map<String, String> operationLabels;
  const BudgetDashboard({
    super.key,
    required this.budget,
    required this.now,
    required this.month,
    required this.onMonth,
    required this.onNavigate,
    required this.onOperation,
    required this.onAccount,
    this.onExpense,
    required this.operationLabels,
  });

  @override
  Widget build(BuildContext context) {
    final capacity = budget.spendingCapacity(now);
    final income = budget.nextIncome(now);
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
    final recent =
        budget
            .records('operation')
            .where((e) => (e.data['date'] as String).startsWith(month))
            .toList()
          ..sort(
            (a, b) =>
                (b.data['date'] as String).compareTo(a.data['date'] as String),
          );
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= dashboardBreakpoint;
        final balance = Column(
          key: const Key('dashboard-balance'),
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              'Можно потратить',
              style: text.bodyLarge?.copyWith(color: AppColors.muted),
            ),
            Text(
              capacity.available == null
                  ? 'Нужны данные'
                  : dashboardMoney(capacity.available!),
              key: const Key('spending-capacity'),
              style: text.headlineLarge?.copyWith(
                fontSize: 42,
                letterSpacing: -1.8,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              income == null
                  ? 'Добавьте дату следующего дохода'
                  : 'до получки ${income.day} ${monthDates[income.month - 1]}',
              style: text.bodyMedium?.copyWith(color: AppColors.muted),
            ),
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
                InkWell(
                  onTap: () => onNavigate(6),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'На счетах ${dashboardMoney(budget.total)}',
                      key: const Key('total'),
                      style: text.bodySmall,
                    ),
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
            if (budget.records('account').isEmpty)
              OutlinedButton.icon(
                onPressed: onAccount,
                icon: const Icon(Icons.add),
                label: const Text('Добавить счёт'),
              ),
          ],
        );
        final spending = Column(
          key: const Key('dashboard-spending'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                PopupMenuButton<String>(
                  tooltip: 'Выбрать месяц обзора',
                  onSelected: onMonth,
                  itemBuilder: (_) => [
                    for (var offset = 0; offset < 12; offset++)
                      PopupMenuItem(
                        value: monthKey(DateTime(now.year, now.month - offset)),
                        child: Text(
                          '${monthNames[DateTime(now.year, now.month - offset).month - 1]} ${DateTime(now.year, now.month - offset).year}',
                        ),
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
            Text('Повседневные расходы', style: text.bodySmall),
            SpendingChart(
              points: points,
              days: days,
              limit: plan,
              height: desktop ? 160 : 68,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '1.${start.month.toString().padLeft(2, '0')}',
                  style: text.bodySmall,
                ),
                Text(
                  '$days.${start.month.toString().padLeft(2, '0')}',
                  style: text.bodySmall,
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: SpendingStatus(
                spent: points.last,
                limit: plan,
                elapsed: through,
                days: days,
              ),
            ),
          ],
        );
        final budgets = Column(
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
        );
        final transactions = Column(
          key: const Key('dashboard-transactions'),
          spacing: 4,
          children: [
            DashboardHeading(
              title: 'Последние операции',
              onAll: () => onNavigate(1),
            ),
            if (recent.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('За выбранный месяц операций пока нет'),
              ),
            for (final op in recent.take(3))
              DashboardOperation(
                operation: op,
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
        );
        final purchase = TextButton.icon(
          onPressed: () => onNavigate(3),
          icon: const Icon(Icons.shopping_bag_outlined, size: 18),
          label: const Text('Проверить покупку'),
        );
        if (desktop) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: [
                    balance,
                    spending,
                    if (onExpense != null)
                      FilledButton.icon(
                        onPressed: onExpense,
                        icon: const Icon(Icons.add),
                        label: const Text('Записать расход'),
                      ),
                    purchase,
                  ],
                ),
              ),
              const SizedBox(width: 40),
              Expanded(
                flex: 6,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: [budgets, transactions],
                ),
              ),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [balance, spending, budgets, transactions, purchase],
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
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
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
    const colors = [Color(0xFFC57949), AppColors.accent, Color(0xFF34806C)];
    const backgrounds = [
      Color(0xFFFCEBDD),
      AppColors.accentSoft,
      Color(0xFFDDF5ED),
    ];
    final color = colors[index % colors.length];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: backgrounds[index % backgrounds.length],
              borderRadius: BorderRadius.circular(12),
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
                        color: remaining < 0 ? AppColors.error : AppColors.ink,
                      ),
                    ),
                  ],
                ),
                Semantics(
                  label:
                      '$name: лимит ${dashboardMoney(limit)}, остаток ${dashboardMoney(remaining)}',
                  child: LinearProgressIndicator(
                    value: limit == 0
                        ? (remaining < 0 ? 1 : 0)
                        : ((limit - remaining) / limit).clamp(0, 1),
                    minHeight: 5,
                    borderRadius: BorderRadius.circular(4),
                    color: remaining < 0 ? AppColors.error : color,
                    backgroundColor: AppColors.border,
                  ),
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
  final VoidCallback? onTap;
  const DashboardOperation({
    super.key,
    required this.operation,
    required this.budget,
    required this.now,
    required this.label,
    required this.onTap,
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
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFFF3F2F7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Icon(
                  type == 'expense'
                      ? Icons.shopping_bag_outlined
                      : type == 'transfer'
                      ? Icons.swap_horiz
                      : Icons.south_west,
                  color: AppColors.muted,
                  size: 20,
                ),
              ),
            ),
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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: limit == null
            ? AppColors.border
            : over
            ? const Color(0xFFFBE9E6)
            : const Color(0xFFE2F4E7),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(
          limit == null
              ? 'Месячный план не задан'
              : over
              ? 'Выше темпа плана'
              : 'В рамках темпа плана',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: over ? AppColors.error : AppColors.ink,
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
        painter: SpendingChartPainter(points: points, days: days, limit: limit),
      ),
    ),
  );
}

class SpendingChartPainter extends CustomPainter {
  final List<int> points;
  final int days;
  final int? limit;
  SpendingChartPainter({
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
      ..color = AppColors.border
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), baseline);
    if (limit != null) {
      final paint = Paint()
        ..color = AppColors.muted.withValues(alpha: .5)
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
    canvas.drawPath(fill, Paint()..color = AppColors.accentSoft);
    canvas.drawPath(
      line,
      Paint()
        ..color = AppColors.accent
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      Offset(x(points.length - 1), y(points.last)),
      3,
      Paint()..color = AppColors.accent,
    );
  }

  @override
  bool shouldRepaint(covariant SpendingChartPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.days != days ||
      oldDelegate.limit != limit;
}
