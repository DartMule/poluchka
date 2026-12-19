import 'package:flutter/material.dart';
import 'design_system.dart';
import 'budget.dart';
import 'money_input.dart';
import 'console_pickers.dart';

class FieldSpec {
  final String key, label, value;
  final bool toggle;
  final bool Function(Map<String, String>)? visibleWhen;
  final Map<String, String>? choices;
  final bool numeric, monetary, prominent, detail, isDate;
  final List<String> suggestions;
  final Map<String, String> suggestionLabels;
  const FieldSpec(
    this.key,
    this.label, {
    this.value = '',
    this.toggle = false,
    this.visibleWhen,
    this.choices,
    this.numeric = false,
    this.monetary = false,
    this.isDate = false,
    this.prominent = false,
    this.detail = false,
    this.suggestions = const [],
    this.suggestionLabels = const {},
  });
}

Future<void> edit(
  BuildContext context,
  String title,
  List<FieldSpec> fields,
  Future<void> Function(Map<String, String>) save, {
  IconData icon = Icons.edit_outlined,
  String? description,
  String? detailsLabel,
}) => showDialog<void>(
  context: context,
  builder: (_) => EntryDialog(
    title: title,
    fields: fields,
    save: save,
    icon: icon,
    description: description,
    detailsLabel: detailsLabel,
  ),
);

