import 'package:flutter/material.dart';
import 'design_system.dart';

class FieldSpec {
  final String key, label, value;
  final Map<String, String>? choices;
  final bool numeric, prominent;
  final List<String> suggestions;
  const FieldSpec(
    this.key,
    this.label, {
    this.value = '',
    this.choices,
    this.numeric = false,
    this.prominent = false,
    this.suggestions = const [],
  });
}

Future<void> edit(
  BuildContext context,
  String title,
  List<FieldSpec> fields,
  Future<void> Function(Map<String, String>) save, {
  IconData icon = Icons.edit_outlined,
  String? description,
}) => showDialog<void>(
  context: context,
  builder: (_) => EntryDialog(
    title: title,
    fields: fields,
    save: save,
    icon: icon,
    description: description,
  ),
);

class EntryDialog extends StatefulWidget {
  final String title;
  final List<FieldSpec> fields;
  final Future<void> Function(Map<String, String>) save;
  final IconData icon;
  final String? description;
  const EntryDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.save,
    this.icon = Icons.edit_outlined,
    this.description,
  });
  @override
  State<EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<EntryDialog> {
  late final controllers = {
    for (final f in widget.fields) f.key: TextEditingController(text: f.value),
  };
  bool busy = false;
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

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.save({
        for (final e in controllers.entries) e.key: e.value.text,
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
  Widget build(BuildContext context) => AlertDialog(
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
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          for (final f in widget.fields)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                if (f.choices == null)
                  TextField(
                    key: Key(f.key),
                    controller: controllers[f.key],
                    enabled: !busy,
                    onChanged: clearError,
                    keyboardType: f.numeric
                        ? const TextInputType.numberWithOptions(
                            decimal: true,
                            signed: true,
                          )
                        : f.key == 'note'
                        ? TextInputType.multiline
                        : TextInputType.text,
                    minLines: f.key == 'note' ? 2 : 1,
                    maxLines: f.key == 'note' ? 3 : 1,
                    style: f.prominent
                        ? Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          )
                        : null,
                    decoration: InputDecoration(
                      labelText: f.label,
                      filled: true,
                      fillColor: f.prominent
                          ? AppColors.accentSoft
                          : const Color(0xFFF8F7FA),
                      alignLabelWithHint: f.key == 'note',
                    ),
                  )
                else
                  DropdownButtonFormField<String>(
                    key: Key(f.key),
                    initialValue: f.value.isEmpty ? null : f.value,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: f.label,
                      filled: true,
                      fillColor: const Color(0xFFF8F7FA),
                    ),
                    items: [
                      for (final e in f.choices!.entries)
                        DropdownMenuItem(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: busy
                        ? null
                        : (value) {
                            controllers[f.key]!.text = value ?? '';
                            clearError();
                          },
                  ),
                if (f.suggestions.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final suggestion in f.suggestions)
                        ActionChip(
                          label: Text(suggestion),
                          onPressed: busy
                              ? null
                              : () {
                                  controllers[f.key]!.text = suggestion;
                                  clearError();
                                },
                        ),
                    ],
                  ),
              ],
            ),
          if (error != null)
            StatusNotice(
              key: const Key('form-error'),
              title: 'Не удалось сохранить',
              message: error,
              warning: true,
            ),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    ),
    actions: [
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
