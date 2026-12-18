part of 'signal_ui.dart';

const _display = 'packages/signal_ui/Oswald';

bool signalOriginal(BuildContext context) =>
    SignalScreen.maybeOf(context)?.style.mode == SignalMode.original;

BoxDecoration signalPlate(
  BuildContext context,
  Color fill,
  double radius, {
  Color? accent,
}) {
  if (!signalOriginal(context)) {
    return BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(
        SignalScreen.maybeOf(context)?.style.mode == SignalMode.mono
            ? 3
            : radius,
      ),
    );
  }
  final ink = accent ?? Theme.of(context).colorScheme.primary;
  return BoxDecoration(
    color: fill,
    border: Border(
      left: BorderSide(color: ink, width: 3),
      top: BorderSide(color: ink.withValues(alpha: .44)),
      right: BorderSide(color: ink.withValues(alpha: .44)),
      bottom: BorderSide(color: ink.withValues(alpha: .44)),
    ),
  );
}

class _ConsoleFrame extends BeveledRectangleBorder {
  _ConsoleFrame(this.ink)
    : super(
        side: BorderSide(color: ink.withValues(alpha: .72)),
        borderRadius: const BorderRadius.only(
          topRight: Radius.circular(14),
          bottomLeft: Radius.circular(12),
        ),
      );
  final Color ink;
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    super.paint(canvas, rect, textDirection: textDirection);
    if (rect.width < 110 || rect.height < 48) return;
    final pen = Paint()..color = ink;
    canvas.drawRect(
      Rect.fromLTWH(rect.left, rect.top, rect.width * .31, 3),
      pen,
    );
    for (int i = 0; i < 3; i++) {
      canvas.drawRect(
        Rect.fromLTWH(rect.left + rect.width * .31 + 3 + i * 5, rect.top, 3, 3),
        pen,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(rect.right - 24, rect.bottom - 3, 24, 3),
      pen,
    );
    canvas.drawRect(
      Rect.fromLTWH(rect.right - 3, rect.bottom - 11, 3, 11),
      pen,
    );
  }
}

class _ButtonMarks extends CustomPainter {
  const _ButtonMarks();
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()
      ..color = const Color(0x9a12090a)
      ..strokeWidth = 2;
    for (final x in [5.0, 10.0, 15.0]) {
      canvas.drawLine(
        Offset(size.width - x, size.height - 3),
        Offset(size.width - x + 4, size.height - 11),
        ink,
      );
    }
  }

  @override
  bool shouldRepaint(_ButtonMarks oldDelegate) => false;
}

class SignalSwitchTile extends StatelessWidget {
  const SignalSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });
  final Widget title;
  final Widget? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    if (!signalOriginal(context)) {
      return SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        title: title,
        subtitle: subtitle,
        value: value,
        onChanged: onChanged,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final ink = value ? scheme.secondary : scheme.onSurfaceVariant;
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        child: InkWell(
          onTap: () => onChanged(!value),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black,
              border: Border.all(color: value ? ink : scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 11, 9, 11),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle(
                          style: Theme.of(context).textTheme.titleMedium!,
                          child: title,
                        ),
                        if (subtitle != null)
                          DefaultTextStyle(
                            style: Theme.of(context).textTheme.bodySmall!,
                            child: subtitle!,
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ExcludeSemantics(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: value ? ink : scheme.surface,
                        border: Border.all(color: ink),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Text(
                          value ? 'ВКЛ' : 'ВЫКЛ',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: value ? scheme.onSecondary : ink,
                                letterSpacing: 1.2,
                              ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SignalChannel extends StatelessWidget {
  const SignalChannel({
    super.key,
    required this.number,
    required this.selected,
  });
  final int number;
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = selected ? scheme.primary : scheme.onSurfaceVariant;
    return ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected) Icon(Icons.play_arrow, size: 14, color: ink),
          Text(
            number.toString().padLeft(2, '0'),
            style: TextStyle(
              fontFamily: _display,
              fontWeight: FontWeight.w600,
              fontSize: 18,
              height: 1.2,
              letterSpacing: 1,
              color: ink,
              shadows: selected ? SignalGlow.text(context) : null,
            ),
          ),
        ],
      ),
    );
  }
}

class SignalNavigation extends StatelessWidget {
  const SignalNavigation({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              for (final (i, label) in labels.indexed)
                Expanded(
                  child: Semantics(
                    selected: i == selectedIndex,
                    button: true,
                    child: InkWell(
                      onTap: () => onSelected(i),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: i == selectedIndex
                              ? scheme.primaryContainer
                              : null,
                          border: Border(
                            top: BorderSide(
                              color: i == selectedIndex
                                  ? scheme.primary
                                  : scheme.outlineVariant,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SignalChannel(
                                number: i + 1,
                                selected: i == selectedIndex,
                              ),
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: i == selectedIndex
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SignalKeyIcon extends StatelessWidget {
  const SignalKeyIcon(this.icon, {super.key, this.active = false});
  final IconData icon;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = active ? scheme.secondary : scheme.primary;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: ink.withValues(alpha: .07),
        shape: BeveledRectangleBorder(
          borderRadius: const BorderRadius.only(topRight: Radius.circular(6)),
          side: BorderSide(color: ink.withValues(alpha: .65)),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icon, color: ink, size: 18),
      ),
    );
  }
}

class SignalSectionTitle extends StatelessWidget {
  const SignalSectionTitle(this.title, {super.key});
  final String title;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), ink = theme.colorScheme.primary;
    return Semantics(
      header: true,
      child: Row(
        children: [
          ColoredBox(color: ink, child: const SizedBox(width: 4, height: 17)),
          const SizedBox(width: 9),
          Flexible(
            flex: 5,
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.titleMedium?.copyWith(
                color: ink,
                letterSpacing: 1.1,
                shadows: SignalGlow.text(context),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(child: Divider(color: theme.colorScheme.outlineVariant)),
        ],
      ),
    );
  }
}

class SignalDisclosure extends StatefulWidget {
  const SignalDisclosure({
    super.key,
    required this.title,
    required this.children,
    this.leading,
  });
  final Widget title;
  final Widget? leading;
  final List<Widget> children;
  @override
  State<SignalDisclosure> createState() => _SignalDisclosureState();
}

class _SignalDisclosureState extends State<SignalDisclosure> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    if (!signalOriginal(context)) {
      return ExpansionTile(
        title: widget.title,
        leading: widget.leading,
        children: widget.children,
      );
    }
    final theme = Theme.of(context), ink = theme.colorScheme.primary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: expanded,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              shape: const RoundedRectangleBorder(),
              side: BorderSide(
                color: expanded ? ink : theme.colorScheme.outline,
              ),
              backgroundColor: Colors.black,
            ),
            onPressed: () => setState(() => expanded = !expanded),
            child: Row(
              children: [
                Expanded(child: widget.title),
                Icon(expanded ? Icons.remove : Icons.add, size: 19),
              ],
            ),
          ),
        ),
        if (expanded)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: widget.children,
            ),
          ),
      ],
    );
  }
}
