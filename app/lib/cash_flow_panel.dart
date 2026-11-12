import 'package:flutter/material.dart';
import 'budget.dart';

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
  bool expanded = false;
  String scenario = 'confirmed';
  @override
  void dispose() {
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
        );
      }
      forecast = comparisons[scenario];
    } catch (e) {
      error = e.toString();
    }
    final gap = forecast?.firstGap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const Text('Календарь выплат и расходов'),
        const Text(
          'Прогноз отделён от реальных денег. В один день: сначала поступления, затем повседневный план и обязательства. Задержанные поступления не зачисляются до уточнения даты. Резервы освобождаются при прогнозной оплате один раз.',
        ),
        TextField(
          key: const Key('cash-end'),
          controller: end,
          decoration: const InputDecoration(
            labelText: 'Последний день прогноза, ГГГГ-ММ-ДД (до года)',
          ),
          onChanged: (_) => setState(() {}),
        ),
        DropdownButtonFormField<String>(
          key: const Key('cash-scenario'),
          initialValue: scenario,
          decoration: const InputDecoration(labelText: 'Сценарий премий'),
          isExpanded: true,
          items: [
            for (final e in forecastScenarios.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (value) => setState(() => scenario = value!),
        ),
        const Text(
          'Премия в ожиданиях ещё не получена. Оптимистичный прогноз не меняет надёжную оценку покупки, реальные остатки и историю.',
        ),
        for (final e in comparisons.entries)
          Text(
            '${forecastScenarios[e.key]}: остаток ${e.value.days.last.balance == null ? 'неизвестен' : rub(e.value.days.last.balance!)}; '
            '${e.value.firstGap == null ? 'разрыв не найден в известных данных' : 'нехватка ${e.value.firstGap!.date} · ${rub(-e.value.firstGap!.available!)}'}; '
            'разница к сценарию без премий ${e.value.days.last.balance == null || comparisons['none']!.days.last.balance == null ? 'неизвестна' : rub(e.value.days.last.balance! - comparisons['none']!.days.last.balance!)}',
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
          const Text(
            'Часть прогноза покупки зависит от неподтверждённой премии: ориентируйтесь на подтверждённый сценарий.',
            key: Key('bonus-dependency'),
          ),
        if (error != null) Text(error),
        if (forecast != null) ...[
          const Text(
            'Включённые ожидания (учитывается только неполученный остаток):',
          ),
          for (final item in forecast.incomes)
            Text(
              '${item.data['date']} · ${rub(widget.budget.expectedDifference(item.entity))} · ${incomeTargets[item.data['target']] ?? 'другое поступление'} · ${item.data['confirmed'] == false ? 'оценка' : 'подтверждено, ещё не получено'}',
            ),
          for (final p in forecast.problems) Text(p),
          Text(
            gap == null
                ? 'Кассовый разрыв в известных данных не найден'
                : 'Первый кассовый разрыв ${gap.date}: ${rub(-gap.available!)}',
            key: const Key('cash-gap'),
          ),
          if (gap != null) Text(gap.reasons.join('\n')),
          TextButton(
            onPressed: () => setState(() => expanded = !expanded),
            child: Text(
              expanded ? 'Свернуть календарь' : 'Показать дни прогноза',
            ),
          ),
          if (expanded)
            for (final d in forecast.days)
              ListTile(
                title: Text(
                  '${d.date} · прогноз ${d.balance == null ? 'неизвестен' : rub(d.balance!)} · доступно ${d.available == null ? 'неизвестно' : rub(d.available!)}',
                ),
                subtitle: Text(
                  'Поступит ${rub(d.incoming)} · расходы ${rub(d.outgoing)}\n${d.reasons.join('\n')}',
                ),
              ),
        ],
      ],
    );
  }
}
