import 'package:flutter/material.dart';
import 'package:signal_ui/signal_ui.dart';
export 'package:signal_ui/signal_ui.dart';

abstract final class AppSpace {
  static const small = 8.0;
  static const medium = 16.0;
  static const large = 24.0;
  static const page = 32.0;
}

const mainPages = [0, 1, 2, 4];

const appDestinations = [
  (
    icon: Icons.home_outlined,
    label: 'Главная',
    title: 'Можно потратить',
    subtitle: 'Ваш бюджет до следующего дохода.',
  ),
  (
    icon: Icons.receipt_long_outlined,
    label: 'История',
    title: 'История операций',
    subtitle: 'Из чего складывается ваш бюджет.',
  ),
  (
    icon: Icons.calendar_month_outlined,
    label: 'Планы',
    title: 'Планы и цели',
    subtitle: 'Повседневные расходы, обязательства и то, на что вы копите.',
  ),
  (
    icon: Icons.shopping_bag_outlined,
    label: 'Покупка',
    title: 'Можно себе позволить?',
    subtitle: 'Проверьте покупку с учётом планов и резервов.',
  ),
  (
    icon: Icons.favorite_outline,
    label: 'Обзор',
    title: 'Итоги недели',
    subtitle: 'Небольшой обзор, чтобы двигаться дальше спокойно.',
  ),
  (
    icon: Icons.settings_outlined,
    label: 'Настройки',
    title: 'Параметры приложения',
    subtitle: 'Напоминания, данные и синхронизация.',
  ),
  (
    icon: Icons.account_balance_wallet_outlined,
    label: 'Счета',
    title: 'Ваши счета',
    subtitle: 'Все счета и наличные в одном месте.',
  ),
];

class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) => MonoArtwork(
    child: Image.asset(
      'assets/poluchka.png',
      width: size,
      height: size,
      excludeFromSemantics: true,
      filterQuality: FilterQuality.medium,
    ),
  );
}

class MonoArtwork extends StatelessWidget {
  const MonoArtwork({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (SignalScreen.maybeOf(context)?.style.mode != SignalMode.mono) {
      return child;
    }
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix([
        .2126,
        .7152,
        .0722,
        0,
        0,
        .2126,
        .7152,
        .0722,
        0,
        0,
        .2126,
        .7152,
        .0722,
        0,
        0,
        0,
        0,
        0,
        1,
        0,
      ]),
      child: child,
    );
  }
}

class PageHeading extends StatelessWidget {
  final String title, subtitle;
  const PageHeading({super.key, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) {
    if (signalOriginal(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          SignalHeading(title: title),
          if (MediaQuery.sizeOf(context).width >= 600)
            Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
    }
    if (MediaQuery.sizeOf(context).width < 600) {
      return Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineLarge),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  final String text;
  const SectionHeading(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 4),
    child: Text(text, style: Theme.of(context).textTheme.titleLarge),
  );
}

class AppSection extends StatelessWidget {
  final Widget child;
  const AppSection({super.key, required this.child});
  @override
  Widget build(BuildContext context) =>
      SignalPanel(padding: AppSpace.large, child: child);
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });
  @override
  Widget build(BuildContext context) => AppSection(
    child: Column(
      spacing: 12,
      children: [
        Icon(icon, size: 32, color: Theme.of(context).colorScheme.primary),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

// Действия остаются доступными при увеличении текста и узком окне.
class ActionGrid extends StatelessWidget {
  final List<Widget> children;
  const ActionGrid({super.key, required this.children});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns =
          constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(334)
          ? 2
          : 1;
      if (columns == 1) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.small,
          children: children,
        );
      }
      return Column(
        spacing: AppSpace.small,
        children: [
          for (var i = 0; i < children.length; i += 2)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: signalOriginal(context)
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.stretch,
                spacing: AppSpace.small,
                children: [
                  Expanded(child: children[i]),
                  if (i + 1 < children.length) Expanded(child: children[i + 1]),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class AppPage extends StatelessWidget {
  final List<Widget> children;
  const AppPage({super.key, required this.children});
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1040),
      child: ListView.separated(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 600
              ? AppSpace.medium
              : AppSpace.page,
        ),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (_, index) => children[index],
      ),
    ),
  );
}

class AdaptiveColumns extends StatelessWidget {
  final Widget primary, secondary;
  const AdaptiveColumns({
    super.key,
    required this.primary,
    required this.secondary,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 760) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 24,
          children: [primary, secondary],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: primary),
          const SizedBox(width: 40),
          Expanded(flex: 6, child: secondary),
        ],
      );
    },
  );
}

class ContentSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  const ContentSection({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      if (signalOriginal(context))
        SignalSectionTitle(title)
      else
        Row(
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ],
        ),
      ...children,
    ],
  );
}

class MoneyMetric extends StatelessWidget {
  final String label, value;
  final bool emphasized, inline;
  const MoneyMetric({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
  }) : inline = false;
  const MoneyMetric.inline({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
  }) : inline = true;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metric = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        if (signalOriginal(context) && inline)
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.primary,
              letterSpacing: 1.05,
            ),
          )
        else if (signalOriginal(context))
          SignalLabel(label)
        else
          Text(label, style: theme.textTheme.bodySmall),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.bold,
            color: emphasized
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurface,
            shadows: emphasized ? SignalGlow.text(context) : null,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    return inline ? metric : SignalPanel(child: metric);
  }
}

class MetricPanel extends StatelessWidget {
  const MetricPanel({super.key, required this.children});
  final List<MoneyMetric> children;
  @override
  Widget build(BuildContext context) => SignalPanel(
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 16,
      runSpacing: 12,
      children: children,
    ),
  );
}

class DetailRow extends StatelessWidget {
  final IconData icon;
  final String title, value, details;
  final VoidCallback? onTap;
  final Widget? action;
  final bool cancelled;
  final String? movement;
  const DetailRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.details,
    this.onTap,
    this.action,
    this.cancelled = false,
    this.movement,
  });
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(signalOriginal(context) ? 0 : 12),
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: signalOriginal(context) ? 8 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (signalOriginal(context))
            SignalRowMark(
              movement: movement,
              cancelled: cancelled,
              interactive: onTap != null,
            )
          else if (movement != null)
            MovementIcon(movement!, cancelled: cancelled)
          else
            DecoratedBox(
              decoration: signalPlate(
                context,
                Theme.of(context).colorScheme.primaryContainer,
                12,
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(
                  icon,
                  color: cancelled
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : Theme.of(context).colorScheme.primary,
                  size: 20,
                ),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 5,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      value,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: cancelled
                            ? Theme.of(context).colorScheme.onSurfaceVariant
                            : movement != null &&
                                  (signalOriginal(context) ||
                                      movement != 'expense')
                            ? signalMovementColor(context, movement!)
                            : Theme.of(context).colorScheme.onSurface,
                        decoration: cancelled
                            ? TextDecoration.lineThrough
                            : null,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                if (cancelled)
                  Text(
                    'Отменено',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (details.isNotEmpty)
                  Text(details, style: Theme.of(context).textTheme.bodySmall),
                if (action != null)
                  Align(alignment: Alignment.centerLeft, child: action!),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class StatusNotice extends StatelessWidget {
  final String title;
  final String? message;
  final bool warning;
  const StatusNotice({
    super.key,
    required this.title,
    this.message,
    this.warning = false,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: DecoratedBox(
      decoration: signalPlate(
        context,
        warning
            ? Theme.of(context).colorScheme.errorContainer
            : Theme.of(context).colorScheme.primaryContainer,
        16,
        accent: warning ? Theme.of(context).colorScheme.error : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              warning ? Icons.info_outline : Icons.check_circle_outline,
              size: 20,
              color: warning
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  if (message != null)
                    Text(
                      message!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class FormDialogTitle extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? description;
  const FormDialogTitle({
    super.key,
    required this.title,
    required this.icon,
    this.description,
  });
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      DecoratedBox(
        decoration: signalPlate(
          context,
          Theme.of(context).colorScheme.primaryContainer,
          12,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(
            icon,
            size: 24,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            if (description != null)
              Text(description!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ],
  );
}

class FormSelect extends StatelessWidget {
  const FormSelect({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.showStandardLabel = true,
  });
  final String label, value;
  final bool showStandardLabel;
  final Map<String, String> items;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    if (signalOriginal(context)) {
      return SignalSelect<String>(
        label: label,
        value: value,
        items: items,
        onChanged: onChanged,
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: showStandardLabel ? label : null),
      items: [
        for (final e in items.entries)
          DropdownMenuItem(value: e.key, child: Text(e.value)),
      ],
      onChanged: onChanged == null
          ? null
          : (v) {
              if (v != null) onChanged!(v);
            },
    );
  }
}

Color signalMovementColor(BuildContext context, String movement) {
  final scheme = Theme.of(context).colorScheme;
  return switch (movement) {
    'expense' => scheme.primary,
    'income' || 'refund' || 'reimbursement' => scheme.secondary,
    _ => scheme.onSurface,
  };
}

class SignalRowMark extends StatelessWidget {
  const SignalRowMark({
    super.key,
    this.movement,
    this.cancelled = false,
    this.interactive = true,
  });
  final String? movement;
  final bool cancelled, interactive;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ink = cancelled
        ? colors.onSurfaceVariant
        : movement == null
        ? colors.primary
        : signalMovementColor(context, movement!);
    if (movement == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ColoredBox(
          color: interactive ? ink : colors.outline,
          child: const SizedBox(width: 4, height: 15),
        ),
      );
    }
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: ink),
          color: ink.withValues(alpha: .09),
        ),
        child: SizedBox.square(
          dimension: 30,
          child: Center(
            child: Icon(
              cancelled
                  ? Icons.close
                  : switch (movement) {
                      'expense' => Icons.remove,
                      'transfer' => Icons.swap_horiz,
                      'adjustment' => Icons.tune,
                      _ => Icons.add,
                    },
              size: 19,
              color: ink,
            ),
          ),
        ),
      ),
    );
  }
}

class MobileNavigation extends StatelessWidget {
  const MobileNavigation({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final int selected;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final modern =
        SignalScreen.maybeOf(context)?.style.mode == SignalMode.modern;
    return Material(
      color: colors.surface,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final page in mainPages)
              Expanded(
                child: Semantics(
                  selected: selected == page,
                  button: true,
                  child: InkWell(
                    onTap: () => onSelected(page),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          height: 3,
                          width: 42,
                          child: ColoredBox(
                            color: selected == page
                                ? colors.primary
                                : Colors.transparent,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Icon(
                          appDestinations[page].icon,
                          size: 23,
                          color: selected == page
                              ? colors.primary
                              : colors.onSurfaceVariant,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          appDestinations[page].label,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: selected == page
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            fontWeight: selected == page
                                ? FontWeight.w700
                                : FontWeight.w500,
                            letterSpacing: modern ? 0 : .35,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class MovementIcon extends StatelessWidget {
  const MovementIcon(this.type, {super.key, this.cancelled = false});
  final String type;
  final bool cancelled;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mono = SignalScreen.maybeOf(context)?.style.mode == SignalMode.mono;
    final ink = cancelled
        ? colors.onSurfaceVariant
        : signalMovementColor(context, type);
    final icon = switch (type) {
      'expense' => Icons.arrow_outward,
      'transfer' => Icons.swap_horiz,
      'adjustment' => Icons.tune,
      'refund' || 'reimbursement' => Icons.undo,
      _ => Icons.south_west,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: mono ? Colors.transparent : ink.withValues(alpha: .12),
        border: mono ? Border.all(color: colors.outlineVariant) : null,
        borderRadius: BorderRadius.circular(mono ? 3 : 20),
      ),
      child: SizedBox.square(
        dimension: 36,
        child: Icon(cancelled ? Icons.close : icon, size: 19, color: ink),
      ),
    );
  }
}