class EntryDialog extends StatefulWidget {
  final String title;
  final List<FieldSpec> fields;
  final Future<void> Function(Map<String, String>) save;
  final IconData icon;
  final String? description, detailsLabel;
  const EntryDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.save,
    this.icon = Icons.edit_outlined,
    this.description,
    this.detailsLabel,
  });
  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  late final controllers = {
    for (final f in widget.fields)
      f.key: TextEditingController(
        text: f.monetary ? moneyInputText(f.value) : f.value,
      ),
  };
  bool expanded = false;
  bool busy = false;
  late final details = widget.fields.where((field) => field.detail).toList();

  String get summary {
    if (widget.detailsLabel != null) return widget.detailsLabel!;
    final parts = <String>[];
    for (final field in details) {
      final value = controllers[field.key]!.text.trim();
      if (value.isEmpty) continue;
      parts.add(
        field.choices?[value] ??
            field.suggestionLabels[value] ??
            (field.key == 'note' ? 'Есть заметка' : value),
      );
    }
    if (controllers['note']?.text.trim().isEmpty == true) {
      parts.add('+ заметка');
    }
    return parts.join(' · ');
  }

  final errorKey = GlobalKey();
  String? error;
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void clearError([String? _]) {
    if (error != null) setState(() => error = null);
  }

  void choose(String key, String value) {
    setState(() {
      final current = controllers[key]!;
      // При смене направления перевода меняем счета местами.
      if ((key == 'account' || key == 'to') &&
          controllers.containsKey('to') &&
          controllers.containsKey('account')) {
        final other = controllers[key == 'account' ? 'to' : 'account']!;
        if (other.text == value) other.text = current.text;
      }
      current.text = value;
      error = null;
    });
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (controllers['amount']?.text.trim().isEmpty == true) {
        throw const FormatException('Укажите сумму');
      }
      await widget.save({
        for (final e in controllers.entries) e.key: e.value.text,
      });
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => error = e is FormatException ? e.message : e.toString());
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = errorKey.currentContext;
          if (target != null) {
            Scrollable.ensureVisible(
              target,
              alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            );
          }
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final console = signalOriginal(context);
    final values = {for (final e in controllers.entries) e.key: e.value.text};
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: console ? 12 : 16,
      children: [
        if (console && widget.description != null) Text(widget.description!),
        for (final f in widget.fields)
          if (f.visibleWhen?.call(values) ?? true) ...[
            if (details.isNotEmpty && f == details.first)
              OutlinedButton(
                key: const Key('entry-details'),
                style: console
                    ? OutlinedButton.styleFrom(
                        shape: const RoundedRectangleBorder(),
                      )
                    : null,
                onPressed: busy
                    ? null
                    : () => setState(() => expanded = !expanded),
                child: Row(
                  children: [
                    if (!console) ...[
                      Icon(
                        widget.detailsLabel == null
                            ? Icons.account_balance_wallet_outlined
                            : Icons.tune,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(expanded ? 'Скрыть подробности' : summary),
                    ),
                    Icon(
                      console
                          ? (expanded ? Icons.remove : Icons.add)
                          : expanded
                          ? Icons.expand_less
                          : Icons.expand_more,
                    ),
                  ],
                ),
              ),
            if (!f.detail || expanded)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  if (f.toggle)
                    Semantics(
                      toggled: values[f.key] == 'yes',
                      child: OutlinedButton(
                        key: Key(f.key),
                        style: console
                            ? OutlinedButton.styleFrom(
                                shape: const RoundedRectangleBorder(),
                              )
                            : null,
                        onPressed: busy
                            ? null
                            : () => choose(
                                f.key,
                                values[f.key] == 'yes' ? 'no' : 'yes',
                              ),
                        child: Row(
                          children: [
                            Icon(
                              values[f.key] == 'yes'
                                  ? Icons.check_box_outlined
                                  : Icons.check_box_outline_blank,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(f.label)),
                          ],
                        ),
                      ),
                    )
                  else if (f.choices == null)
                    SignalField(
                      label: f.label,
                      child: TextField(
                        key: Key(f.key),
                        controller: controllers[f.key],
                        autofocus:
                            f.prominent &&
                            details.isNotEmpty &&
                            f == widget.fields.first,
                        onSubmitted:
                            details.isNotEmpty &&
                                !expanded &&
                                f.key == 'category' &&
                                !controllers.containsKey('expected')
                            ? (_) => save()
                            : null,
                        enabled: !busy,
                        onChanged: clearError,
                        inputFormatters: f.monetary
                            ? const [MoneyInputFormatter()]
                            : null,
                        selectAllOnFocus: f.monetary ? true : null,
                        keyboardType: f.numeric || f.monetary
                            ? TextInputType.numberWithOptions(
                                decimal: true,
                                signed:
                                    !f.monetary ||
                                    f.key == 'opening' ||
                                    f.key == 'actual',
                              )
                            : f.key == 'note'
                            ? TextInputType.multiline
                            : TextInputType.text,
                        minLines: f.key == 'note' ? 2 : 1,
                        maxLines: f.key == 'note' ? 3 : 1,
                        style: f.prominent
                            ? Theme.of(
                                context,
                              ).textTheme.headlineMedium?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              )
                            : null,
                        decoration: console
                            ? signalInput(
                                context,
                                hint: f.isDate
                                    ? 'ГГГГ-ММ-ДД'
                                    : f.monetary
                                    ? '0,00'
                                    : null,
                                suffixIcon: f.isDate
                                    ? DateButton(
                                        controller: controllers[f.key]!,
                                        enabled: !busy,
                                        onChanged: clearError,
                                      )
                                    : null,
                              )
                            : InputDecoration(
                                labelText: f.label,
                                suffixIcon: f.isDate
                                    ? DateButton(
                                        controller: controllers[f.key]!,
                                        enabled: !busy,
                                        onChanged: clearError,
                                      )
                                    : null,
                                hintText: f.isDate
                                    ? 'ГГГГ-ММ-ДД'
                                    : f.monetary
                                    ? '0,00'
                                    : null,
                                filled: true,
                                fillColor: f.prominent
                                    ? Theme.of(
                                        context,
                                      ).colorScheme.primaryContainer
                                    : Theme.of(context).colorScheme.surface,
                                alignLabelWithHint: f.key == 'note',
                              ),
                      ),
                    )
                  else if (f.key == 'kind' && f.choices!.containsKey('deposit'))
                    _AccountKindPicker(
                      key: Key(f.key),
                      selected: AccountType.values.byName(
                        controllers[f.key]!.text,
                      ),
                      creating: controllers.containsKey('opening'),
                      onChanged: busy
                          ? null
                          : (type) => choose(f.key, type.name),
                    )
                  else if (console)
                    SignalSelect<String>(
                      key: Key(f.key),
                      label: f.label,
                      value: controllers[f.key]!.text,
                      items: f.choices!,
                      onChanged: busy ? null : (v) => choose(f.key, v),
                    )
                  else
                    DropdownButtonFormField<String>(
                      key: Key(f.key),
                      initialValue: controllers[f.key]!.text.isEmpty
                          ? null
                          : controllers[f.key]!.text,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: f.label,
                        filled: true,
                      ),
                      items: [
                        for (final e in f.choices!.entries)
                          DropdownMenuItem(
                            value: e.key,
                            child: Text(
                              e.value,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: busy
                          ? null
                          : (value) => choose(f.key, value ?? ''),
                    ),
                  if (f.suggestions.isNotEmpty)
                    if (console)
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: controllers[f.key]!,
                        builder: (_, value, _) => SignalOptions<String>(
                          items: {
                            for (final v in f.suggestions)
                              v: f.suggestionLabels[v] ?? v,
                          },
                          value: value.text,
                          onChanged: busy
                              ? null
                              : (v) {
                                  controllers[f.key]!.text = v;
                                  FocusScope.of(context).unfocus();
                                  clearError();
                                },
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final suggestion in f.suggestions)
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: controllers[f.key]!,
                              builder: (_, value, _) => ChoiceChip(
                                selected: value.text == suggestion,
                                showCheckmark: false,
                                selectedColor: Theme.of(
                                  context,
                                ).colorScheme.primaryContainer,
                                label: Text(
                                  f.suggestionLabels[suggestion] ?? suggestion,
                                ),
                                onSelected: busy
                                    ? null
                                    : (_) {
                                        controllers[f.key]!.text = suggestion;
                                        FocusScope.of(context).unfocus();
                                        clearError();
                                      },
                              ),
                            ),
                        ],
                      ),
                ],
              ),
          ],
        if (error != null)
          KeyedSubtree(
            key: errorKey,
            child: StatusNotice(
              key: const Key('form-error'),
              title: 'Не удалось сохранить',
              message: error,
              warning: true,
            ),
          ),
        if (busy) const LinearProgressIndicator(),
      ],
    );
    if (console) {
      return SignalDialog(
        title: widget.title,
        content: content,
        actions: [
          SignalDialogAction(
            'Отмена',
            onPressed: busy ? null : () => Navigator.pop(context),
          ),
          SignalDialogAction(
            'Сохранить',
            primary: true,
            onPressed: busy ? null : save,
          ),
        ],
      );
    }
    return AlertDialog(
      scrollable: true,
      constraints: const BoxConstraints(maxWidth: 560),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      contentPadding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      actionsPadding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      title: FormDialogTitle(
        title: widget.title,
        icon: widget.icon,
        description: widget.description,
      ),
      content: SizedBox(width: 460, child: content),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        SignalGlow(
          child: FilledButton.icon(
            onPressed: busy ? null : save,
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Сохранить'),
          ),
        ),
      ],
    );
  }
}

