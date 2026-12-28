import 'package:flutter/material.dart';
import 'budget.dart';
import 'design_system.dart';
import 'dashboard.dart';
import 'budget_views.dart';
import 'entry_dialog.dart';
import 'money_input.dart';

class CashFlowPanel extends StatefulWidget {
  final Budget budget;
  final DateTime? today;
  final int purchaseCost;
  const CashFlowPanel({
    super.key,
    required this.budget,
    this.today,
    this.purchaseCost = 0,
  });
  @override
  State<CashFlowPanel> createState() => _CashFlowPanelState();
}

class _CashFlowPanelState extends State<CashFlowPanel> {
  late final end = TextEditingController(
    text: dateKey(
      DateTime(
        (widget.today ?? DateTime.now()).year,
        (widget.today ?? DateTime.now()).month + 3,
        0,
      ),
    ),
  );
  bool expanded = false, important = false;
  final extra = TextEditingController();
  int delay = 0;
  String scenario = 'confirmed';
  @override
  void dispose() {
    extra.dispose();
    end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    CashForecast? forecast;
    final comparisons = <String, CashForecast>{};
    String? error;
    try {
      for (final key in forecastScenarios.keys) {
        comparisons[key] = widget.budget.cashForecast(
          widget.today ?? DateTime.now(),
          parseDate(end.text.trim()),
          scenario: key,
          purchaseCost: widget.purchaseCost,
          delayDays: delay,
          extraCost: extra.text.isEmpty ? 0 : money(extra.text),
        );
      }
      forecast = comparisons[scenario];
    } catch (e) {
      error = e is FormatException ? e.message : e.toString();
    }
    final gap = forecast?.firstGap;
    return ContentSection(
      title: 'Календарь выплат и расходов',
      icon: Icons.calendar_month_outlined,
      children: [
        Text(
          'Прогноз отделён от реальных денег на счетах.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        SignalField(
          label: 'Горизонт прогноза',
          child: TextField(
            key: const Key('cash-end'),
            controller: end,
            decoration: signalOriginal(context)
                ? signalInput(
                    context,
                    hint: 'ГГГГ-ММ-ДД',
                    suffixIcon: DateButton(
                      controller: end,
                      enabled: true,
                      onChanged: () => setState(() {}),
                    ),
                  )
                : const InputDecoration(
                    labelText: 'Горизонт прогноза, ГГГГ-ММ-ДД',
                  ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        SignalDisclosure(
          title: const Text('Что, если доход задержится или появятся расходы?'),
          children: [
            FormSelect(
              label: 'Перенести поступления ближайшего дня дохода',
              value: '$delay',
              items: const {
                '0': 'Без задержки',
                '3': 'На 3 дня',
                '7': 'На неделю',
                '14': 'На две недели',
              },
              onChanged: (value) => setState(() => delay = int.parse(value)),
            ),
            TextField(
              controller: extra,
              inputFormatters: const [MoneyInputFormatter()],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Сверх плана сегодня, ₽',
                hintText: 'Например, расходы на отпуск',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
        if (delay != 0 || extra.text.isNotEmpty)
          TextButton.icon(
            icon: const Icon(Icons.refresh),
            label: Text(
              'Сбросить сценарий · +$delay дн. · ${extra.text.isEmpty ? 0 : extra.text} ₽',
            ),
            onPressed: () => setState(() {
              delay = 0;
              extra.clear();
            }),
          ),
        FormSelect(
          key: const Key('cash-scenario'),
          label: 'Сценарий премий',
          value: scenario,
          items: forecastScenarios,
          onChanged: (value) => setState(() => scenario = value),
        ),
        SignalDisclosure(
          title: const Text('Как устроен прогноз'),
          children: const [
            Text(
              'В один день: сначала поступления, затем повседневный план и обязательства. Задержанные поступления не зачисляются до уточнения даты. Резервы освобождаются при прогнозной оплате один раз. Горизонт ограничен годом.',
            ),
            Text(
              'Премия в ожиданиях ещё не получена. Оптимистичный прогноз не меняет надёжную оценку покупки, реальные остатки и историю.',
            ),
          ],
        ),
        for (final e in comparisons.entries)
          DetailRow(
            icon: Icons.bar_chart_outlined,
            title: forecastScenarios[e.key]!,
            value: e.value.days.last.balance == null
                ? 'Неизвестно'
                : dashboardMoney(e.value.days.last.balance!),
            details:
                '${e.value.firstGap == null ? 'Разрыв не найден в известных данных' : 'Нехватка ${budgetDate(e.value.firstGap!.date)} · ${dashboardMoney(-e.value.firstGap!.available!)}'}\n'
                'Разница к сценарию без премий: ${e.value.days.last.balance == null || comparisons['none']!.days.last.balance == null ? 'неизвестна' : dashboardMoney(e.value.days.last.balance! - comparisons['none']!.days.last.balance!)}',
          ),
        if (widget.purchaseCost > 0 &&
            comparisons['all'] != null &&
            comparisons['all']!.incomes.any(
              (e) =>
                  ['quarterly', 'annual'].contains(e.data['target']) &&
                  e.data['confirmed'] == false &&
                  (e.data['date'] as String).compareTo(
                        dateKey(widget.today ?? DateTime.now()),
                      ) >=
                      0,
            ))
          const StatusNotice(
            key: Key('bonus-dependency'),
            title: 'Покупка зависит от неподтверждённой премии',
            message: 'Ориентируйтесь на подтверждённый сценарий.',
            warning: true,
          ),
        if (error != null)
          StatusNotice(
            title: 'Не удалось построить прогноз',
            message: error,
            warning: true,
          ),
        if (forecast != null) ...[
          Text(
            'Включённые ожидания — только неполученный остаток',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (forecast.incomes.isEmpty)
            Text(
              'В этом сценарии поступлений нет',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          for (final item in forecast.incomes)
            DetailRow(
              icon: Icons.south_west,
              title: budgetDate(forecast.dates[item.entity]!),
              value: dashboardMoney(
                widget.budget.expectedDifference(item.entity),
              ),
              details:
                  '${incomeTargets[item.data['target']] ?? 'Другое поступление'} · ${item.data['confirmed'] == false ? 'оценка' : 'подтверждено, ещё не получено'}',
            ),
          for (final p in forecast.problems)
            StatusNotice(title: p, warning: true),
          StatusNotice(
            key: const Key('cash-gap'),
            title: gap == null
                ? 'Кассовый разрыв в известных данных не найден'
                : 'Первый кассовый разрыв ${budgetDate(gap.date)}',
            message: gap == null
                ? null
                : '${dashboardMoney(-gap.available!)}\n${gap.reasons.join('\n')}',
            warning: gap != null,
          ),
          TextButton(
            onPressed: () => setState(() => expanded = !expanded),
            child: Text(
              expanded ? 'Свернуть календарь' : 'Показать дни прогноза',
            ),
          ),
          if (expanded)
            FilterChip(
              label: const Text('Только поступления, платежи и дефицит'),
              selected: important,
              onSelected: (value) => setState(() => important = value),
            ),
          if (expanded)
            for (final day in forecast.days)
              if (!important ||
                  day.incoming > 0 ||
                  (day.available ?? 0) < 0 ||
                  day.payment > 0)
                DetailRow(
                  key: ValueKey('cash-day:${day.date}'),
                  icon: Icons.event_outlined,
                  title: budgetDate(day.date),
                  value: day.balance == null
                      ? 'Неизвестно'
                      : dashboardMoney(day.balance!),
                  details:
                      'Доступно ${day.available == null ? 'неизвестно' : dashboardMoney(day.available!)}\nПоступит ${dashboardMoney(day.incoming)} · расходы ${dashboardMoney(day.outgoing)}\n${day.reasons.join('\n')}',
                ),
        ],
      ],
    );
  }
}
