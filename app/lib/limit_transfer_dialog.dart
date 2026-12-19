import 'package:flutter/material.dart';
import 'budget.dart';
import 'money_input.dart';
import 'dashboard.dart';
import 'design_system.dart';
import 'entry_dialog.dart';
import 'repository.dart';

class LimitTransferDialog extends StatefulWidget {
  const LimitTransferDialog({
    super.key,
    required this.repository,
    required this.month,
    required this.source,
    required this.destination,
    required this.amount,
  });
  final Repository repository;
  final String month, source, destination;
  final int amount;
  @override
  State<LimitTransferDialog> createState() => _LimitTransferDialogState();
}

class _LimitTransferDialogState extends State<LimitTransferDialog> {
  late String input = widget.amount.toStringAsFixedKopecks();
  String? error;
  bool busy = false;
  Future<void> transfer(String value) => widget.repository.change(
    (b) => b.reallocate(
      widget.month,
      widget.source,
      widget.destination,
      money(value),
    ),
  );
  Future<void> save() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await transfer(input);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is FormatException ? e.message : e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!signalOriginal(context)) {
      return EntryDialog(
        title: 'Подтвердить перенос лимита',
        fields: [
          FieldSpec(
            'proposal',
            'Перенос из «${widget.source}» в «${widget.destination}», ₽',
            value: input,
            monetary: true,
          ),
        ],
        save: (v) => transfer(v['proposal']!),
      );
    }
    final theme = Theme.of(context),
        colors = theme.colorScheme,
        budget = widget.repository.budget;
    final limits = budget.limits(widget.month);
    final available = budget.remaining(widget.month, widget.source);
    int? delta;
    try {
      delta = money(input);
    } on FormatException {
      delta = null;
    }
    final valid = delta != null && delta > 0 && delta <= available;
    return SignalDialog(
      title: 'Перенос лимита',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          TextFormField(
            key: const Key('proposal'),
            initialValue: moneyInputText(input),
            enabled: !busy,
            inputFormatters: const [MoneyInputFormatter()],
            selectAllOnFocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: theme.textTheme.headlineMedium?.copyWith(
              color: colors.primary,
              shadows: SignalGlow.text(context),
            ),
            decoration: const InputDecoration(labelText: 'Сумма, ₽'),
            onChanged: (v) => setState(() {
              input = v;
              error = null;
            }),
          ),
          Text(
            'Можно перенести до ${dashboardMoney(available)}',
            style: theme.textTheme.bodySmall,
          ),
          for (final (name, sign) in [
            (widget.source, -1),
            (widget.destination, 1),
          ])
            DecoratedBox(
              decoration: signalPlate(
                context,
                colors.surfaceContainerHigh,
                0,
                accent: sign == 1 ? colors.secondary : colors.primary,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${sign == 1 ? 'Куда' : 'Откуда'} · $name',
                      style: theme.textTheme.titleMedium,
                    ),
                    Wrap(
                      spacing: 10,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(dashboardMoney(limits[name] ?? 0)),
                        if (valid) ...[
                          const Icon(Icons.arrow_forward, size: 16),
                          Text(
                            dashboardMoney((limits[name] ?? 0) + sign * delta),
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: sign == 1
                                  ? colors.secondary
                                  : colors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (error != null || !valid)
            Text(
              error ??
                  (delta != null && delta > available
                      ? 'Недостаточно свободного лимита'
                      : 'Введите положительную сумму'),
              style: TextStyle(color: colors.error),
            ),
        ],
      ),
      actions: [
        SignalDialogAction(
          'Отмена',
          onPressed: busy ? null : () => Navigator.pop(context),
        ),
        SignalDialogAction(
          'Сохранить',
          primary: true,
          onPressed: busy || !valid ? null : save,
        ),
      ],
    );
  }
}