class DateButton extends StatelessWidget {
  const DateButton({
    super.key,
    required this.controller,
    required this.enabled,
    required this.onChanged,
  });
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Выбрать дату',
    icon: const Icon(Icons.calendar_month_outlined),
    onPressed: !enabled
        ? null
        : () async {
            FocusScope.of(context).unfocus();
            final initial =
                DateTime.tryParse(controller.text) ?? DateTime.now();
            final picked = signalOriginal(context)
                ? await showDialog<DateTime>(
                    barrierColor: Colors.black87,
                    context: context,
                    builder: (_) => ConsoleCalendar(initial: initial),
                  )
                : await showDatePicker(
                    context: context,
                    initialDate: initial,
                    firstDate: DateTime(
                      initial.year < 1900 ? initial.year : 1900,
                    ),
                    lastDate: DateTime(
                      initial.year > 2200 ? initial.year : 2200,
                      12,
                      31,
                    ),
                  );
            if (context.mounted && picked != null) {
              controller.text = dateKey(picked);
              onChanged();
            }
          },
  );
}

class _AccountKindPicker extends StatelessWidget {
  const _AccountKindPicker({
    super.key,
    required this.selected,
    required this.creating,
    required this.onChanged,
  });
  final AccountType selected;
  final bool creating;
  final ValueChanged<AccountType>? onChanged;
  @override
  Widget build(BuildContext context) {
    final console = signalOriginal(context);
    final colors = Theme.of(context).colorScheme;
    final single =
        MediaQuery.sizeOf(context).width <
        MediaQuery.textScalerOf(context).scale(240) + 80;
    final rows = single
        ? [
            for (final type in AccountType.values) [type],
          ]
        : const [
            [AccountType.account, AccountType.cash],
            [AccountType.savings, AccountType.deposit],
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        if (console)
          const SignalLabel('Тип счёта')
        else
          const Text('Тип счёта'),
        for (final row in rows)
          Row(
            spacing: 6,
            children: [
              for (final type in row)
                Expanded(
                  child: Semantics(
                    selected: selected == type,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: console ? const RoundedRectangleBorder() : null,
                        backgroundColor: selected == type
                            ? colors.primary
                            : null,
                        foregroundColor: selected == type
                            ? colors.onPrimary
                            : null,
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 8,
                        ),
                      ),
                      onPressed: onChanged == null
                          ? null
                          : () => onChanged!(type),
                      child: Text(
                        type == AccountType.savings
                            ? 'Накопительный'
                            : type.label,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        if (creating && selected.isSavings)
          const Text('Оставьте 0 ₽, если будете пополнять с карты.'),
      ],
    );
  }
}
