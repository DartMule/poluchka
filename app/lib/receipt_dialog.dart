import 'package:flutter/material.dart';
import 'budget.dart';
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
        text: entry.value.toStringAsFixedKopecks(),
      ),
  };
  late String? account =
      widget.operation?.data['account'] as String? ??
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
        description:
            'Укажите фактически полученные суммы по исходным расходам.',
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Ожидание без поступления задаётся в плане.'),
              if (widget.type != 'refund' || amounts.isEmpty) ...[
                KeyedSubtree(
                  key: ValueKey(amounts.keys.join(',')),
                  child: DropdownButtonFormField<String>(
                    key: const Key('source-expense'),
                    initialValue: source,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      filled: true,
                      fillColor: Color(0xFFF8F7FA),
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
                              budget.credited(
                                id,
                                except: widget.operation?.entity,
                              );
                          amounts[id] = TextEditingController(
                            text: (left > 0 ? left : 0)
                                .toStringAsFixedKopecks(),
                          );
                          source = null;
                        }),
                  child: const Text('Добавить расход'),
                ),
              ],
              for (final entry in amounts.entries)
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: Key('allocation:${entry.key}'),
                        controller: entry.value,
                        enabled: !busy,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: AppColors.accentSoft,
                          labelText: '${label(entry.key)}, ₽',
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
              if (validAmounts)
                MoneyMetric(
                  label: 'Всего к зачислению',
                  value: dashboardMoney(total),
                  emphasized: true,
                )
              else
                const StatusNotice(title: 'Проверьте суммы', warning: true),
              DropdownButtonFormField<String>(
                key: const Key('receipt-account'),
                initialValue: account,
                isExpanded: true,
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: Color(0xFFF8F7FA),
                  labelText: 'Счёт поступления',
                ),
                items: [
                  for (final e in budget.records('account'))
                    DropdownMenuItem(
                      value: e.entity,
                      child: Text(e.data['name'] as String),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => account = value),
              ),
              TextField(
                key: const Key('receipt-date'),
                controller: date,
                enabled: !busy,
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: Color(0xFFF8F7FA),
                  labelText: 'Дата поступления, ГГГГ-ММ-ДД',
                ),
              ),
              TextField(
                key: const Key('receipt-note'),
                controller: note,
                minLines: 2,
                maxLines: 3,
                enabled: !busy,
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: Color(0xFFF8F7FA),
                  labelText: 'Кто вернул деньги / заметка',
                ),
              ),
              DropdownButtonFormField<String>(
                key: const Key('receipt-expected'),
                initialValue: expected,
                isExpanded: true,
                decoration: const InputDecoration(
                  filled: true,
                  fillColor: Color(0xFFF8F7FA),
                  labelText: 'Связать с ожиданием',
                ),
                items: [
                  const DropdownMenuItem(
                    value: 'none',
                    child: Text('Без связи'),
                  ),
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
          ),
        ),
      ),
      actions: [
        if (widget.operation != null)
          TextButton(
            onPressed: busy ? null : () => save(cancel: true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Отменить запись'),
          ),
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton.icon(
          onPressed: busy ? null : save,
          icon: const Icon(Icons.check, size: 18),
          label: const Text('Сохранить'),
        ),
      ],
    );
  }
}
