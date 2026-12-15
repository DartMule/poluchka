import 'package:flutter/material.dart';

// Светлая основа, сиреневый акцент и спокойные нейтральные поверхности.
abstract final class AppColors {
  static const canvas = Color(0xFFFFFFFF);
  static const surface = Colors.white;
  static const ink = Color(0xFF17171C);
  static const muted = Color(0xFF70707D);
  static const accent = Color(0xFF7560D5);
  static const accentSoft = Color(0xFFEEE9FC);
  static const border = Color(0xFFEAEAF0);
  static const error = Color(0xFFAE3D32);
}

abstract final class AppSpace {
  static const small = 8.0;
  static const medium = 16.0;
  static const large = 24.0;
  static const page = 32.0;
  static const radius = 20.0;
}

abstract final class PoluchkaTheme {
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(seedColor: AppColors.accent).copyWith(
      primary: AppColors.accent,
      onPrimary: Colors.white,
      primaryContainer: AppColors.accentSoft,
      onPrimaryContainer: AppColors.ink,
      surface: AppColors.surface,
      onSurface: AppColors.ink,
      onSurfaceVariant: AppColors.muted,
      outline: AppColors.muted,
      outlineVariant: AppColors.border,
      error: AppColors.error,
      surfaceTint: Colors.transparent,
    );
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final text = base.textTheme
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink)
        .copyWith(
          headlineLarge: const TextStyle(
            color: AppColors.ink,
            fontSize: 36,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.2,
          ),
          headlineMedium: const TextStyle(
            color: AppColors.ink,
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
          ),
          titleLarge: const TextStyle(
            color: AppColors.ink,
            fontSize: 20,
            height: 1.3,
            fontWeight: FontWeight.w600,
          ),
          titleMedium: const TextStyle(
            color: AppColors.ink,
            fontSize: 16,
            height: 1.4,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: const TextStyle(
            color: AppColors.ink,
            fontSize: 16,
            height: 1.5,
          ),
          bodyMedium: const TextStyle(
            color: AppColors.ink,
            fontSize: 14,
            height: 1.5,
          ),
          bodySmall: const TextStyle(
            fontSize: 12,
            height: 1.5,
            color: AppColors.muted,
          ),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.canvas,
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.canvas,
        foregroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: AppSpace.large,
        titleTextStyle: text.titleLarge,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.accent, width: 2),
        ),
        labelStyle: const TextStyle(color: AppColors.muted),
        floatingLabelStyle: const TextStyle(color: AppColors.accent),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: shape,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          backgroundColor: AppColors.surface,
          side: const BorderSide(color: AppColors.border),
          shape: shape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: shape,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpace.radius),
          side: const BorderSide(color: AppColors.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.canvas,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
        actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      ),
      listTileTheme: ListTileThemeData(
        tileColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        iconColor: AppColors.accent,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall,
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        backgroundColor: AppColors.surface,
        collapsedBackgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        collapsedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        childrenPadding: EdgeInsets.all(16),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? AppColors.accent
                : AppColors.muted,
            size: 24,
          ),
        ),
        elevation: 0,
        height: 76,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected)
                ? AppColors.accent
                : AppColors.muted,
          ),
        ),
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: AppColors.canvas,
        indicatorColor: AppColors.accentSoft,
        selectedIconTheme: IconThemeData(color: AppColors.accent),
        selectedLabelTextStyle: TextStyle(
          color: AppColors.ink,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(color: AppColors.muted),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.accentSoft,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        labelStyle: text.bodySmall?.copyWith(color: AppColors.ink),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.border,
        space: 32,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.ink,
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
    );
  }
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
    title: 'Время для себя',
    subtitle: 'Небольшой обзор, чтобы двигаться дальше спокойно.',
  ),
  (
    icon: Icons.settings_outlined,
    label: 'Настройки',
    title: 'Как вам удобно',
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
  const AppMark({super.key});
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Padding(
        padding: EdgeInsets.all(16),
        child: Icon(
          Icons.account_balance_wallet_outlined,
          size: 32,
          color: AppColors.accent,
        ),
      ),
    ),
  );
}

class PageHeading extends StatelessWidget {
  final String title, subtitle;
  const PageHeading({super.key, required this.title, required this.subtitle});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineLarge),
        Text(
          subtitle,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
        ),
      ],
    ),
  );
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
  Widget build(BuildContext context) => Card(
    child: Padding(padding: const EdgeInsets.all(AppSpace.large), child: child),
  );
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
        Icon(icon, size: 32, color: AppColors.accent),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          message,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.muted),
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
      final columns = constraints.maxWidth >= 560 ? 2 : 1;
      final width =
          (constraints.maxWidth - AppSpace.small * (columns - 1)) / columns;
      return Wrap(
        spacing: AppSpace.small,
        runSpacing: AppSpace.small,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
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
      Row(
        children: [
          Icon(icon, size: 20, color: AppColors.accent),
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
  final bool emphasized;
  const MoneyMetric({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
  });
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: emphasized ? AppColors.accentSoft : const Color(0xFFF6F5F9),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontSize: 26,
              color: emphasized ? AppColors.accent : AppColors.ink,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    ),
  );
}

class DetailRow extends StatelessWidget {
  final IconData icon;
  final String title, value, details;
  final VoidCallback? onTap;
  final Widget? action;
  final bool cancelled;
  const DetailRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.details,
    this.onTap,
    this.action,
    this.cancelled = false,
  });
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(
                icon,
                color: cancelled ? AppColors.muted : AppColors.accent,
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
                        color: cancelled ? AppColors.muted : AppColors.ink,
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
      decoration: BoxDecoration(
        color: warning ? const Color(0xFFFBEDEA) : AppColors.accentSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              warning ? Icons.info_outline : Icons.check_circle_outline,
              size: 20,
              color: warning ? AppColors.error : AppColors.accent,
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
        decoration: BoxDecoration(
          color: AppColors.accentSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(icon, size: 24, color: AppColors.accent),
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
