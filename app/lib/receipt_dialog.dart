import 'package:flutter/material.dart';
import 'budget.dart';
import 'money_input.dart';
import 'entry_dialog.dart';
import 'repository.dart';
import 'design_system.dart';
import 'dashboard.dart';

class ReceiptDialog extends StatefulWidget {
  final Repository repository;
  final String type;
  final Revision? operation;
  const ReceiptDialog({
    super.key,
    required this.repository,
    required this.type,
    this.operation,
  });
  @override
  State<ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<ReceiptDialog> {
  Budget get budget => widget.repository.budget;
  late final date = TextEditingController(
    text: widget.operation?.data['date'] as String? ?? dateKey(DateTime.now()),
  );
  late final note = TextEditingController(
    text: widget.operation?.data['note'] as String? ?? '',
  );
  late final amounts = <String, TextEditingController>{
    for (final entry in Map<String, int>.from(
      widget.operation?.data['allocations'] as Map? ?? {},
    ).entries)
      entry.key: TextEditingController(
        text: moneyInputText(entry.value.toStringAsFixedKopecks()),
      ),
  };
  late String? account =
      widget.operation?.data['account'] as String? ??
      budget.everydayAccounts.firstOrNull?.entity ??
      budget.records('account').firstOrNull?.entity;
  late String expected =
      widget.operation?.data['expected'] as String? ?? 'none';
  String? source, error;
  bool busy = false;

  @override
  void dispose() {
    date.dispose();
    note.dispose();
    for (final controller in amounts.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String label(String id) {
    final d = budget.record(id).data;
    return '${d['date']} · ${d['category']} · ${rub(d['amount'] as int)}';
  }

  Future<void> save({bool cancel = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.change((b) {
        if (cancel) {
          b.cancelOperation(widget.operation!.entity);
          return;
        }
        final allocations = {
          for (final entry in amounts.entries)
            entry.key: money(entry.value.text),
        };
        if (account == null) {
          throw const FormatException('Сначала добавьте счёт');
        }
        b.operation(
          widget.type,
          account!,
          allocations.values.fold<int>(0, (sum, value) => sum + value),
          date.text.trim(),
          note: note.text,
          allocations: allocations,
          id: widget.operation?.entity,
          expected: expected == 'none' ? null : expected,
        );
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => error = e is FormatException ? e.message : e.toString());
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final choices = budget
        .records('operation')
        .where(
          (e) => e.data['type'] == 'expense' && !amounts.containsKey(e.entity),
        )
        .toList();
    var total = 0;
    bool validAmounts = true;
    for (final controller in amounts.values) {
      try {
        total += money(controller.text);
      } catch (_) {
        validAmounts = false;
      }
    }
    final console = signalOriginal(context);
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 16,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (choices.isEmpty && amounts.isEmpty)
          const Text('Сначала запишите расход, за который вернули деньги.')
        else if (choices.isNotEmpty &&
            (widget.type != 'refund' || amounts.isEmpty)) ...[
          KeyedSubtree(
            key: ValueKey(amounts.keys.join(',')),
            child: console
                ? SignalSelect<String>(
                    key: const Key('source-expense'),
                    label: 'Исходный расход',
                    value: source,
                    items: {for (final e in choices) e.entity: label(e.entity)},
                    onChanged: busy ? null : (v) => setState(() => source = v),
                  )
                : DropdownButtonFormField<String>(
                    key: const Key('source-expense'),
                    initialValue: source,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      filled: true,
                      labelText: 'Исходный расход',
                    ),
                    items: [
                      for (final e in choices)
                        DropdownMenuItem(
                          value: e.entity,
                          child: Text(
                            label(e.entity),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) => setState(() => source = value),
                  ),
          ),
          TextButton(
            onPressed: busy || source == null
                ? null
                : () => setState(() {
                    final id = source!;
                    final left =
                        (budget.record(id).data['amount'] as int) -
                        budget.credited(id, except: widget.operation?.entity);
                    amounts[id] = TextEditingController(
                      text: moneyInputText(
                        (left > 0 ? left : 0).toStringAsFixedKopecks(),
                      ),
                    );
                    source = null;
                  }),
            child: const Text('Добавить расход'),
          ),
        ],
        for (final entry in amounts.entries) ...[
          if (console)
            Text(
              label(entry.key),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  style: console
                      ? Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: Theme.of(context).colorScheme.primary,
                        )
                      : null,
                  key: Key('allocation:${entry.key}'),
                  controller: entry.value,
                  enabled: !busy,
                  inputFormatters: const [MoneyInputFormatter()],
                  selectAllOnFocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.primaryContainer,
                    labelText: console
                        ? (widget.type == 'refund'
                              ? 'Сумма возврата, ₽'
                              : 'Возмещение, ₽')
                        : '${label(entry.key)}, ₽',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              IconButton(
                tooltip: 'Убрать расход',
                onPressed: busy
                    ? null
                    : () {
                        final controller = amounts.remove(entry.key)!;
                        setState(() {});
                        WidgetsBinding.instance.addPostFrameCallback(
                          (_) => controller.dispose(),
                        );
                      },
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ],
        if (amounts.isNotEmpty && validAmounts && console)
          Row(
            children: [
              const Expanded(child: Text('К зачислению')),
              Flexible(
                child: Text(
                  dashboardMoney(total),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
              ),
            ],
          )
        else if (amounts.isNotEmpty && validAmounts)
          MoneyMetric(
            label: 'Всего к зачислению',
            value: dashboardMoney(total),
            emphasized: true,
          )
        else if (!validAmounts)
          const StatusNotice(title: 'Проверьте суммы', warning: true),
        if (console &&
            budget.records('account').isNotEmpty &&
            budget.savingsAccounts.isEmpty &&
            budget.records('account').length <= 3)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 6,
            children: [
              const SignalLabel('Счёт поступления'),
              SignalOptions<String>(
                key: const Key('receipt-account'),
                items: {
                  for (final e in budget.records('account'))
                    e.entity: e.accountLabel,
                },
                value: account,
                onChanged: busy ? null : (v) => setState(() => account = v),
              ),
            ],
          )
        else if (console)
          SignalSelect<String>(
            key: const Key('receipt-account'),
            label: 'Счёт поступления',
            value: account,
            items: {
              for (final e in budget.records('account'))
                e.entity: e.accountLabel,
            },
            onChanged: busy ? null : (v) => setState(() => account = v),
          )
        else
          DropdownButtonFormField<String>(
            key: const Key('receipt-account'),
            initialValue: account,
            isExpanded: true,
            decoration: const InputDecoration(
              filled: true,
              labelText: 'Счёт поступления',
            ),
            items: [
              for (final e in budget.records('account'))
                DropdownMenuItem(value: e.entity, child: Text(e.accountLabel)),
            ],
            onChanged: busy ? null : (value) => setState(() => account = value),
          ),
        SignalField(
          label: 'Дата поступления',
          child: TextField(
            key: const Key('receipt-date'),
            controller: date,
            enabled: !busy,
            decoration:
                (console
                        ? signalInput(context)
                        : const InputDecoration(
                            filled: true,
                            labelText: 'Дата поступления',
                          ))
                    .copyWith(
                      suffixIcon: DateButton(
                        controller: date,
                        enabled: !busy,
                        onChanged: () => setState(() => error = null),
                      ),
                    ),
          ),
        ),
        SignalField(
          label: 'Кто вернул деньги / заметка',
          child: TextField(
            key: const Key('receipt-note'),
            controller: note,
            minLines: 2,
            maxLines: 3,
            enabled: !busy,
            decoration: console
                ? signalInput(context)
                : const InputDecoration(
                    filled: true,
                    labelText: 'Кто вернул деньги / заметка',
                  ),
          ),
        ),
        if (budget.expectations.isNotEmpty || expected != 'none')
          if (console)
            SignalSelect<String>(
              key: const Key('receipt-expected'),
              label: 'Связать с ожиданием',
              value: expected,
              items: {
                'none': 'Без связи',
                for (final e in budget.expectations)
                  e.entity:
                      '${e.data['date']} · ${rub(e.data['amount'] as int)}',
              },
              onChanged: busy ? null : (v) => setState(() => expected = v),
            )
          else
            DropdownButtonFormField<String>(
              key: const Key('receipt-expected'),
              initialValue: expected,
              isExpanded: true,
              decoration: const InputDecoration(
                filled: true,
                labelText: 'Связать с ожиданием',
              ),
              items: [
                const DropdownMenuItem(value: 'none', child: Text('Без связи')),
                for (final e in budget.expectations)
                  DropdownMenuItem(
                    value: e.entity,
                    child: Text(
                      '${e.data['date']} · ${rub(e.data['amount'] as int)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (value) => setState(() => expected = value ?? 'none'),
            ),
        if (error != null)
          StatusNotice(
            key: const Key('receipt-error'),
            title: 'Не удалось сохранить',
            message: error,
            warning: true,
          ),
        if (busy) const LinearProgressIndicator(),
      ],
    );
    final actions = <Widget>[
      if (widget.operation != null)
        TextButton(
          onPressed: busy ? null : () => save(cancel: true),
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          child: const Text('Отменить запись'),
        ),
      if (console) ...[
        SignalDialogAction(
          'Отмена',
          onPressed: busy ? null : () => Navigator.pop(context),
        ),
        SignalDialogAction(
          'Сохранить',
          primary: true,
          onPressed: busy || amounts.isEmpty ? null : save,
        ),
      ] else ...[
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton.icon(
          onPressed: busy || amounts.isEmpty ? null : save,
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Сохранить'),
        ),
      ],
    ];
    if (console) {
      return SignalDialog(
        title: widget.type == 'refund'
            ? 'Возврат покупки'
            : 'Возмещение расходов',
        content: content,
        actions: actions,
      );
    }
    return AlertDialog(
      constraints: const BoxConstraints(maxWidth: 560),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      title: FormDialogTitle(
        title: widget.type == 'refund'
            ? 'Возврат покупки'
            : 'Возмещение расходов',
        icon: Icons.undo,
        description: 'Выберите расход и укажите, сколько вернули.',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(child: content),
      ),
      actions: actions,
    );
  }
}
