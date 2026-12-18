part of 'signal_ui.dart';

class SignalDialog extends StatelessWidget {
  const SignalDialog({
    super.key,
    required this.title,
    this.mark,
    required this.content,
    required this.actions,
  });
  final String title;
  final String? mark;
  final Widget content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final glow = SignalGlow.active(context);
    return Dialog(
      elevation: 0,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      constraints: const BoxConstraints(maxWidth: 454),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: colors.primary, width: 1.5),
          boxShadow: glow
              ? [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: .28),
                    blurRadius: 18,
                    spreadRadius: 1,
                    blurStyle: BlurStyle.outer,
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SignalHeading(title: title, mark: mark, namesRoute: true),
                      const SizedBox(height: 16),
                      content,
                    ],
                  ),
                ),
              ),
              const Divider(height: 26),
              OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: 10,
                overflowSpacing: 8,
                children: actions,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SignalDialogAction extends StatelessWidget {
  const SignalDialogAction(
    this.label, {
    super.key,
    required this.onPressed,
    this.primary = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(88, 46)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      ),
      shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
      textStyle: WidgetStatePropertyAll(
        Theme.of(context).textTheme.labelLarge?.copyWith(letterSpacing: 1),
      ),
    );
    if (primary) {
      return SignalGlow(
        child: FilledButton(
          style: style,
          onPressed: onPressed,
          child: Text(label),
        ),
      );
    }
    return OutlinedButton(
      style: style.copyWith(
        side: WidgetStatePropertyAll(BorderSide(color: colors.primary)),
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}

class SignalOptions<T> extends StatelessWidget {
  const SignalOptions({
    super.key,
    required this.items,
    required this.value,
    required this.onChanged,
  });
  final Map<T, String> items;
  final T? value;
  final ValueChanged<T>? onChanged;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (_, bounds) {
        if (items.isEmpty) return const SizedBox.shrink();
        final available = bounds.hasBoundedWidth ? bounds.maxWidth : 320.0;
        final columns = math.min(
          items.length,
          math.max(
            1,
            (available / MediaQuery.textScalerOf(context).scale(64)).floor(),
          ),
        );
        return Wrap(
          spacing: 3,
          runSpacing: 3,
          children: [
            for (final entry in items.entries)
              SizedBox(
                width: (available - (columns - 1) * 3) / columns,
                child: Semantics(
                  selected: entry.key == value,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: entry.key == value
                          ? colors.onPrimary
                          : colors.primary,
                      backgroundColor: entry.key == value
                          ? colors.primary
                          : colors.surface,
                      side: BorderSide(
                        color: entry.key == value
                            ? colors.primary
                            : colors.outlineVariant,
                      ),
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 6,
                      ),
                      shape: const RoundedRectangleBorder(),
                    ),
                    onPressed: onChanged == null
                        ? null
                        : () => onChanged!(entry.key),
                    child: Text(entry.value, textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class SignalHeading extends StatelessWidget {
  const SignalHeading({
    super.key,
    required this.title,
    this.mark,
    this.namesRoute = false,
  });
  final String title;
  final String? mark;
  final bool namesRoute;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return Semantics(
      namesRoute: namesRoute,
      header: true,
      child: Row(
        children: [
          if (mark != null)
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Text(
                  mark!,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.secondary,
                  ),
                ),
              ),
            ),
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.titleLarge?.copyWith(
                color: colors.primary,
                letterSpacing: 1.35,
                shadows: SignalGlow.text(context),
              ),
            ),
          ),
          const SizedBox(width: 10),
          CustomPaint(
            size: const Size(42, 11),
            painter: _Hatching(colors.primary),
          ),
        ],
      ),
    );
  }
}

InputDecoration signalInput(
  BuildContext context, {
  String? hint,
  Widget? suffixIcon,
}) {
  final colors = Theme.of(context).colorScheme;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.zero,
    borderSide: BorderSide(color: colors.outline),
  );
  return InputDecoration(
    filled: true,
    fillColor: Colors.black,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    hintText: hint,
    suffixIcon: suffixIcon,
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: colors.primary, width: 1.5),
    ),
  );
}

class SignalSelect<T extends Object> extends StatelessWidget {
  const SignalSelect({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });
  final String label;
  final T? value;
  final Map<T, String> items;
  final ValueChanged<T>? onChanged;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        SignalLabel(label),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: colors.onSurface,
            shape: const RoundedRectangleBorder(),
            side: BorderSide(color: colors.outline),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          ),
          onPressed: onChanged == null || items.isEmpty
              ? null
              : () async {
                  FocusScope.of(context).unfocus();
                  final result = await showSignalSelection<T>(
                    context,
                    label: label,
                    items: items,
                    value: value,
                  );
                  if (context.mounted && result != null)
                    onChanged?.call(result);
                },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  items[value] ?? (items.isEmpty ? 'Нет вариантов' : 'Выбрать'),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              Icon(Icons.arrow_drop_down, color: colors.primary),
            ],
          ),
        ),
      ],
    );
  }
}

class SignalField extends StatelessWidget {
  const SignalField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (!signalOriginal(context)) return child;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        ExcludeSemantics(child: SignalLabel(label)),
        Semantics(label: label, child: child),
      ],
    );
  }
}

Future<T?> showSignalSelection<T extends Object>(
  BuildContext context, {
  required String label,
  required Map<T, String> items,
  T? value,
}) => showDialog<T>(
  context: context,
  builder: (ctx) => SignalDialog(
    title: label,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        for (final e in items.entries)
          Semantics(
            selected: value == e.key,
            child: SignalDialogAction(
              e.value,
              primary: value == e.key,
              onPressed: () => Navigator.pop(ctx, e.key),
            ),
          ),
      ],
    ),
    actions: [
      SignalDialogAction('Отмена', onPressed: () => Navigator.pop(ctx)),
    ],
  ),
);
