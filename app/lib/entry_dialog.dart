import 'package:flutter/material.dart';

class FieldSpec {
  final String key, label, value;
  final Map<String, String>? choices;
  final bool numeric;
  final List<String> suggestions;
  const FieldSpec(
    this.key,
    this.label, {
    this.value = '',
    this.choices,
    this.numeric = false,
    this.suggestions = const [],
  });
}

Future<void> edit(
  BuildContext context,
  String title,
  List<FieldSpec> fields,
  Future<void> Function(Map<String, String>) save,
) => showDialog<void>(
  context: context,
  builder: (_) => EntryDialog(title: title, fields: fields, save: save),
);

class EntryDialog extends StatefulWidget {
  final String title;
  final List<FieldSpec> fields;
  final Future<void> Function(Map<String, String>) save;
  const EntryDialog({
    super.key,
    required this.title,
    required this.fields,
    required this.save,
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

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in widget.fields)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: f.choices == null
                    ? TextField(
                        key: Key(f.key),
                        controller: controllers[f.key],
                        enabled: !busy,
                        keyboardType: f.numeric
                            ? const TextInputType.numberWithOptions(
                                decimal: true,
                                signed: true,
                              )
                            : TextInputType.text,
                        decoration: InputDecoration(labelText: f.label),
                      )
                    : DropdownButtonFormField<String>(
                        key: Key(f.key),
                        initialValue: f.value.isEmpty ? null : f.value,
                        isExpanded: true,
                        decoration: InputDecoration(labelText: f.label),
                        items: [
                          for (final e in f.choices!.entries)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                        ],
                        onChanged: busy
                            ? null
                            : (value) => controllers[f.key]!.text = value ?? '',
                      ),
              ),
            for (final f in widget.fields.where(
              (f) => f.suggestions.isNotEmpty,
            ))
              Wrap(
                spacing: 8,
                children: [
                  for (final suggestion in f.suggestions)
                    ActionChip(
                      label: Text(suggestion),
                      onPressed: busy
                          ? null
                          : () => controllers[f.key]!.text = suggestion,
                    ),
                ],
              ),
            if (error != null) Text(error!, key: const Key('form-error')),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Отмена'),
      ),
      FilledButton(
        onPressed: busy
            ? null
            : () async {
                setState(() => busy = true);
                try {
                  await widget.save({
                    for (final e in controllers.entries) e.key: e.value.text,
                  });
                  if (context.mounted) Navigator.pop(context);
                } catch (e) {
                  if (mounted) setState(() => error = e.toString());
                } finally {
                  if (mounted) setState(() => busy = false);
                }
              },
        child: const Text('Сохранить'),
      ),
    ],
  );
}
