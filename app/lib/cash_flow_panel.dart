import 'package:flutter/material.dart';
import 'budget.dart';

class CashFlowPanel extends StatefulWidget {
  final Budget budget;
  final DateTime? today;
  const CashFlowPanel({super.key, required this.budget, this.today});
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
  @override
  void dispose() {
    end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    CashForecast? forecast;
    String? error;
    try {
      forecast = widget.budget.cashForecast(
        widget.today ?? DateTime.now(),
        parseDate(end.text.trim()),
      );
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
        if (error != null) Text(error),
        if (forecast != null) ...[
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
