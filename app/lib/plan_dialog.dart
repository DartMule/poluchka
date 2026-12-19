import 'package:flutter/material.dart';
import 'budget.dart';
import 'money_input.dart';
import 'dashboard.dart';
import 'design_system.dart';
import 'repository.dart';

class PlanDialog extends StatefulWidget {
  const PlanDialog({super.key, required this.month, required this.repository});
  final String month;
  final Repository repository;

  @override
  State<PlanDialog> createState() => _PlanDialogState();
}

class _Limit {
  _Limit(this.name, this.amount);
  String name, amount;
}

class _PlanDialogState extends State<PlanDialog> {
  late final date = parseDate('${widget.month}-01');
  late final budget = widget.repository.budget;
  late String total =
      (budget.monthPlan(widget.month)?.data['total'] as int?)
          ?.toStringAsFixedKopecks() ??
      '';
  late final limits = [
    for (final e in budget.limits(widget.month).entries)
      _Limit(e.key, e.value.toStringAsFixedKopecks()),
  ];
  bool busy = false;
  String? error;

  void update(VoidCallback change) => setState(() {
    error = null;
    change();
  });

  int? get remaining {
    try {
      return money(total) -
          limits.fold<int>(
            0,
            (sum, row) =>
                sum + (row.amount.trim().isEmpty ? 0 : money(row.amount)),
          );
    } on FormatException {
      return null;
    }
  }

  Future<void> save() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (total.trim().isEmpty) {
        throw const FormatException('Введите сумму на месяц');
      }
      final amount = money(total);
      if (amount < 0) {
        throw const FormatException(
          'Сумма на месяц не может быть отрицательной',
        );
      }
      final values = <String, int>{};
      for (final row in limits) {
        final name = row.name.trim();
        if (name.isEmpty) {
          throw const FormatException(
            'Укажите категорию или удалите пустую строку',
          );
        }
        if (values.containsKey(name)) {
          throw FormatException('Категория «$name» уже есть в плане');
        }
        if (row.amount.trim().isEmpty) {
          throw FormatException('Введите лимит для «$name»');
        }
        values[name] = money(row.amount);
        if (values[name]! < 0) {
          throw FormatException('Лимит «$name» не может быть отрицательным');
        }
      }
      if (remaining! < 0) {
        throw const FormatException(
          'Уменьшите лимиты или увеличьте сумму на месяц',
        );
      }
      await widget.repository.change(
        (b) => b.plan(widget.month, amount, values),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is FormatException ? e.message : e.toString();
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = remaining;
    final stacked =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    final theme = Theme.of(context);
    final suggestions =
        {
              for (final op in budget.records('operation').reversed)
                if (op.data['type'] == 'expense') op.data['category'] as String,
              'Продукты',
              'Транспорт',
              'Кафе',
            }
            .where(
              (name) =>
                  name.isNotEmpty &&
                  !limits.any((row) => row.name.trim() == name),
            )
            .take(3);
    final console = signalOriginal(context);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        SignalField(
          label: '${monthNames[date.month - 1]} ${date.year} · На месяц, ₽',
          child: TextFormField(
            key: const Key('total'),
            initialValue: moneyInputText(total),
            enabled: !busy,
            inputFormatters: const [MoneyInputFormatter()],
            selectAllOnFocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: theme.textTheme.headlineSmall,
            decoration: console
                ? signalInput(context)
                : InputDecoration(
                    labelText: 'На месяц, ₽',
                    filled: true,
                    fillColor: theme.colorScheme.primaryContainer,
                  ),
            onChanged: (v) => update(() => total = v),
          ),
        ),
        Text('Лимиты по категориям', style: theme.textTheme.titleMedium),
        for (final (i, row) in limits.indexed)
          _LimitRow(
            key: ObjectKey(row),
            stacked: stacked,
            name: SignalField(
              label: 'Категория',
              child: TextFormField(
                key: Key('limit-name-$i'),
                initialValue: row.name,
                enabled: !busy,
                decoration: console
                    ? signalInput(context)
                    : const InputDecoration(
                        labelText: 'Категория',
                        isDense: true,
                      ),
                onChanged: (v) => update(() => row.name = v),
              ),
            ),
            amount: SignalField(
              label: 'Лимит, ₽',
              child: TextFormField(
                key: Key('limit-amount-$i'),
                initialValue: moneyInputText(row.amount),
                enabled: !busy,
                inputFormatters: const [MoneyInputFormatter()],
                selectAllOnFocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: console
                    ? signalInput(context)
                    : const InputDecoration(
                        labelText: 'Лимит, ₽',
                        isDense: true,
                      ),
                onChanged: (v) => update(() => row.amount = v),
              ),
            ),
            remove: IconButton(
              tooltip: 'Убрать лимит',
              onPressed: busy ? null : () => update(() => limits.remove(row)),
              icon: const Icon(Icons.close, size: 18),
            ),
          ),
        if (console)
          SignalOptions<String>(
            items: {for (final name in suggestions) name: name},
            value: null,
            onChanged: busy
                ? null
                : (name) => update(() => limits.add(_Limit(name, ''))),
          )
        else
          Wrap(
            spacing: 6,
            children: [
              for (final name in suggestions)
                ActionChip(
                  label: Text(name),
                  onPressed: busy
                      ? null
                      : () => update(() => limits.add(_Limit(name, ''))),
                ),
            ],
          ),
        OutlinedButton.icon(
          style: console
              ? OutlinedButton.styleFrom(shape: const RoundedRectangleBorder())
              : null,
          onPressed: busy
              ? null
              : () => update(() => limits.add(_Limit('', ''))),
          icon: const Icon(Icons.add),
          label: const Text('Добавить категорию'),
        ),
      ],
    );
    final actions = <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (left != null)
            Text(
              left < 0
                  ? 'Сверх плана ${dashboardMoney(-left)}'
                  : 'Не распределено ${dashboardMoney(left)}',
              style: theme.textTheme.titleMedium?.copyWith(
                color: left < 0
                    ? theme.colorScheme.error
                    : theme.colorScheme.primary,
              ),
            ),
          if (error != null)
            Text(
              error!,
              key: const Key('form-error'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              if (console) ...[
                SignalDialogAction(
                  'Отмена',
                  onPressed: busy ? null : () => Navigator.pop(context),
                ),
                SignalDialogAction(
                  'Сохранить',
                  primary: true,
                  onPressed: busy ? null : save,
                ),
              ] else ...[
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('Отмена'),
                ),
                SignalGlow(
                  child: FilledButton.icon(
                    onPressed: busy ? null : save,
                    icon: const Icon(Icons.check),
                    label: const Text('Сохранить'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    ];
    if (console) {
      return SignalDialog(
        title: 'Месячный план',
        content: content,
        actions: actions,
      );
    }
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      constraints: const BoxConstraints(maxWidth: 560),
      title: FormDialogTitle(
        title: 'Месячный план',
        icon: Icons.pie_chart_outline,
        description: '${monthNames[date.month - 1]} ${date.year}',
      ),
      content: SizedBox(width: 460, child: content),
      actions: actions,
    );
  }
}

class _LimitRow extends StatelessWidget {
  const _LimitRow({
    super.key,
    required this.name,
    required this.amount,
    required this.remove,
    required this.stacked,
  });
  final Widget name, amount, remove;
  final bool stacked;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (stacked)
        Expanded(child: Column(spacing: 8, children: [name, amount]))
      else ...[
        Expanded(flex: 5, child: name),
        const SizedBox(width: 8),
        Expanded(flex: 4, child: amount),
      ],
      remove,
    ],
  );
}
