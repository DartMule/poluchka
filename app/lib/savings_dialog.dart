import 'package:flutter/material.dart';
import 'budget.dart';
import 'dashboard.dart';
import 'design_system.dart';
import 'money_input.dart';
import 'repository.dart';

class SavingsDialog extends StatefulWidget {
  const SavingsDialog({
    super.key,
    required this.repository,
    required this.savings,
    required this.withdraw,
    required this.initialAccount,
  });
  final Repository repository;
  final Revision savings;
  final bool withdraw;
  final String initialAccount;
  @override
  State<SavingsDialog> createState() => _SavingsDialogState();
}

class _SavingsDialogState extends State<SavingsDialog> {
  final amount = TextEditingController();
  late final budget = widget.repository.budget;
  late String everyday = widget.initialAccount;
  String get from => widget.withdraw ? widget.savings.entity : everyday;
  String get to => widget.withdraw ? everyday : widget.savings.entity;
  bool busy = false;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = money(amount.text);
      await widget.repository.change((b) {
        for (final id in [from, to]) {
          if (b.record(id).id != budget.record(id).id ||
              b.balance(id) != budget.balance(id)) {
            throw const FormatException(
              'Остатки изменились. Откройте перевод заново.',
            );
          }
        }
        if (value > b.balance(from)) {
          throw const FormatException('Недостаточно денег на счёте');
        }
        b.operation('transfer', from, value, dateKey(DateTime.now()), to: to);
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is FormatException
              ? e.message
              : 'Не удалось сохранить перевод';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final original = signalOriginal(context);
    final action = widget.withdraw ? 'Снять' : 'Пополнить';
    final title =
        '${widget.withdraw ? 'Снятие' : 'Пополнение'} · ${widget.savings.data['name']}';
    final label = widget.withdraw ? 'Куда' : 'Откуда';
    final choices = {
      for (final a in budget.everydayAccounts) a.entity: a.accountLabel,
    };
    final available = budget.balance(from);
    int value = 0;
    String? problem;
    if (amount.text.isNotEmpty) {
      try {
        value = money(amount.text);
        if (value <= 0) problem = 'Укажите положительную сумму';
        if (value > available) {
          problem = 'Доступно только ${dashboardMoney(available)}';
        }
      } on FormatException catch (e) {
        problem = e.message;
      }
    }
    final submit = busy || problem != null || value <= 0 ? null : save;
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (choices.length > 1)
          if (original)
            SignalSelect<String>(
              label: label,
              value: everyday,
              items: choices,
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      everyday = v;
                      error = null;
                    }),
            )
          else
            DropdownButtonFormField<String>(
              initialValue: everyday,
              decoration: InputDecoration(labelText: label),
              isExpanded: true,
              items: [
                for (final option in choices.entries)
                  DropdownMenuItem(
                    value: option.key,
                    child: Text(option.value),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      everyday = v!;
                      error = null;
                    }),
            ),
        SignalField(
          label: 'Сумма, ₽',
          child: TextField(
            key: const Key('amount'),
            controller: amount,
            autofocus: true,
            enabled: !busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: const [MoneyInputFormatter()],
            onChanged: (_) => setState(() => error = null),
            style: Theme.of(context).textTheme.headlineMedium,
            decoration:
                (original
                        ? signalInput(context, hint: '0,00')
                        : const InputDecoration(
                            labelText: 'Сумма, ₽',
                            hintText: '0,00',
                          ))
                    .copyWith(
                      suffixIcon: available <= 0
                          ? null
                          : TextButton(
                              onPressed: busy
                                  ? null
                                  : () => setState(() {
                                      amount.text = moneyInputText(
                                        available.toStringAsFixedKopecks(),
                                      );
                                      error = null;
                                    }),
                              child: const Text('Вся сумма'),
                            ),
                    ),
          ),
        ),
        if (problem != null || error != null)
          StatusNotice(title: problem ?? error!, warning: true),
        SignalPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(
                value > 0 && problem == null ? 'После перевода' : 'Сейчас',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              for (final id in [from, to])
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(
                      '${id == from ? '↗' : '↙'}  ${budget.record(id).data['name']}',
                    ),
                    Text(
                      dashboardMoney(
                        budget.balance(id) +
                            (problem == null
                                ? (id == from ? -value : value)
                                : 0),
                      ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
    if (original) {
      return SignalDialog(
        title: title,
        content: content,
        actions: [
          SignalDialogAction(
            'Отмена',
            onPressed: busy ? null : () => Navigator.pop(context),
          ),
          SignalDialogAction(action, primary: true, onPressed: submit),
        ],
      );
    }
    return AlertDialog(
      title: Text(title),
      scrollable: true,
      content: SizedBox(width: 380, child: content),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(onPressed: submit, child: Text(action)),
      ],
    );
  }
}
