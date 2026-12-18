import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

part 'effects.dart';
part 'console.dart';
part 'dialogs.dart';

enum SignalMode {
  original(
    'Original',
    0xff060405,
    0xff12090a,
    0xfff08724,
    0xfff4e8dc,
    0xff5ee39b,
    0xffff6954,
  ),
  modern(
    'Modern',
    0xff0d1017,
    0xff1a1f2b,
    0xfffacc45,
    0xfffafafa,
    0xff80dbc4,
    0xffff7979,
  ),
  mono(
    'Mono',
    0xff101010,
    0xff1e1e1e,
    0xfffafafa,
    0xffeeeeee,
    0xffcccccc,
    0xffffffff,
  );

  const SignalMode(
    this.label,
    this._canvas,
    this._surface,
    this._accent,
    this._ink,
    this._secondary,
    this._error,
  );
  final String label;
  final int _canvas, _surface, _accent, _ink, _secondary, _error;

  ColorScheme get colors {
    final surface = Color(_surface);
    final ink = Color(_ink);
    final accent = Color(_accent);
    Color mix(Color color, double opacity) =>
        Color.alphaBlend(color.withValues(alpha: opacity), surface);
    return ColorScheme.dark(
      primary: accent,
      onPrimary: Color(_canvas),
      secondary: Color(_secondary),
      onSecondary: Color(_canvas),
      tertiary: ink,
      onTertiary: Color(_canvas),
      primaryContainer: mix(accent, .14),
      onPrimaryContainer: ink,
      secondaryContainer: mix(Color(_secondary), .16),
      onSecondaryContainer: ink,
      error: Color(_error),
      onError: Color(_canvas),
      errorContainer: mix(Color(_error), .16),
      onErrorContainer: ink,
      surface: surface,
      onSurface: ink,
      onSurfaceVariant: mix(ink, this == original ? .72 : .79),
      surfaceContainer: surface,
      surfaceContainerLow: surface,
      surfaceContainerHigh: mix(ink, .06),
      surfaceContainerHighest: mix(ink, .1),
      outline: mix(ink, .55),
      outlineVariant: mix(
        this == original ? accent : ink,
        this == original ? .54 : .24,
      ),
      surfaceTint: Colors.transparent,
    );
  }

  ThemeData get theme {
    final scheme = colors;
    final radius = switch (this) {
      original => 0.0,
      modern => 14.0,
      mono => 3.0,
    };
    final base = ThemeData(useMaterial3: true, colorScheme: scheme);
    final console = this == original;
    final common = base.textTheme
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface)
        .copyWith(
          headlineLarge: TextStyle(
            color: scheme.onSurface,
            fontSize: 36,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.2,
          ),
          headlineMedium: TextStyle(
            color: scheme.onSurface,
            fontSize: 28,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
          ),
          titleLarge: TextStyle(
            color: scheme.onSurface,
            fontSize: 20,
            height: 1.3,
            fontWeight: FontWeight.w600,
          ),
          titleMedium: TextStyle(
            color: scheme.onSurface,
            fontSize: 16,
            height: 1.4,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: TextStyle(
            color: scheme.onSurface,
            fontSize: 16,
            height: 1.5,
          ),
          bodyMedium: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            height: 1.5,
          ),
          bodySmall: TextStyle(
            fontSize: console ? 12 : 13,
            height: console ? 1.5 : 1.4,
            color: scheme.onSurfaceVariant,
          ),
        )
        .apply(fontFamily: this == original ? 'monospace' : null);
    final text = console
        ? common.copyWith(
            headlineLarge: common.headlineLarge?.copyWith(
              fontFamily: _display,
              fontSize: 42,
              letterSpacing: 0.4,
              height: 1.28,
            ),
            headlineMedium: common.headlineMedium?.copyWith(
              fontFamily: _display,
              letterSpacing: 0.4,
            ),
            headlineSmall: common.headlineSmall?.copyWith(
              fontFamily: _display,
              letterSpacing: .5,
            ),
            titleLarge: common.titleLarge?.copyWith(
              fontFamily: _display,
              fontSize: 21,
              letterSpacing: .5,
            ),
            titleMedium: common.titleMedium?.copyWith(
              fontFamily: _display,
              fontSize: 17,
              letterSpacing: .5,
            ),
            labelLarge: common.labelLarge?.copyWith(
              fontFamily: _display,
              fontSize: 16,
              letterSpacing: .6,
            ),
            labelMedium: common.labelMedium?.copyWith(
              fontFamily: _display,
              fontSize: 14,
            ),
            labelSmall: common.labelSmall?.copyWith(
              fontFamily: _display,
              fontSize: 13,
              letterSpacing: .6,
            ),
          )
        : common.copyWith(
            titleLarge: common.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -.35,
            ),
            headlineLarge: common.headlineLarge?.copyWith(
              fontSize: 40,
              letterSpacing: -1.1,
            ),
            titleMedium: common.titleMedium?.copyWith(letterSpacing: -.2),
          );
    final shape = console
        ? const BeveledRectangleBorder(
            borderRadius: BorderRadius.only(
              topRight: Radius.circular(9),
              bottomLeft: Radius.circular(7),
            ),
          )
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));
    return base.copyWith(
      colorScheme: scheme,
      splashFactory: console ? NoSplash.splashFactory : base.splashFactory,
      popupMenuTheme: console
          ? PopupMenuThemeData(
              color: scheme.surface,
              shape: _ConsoleFrame(scheme.primary),
              textStyle: text.titleMedium,
            )
          : PopupMenuThemeData(
              color: scheme.surface,
              shape: shape,
              elevation: 6,
              textStyle: text.titleMedium,
            ),
      iconButtonTheme: console
          ? IconButtonThemeData(
              style: IconButton.styleFrom(
                shape: const RoundedRectangleBorder(),
                foregroundColor: scheme.primary,
              ),
            )
          : null,
      scaffoldBackgroundColor: Color(_canvas),
      textTheme: text,
      appBarTheme: AppBarTheme(
        backgroundColor: Color(_canvas),
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: console ? 24 : 16,
        titleTextStyle: text.titleLarge,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 18,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(radius)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radius),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        floatingLabelBehavior: console
            ? FloatingLabelBehavior.always
            : FloatingLabelBehavior.auto,
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        floatingLabelStyle: console
            ? text.titleMedium?.copyWith(color: scheme.primary)
            : TextStyle(color: scheme.primary),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundBuilder: console
              ? (_, states, child) => CustomPaint(
                  foregroundPainter: states.contains(WidgetState.disabled)
                      ? null
                      : const _ButtonMarks(),
                  child: child,
                )
              : null,
          minimumSize: const Size(48, 52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: shape,
          textStyle: TextStyle(
            fontFamily: console ? _display : null,
            fontSize: console ? 17 : 15,
            fontWeight: FontWeight.w700,
            letterSpacing: this == original ? 0.45 : 0,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          backgroundColor: scheme.surface,
          side: BorderSide(color: scheme.outlineVariant),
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
        color: scheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: console
            ? _ConsoleFrame(scheme.primary)
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  this == modern ? 20 : radius,
                ),
                side: this == modern
                    ? BorderSide.none
                    : BorderSide(color: scheme.outlineVariant),
              ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        shape: console
            ? _ConsoleFrame(scheme.primary)
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  this == modern ? 20 : radius,
                ),
                side: this == modern
                    ? BorderSide.none
                    : BorderSide(color: scheme.outlineVariant),
              ),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium,
        actionsPadding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      ),
      listTileTheme: ListTileThemeData(
        tileColor: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        iconColor: scheme.primary,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall,
      ),
      expansionTileTheme: ExpansionTileThemeData(
        backgroundColor: scheme.surface,
        collapsedBackgroundColor: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
        collapsedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(radius)),
        ),
        childrenPadding: const EdgeInsets.all(16),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surface,
        indicatorColor: console ? scheme.primaryContainer : Colors.transparent,
        indicatorShape: console ? shape : null,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
            size: 24,
          ),
        ),
        elevation: 0,
        height: 66,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected)
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Color(_canvas),
        indicatorColor: scheme.primaryContainer,
        indicatorShape: console ? shape : null,
        selectedIconTheme: IconThemeData(color: scheme.primary),
        selectedLabelTextStyle: TextStyle(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: console
            ? scheme.primaryContainer
            : scheme.surfaceContainerHigh,
        selectedColor: console ? null : scheme.primaryContainer,
        side: console
            ? BorderSide(color: scheme.outlineVariant)
            : WidgetStateBorderSide.resolveWith(
                (states) => BorderSide(
                  color: states.contains(WidgetState.selected)
                      ? scheme.primary
                      : scheme.outlineVariant,
                ),
              ),
        shape: console
            ? shape
            : RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
              ),
        labelStyle: (console ? text.labelMedium : text.labelLarge)?.copyWith(
          color: scheme.onSurface,
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        space: 32,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: scheme.onSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: Color(_canvas)),
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
    );
  }
}

typedef SignalStyle = ({SignalMode mode, bool fx});

class SignalControls extends StatelessWidget {
  const SignalControls({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final SignalStyle value;
  final ValueChanged<SignalStyle> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (signalOriginal(context))
        SignalOptions<SignalMode>(
          items: {for (final mode in SignalMode.values) mode: mode.label},
          value: value.mode,
          onChanged: (mode) => onChanged((mode: mode, fx: value.fx)),
        )
      else
        for (final mode in SignalMode.values)
          ChoiceChip(
            showCheckmark: false,
            selectedColor: Theme.of(context).colorScheme.primary,
            labelStyle: TextStyle(
              color: value.mode == mode
                  ? Theme.of(context).colorScheme.onPrimary
                  : Theme.of(context).colorScheme.onSurface,
            ),
            label: Text(mode.label),
            selected: value.mode == mode,
            onSelected: (_) => onChanged((mode: mode, fx: value.fx)),
          ),
      SignalSwitchTile(
        title: const Text('Эффекты FX'),
        value: value.fx,
        onChanged: (fx) => onChanged((mode: value.mode, fx: fx)),
      ),
    ],
  );
}

class SignalScreen extends InheritedWidget {
  const SignalScreen({
    super.key,
    required this.style,
    required this.onChanged,
    required super.child,
  });
  final SignalStyle style;
  final ValueChanged<SignalStyle> onChanged;
  static SignalScreen? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SignalScreen>();
  @override
  bool updateShouldNotify(SignalScreen oldWidget) =>
      oldWidget.style != style || oldWidget.onChanged != onChanged;
}

class SignalPanel extends StatelessWidget {
  const SignalPanel({
    super.key,
    required this.child,
    this.padding = 16,
    this.highlight = false,
  });
  final bool highlight;
  final Widget child;
  final double padding;
  @override
  Widget build(BuildContext context) {
    final style = SignalScreen.maybeOf(context)?.style;
    final accent = Theme.of(context).colorScheme.primary;
    final original = style?.mode == SignalMode.original;
    if (highlight && style?.mode == SignalMode.modern) {
      final scheme = Theme.of(context).colorScheme;
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primaryContainer, scheme.surface],
            stops: const [0, 0.86],
          ),
          border: Border.all(color: accent.withValues(alpha: .24)),
        ),
        child: Padding(padding: EdgeInsets.all(padding), child: child),
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: original && style!.fx
            ? [BoxShadow(color: accent.withValues(alpha: .15), blurRadius: 14)]
            : null,
      ),
      child: Card(
        child: Padding(padding: EdgeInsets.all(padding), child: child),
      ),
    );
  }
}

class SignalLabel extends StatelessWidget {
  const SignalLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 14,
          height: 3,
          child: ColoredBox(color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text.toUpperCase(),
            style: theme.textTheme.labelMedium?.copyWith(
              shadows: SignalGlow.text(context),
              letterSpacing: 1.6,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      ],
    );
  }
}

class SignalReadout extends StatelessWidget {
  const SignalReadout({
    super.key,
    required this.label,
    required this.value,
    this.valueKey,
  });
  final String label, value;
  final Key? valueKey;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = SignalScreen.maybeOf(context)?.style;
    final original = style?.mode == SignalMode.original;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  letterSpacing: original ? 1.1 : .1,
                  fontSize: original ? null : 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (original)
              CustomPaint(
                size: const Size(52, 12),
                painter: _Hatching(theme.colorScheme.primary),
              ),
          ],
        ),
        Text(
          value,
          key: valueKey,
          style: theme.textTheme.headlineLarge?.copyWith(
            color: theme.colorScheme.primary,
            fontFeatures: const [FontFeature.tabularFigures()],
            shadows: SignalGlow.text(context),
            fontSize: original ? 46 : null,
          ),
        ),
      ],
    );
  }
}

class _Hatching extends CustomPainter {
  const _Hatching(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4;
    for (double x = 2; x < size.width - 9; x += 8) {
      canvas.drawLine(Offset(x, size.height - 1), Offset(x + 7, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_Hatching oldDelegate) => color != oldDelegate.color;
}

class SignalMeter extends StatelessWidget {
  const SignalMeter({
    super.key,
    required this.value,
    required this.label,
    this.color,
  });
  final double value;
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = value.clamp(0.0, 1.0);
    final segmented =
        SignalScreen.maybeOf(context)?.style.mode == SignalMode.original;
    return Semantics(
      label: label,
      value: '${(progress * 100).round()}%',
      child: SizedBox(
        height: segmented ? 9 : 6,
        width: double.infinity,
        child: CustomPaint(
          painter: _MeterPainter(
            progress,
            color ?? scheme.primary,
            scheme.outlineVariant,
            segmented,
          ),
        ),
      ),
    );
  }
}

class _MeterPainter extends CustomPainter {
  const _MeterPainter(this.progress, this.fill, this.track, this.segmented);
  final double progress;
  final Color fill, track;
  final bool segmented;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    final count = segmented ? (size.width / 9).ceil().clamp(1, 64) : 1;
    final gap = count > 1 ? 2.0 : 0.0;
    final width = (size.width + gap) / count;
    for (var i = 0; i < count; i++) {
      final rect = Rect.fromLTWH(i * width, 0, width - gap, size.height);
      canvas.drawRect(rect, paint..color = track);
      final fraction = (progress * count - i).clamp(0.0, 1.0);
      if (fraction > 0)
        canvas.drawRect(
          Rect.fromLTWH(rect.left, 0, rect.width * fraction, size.height),
          paint..color = fill,
        );
    }
  }

  @override
  bool shouldRepaint(_MeterPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      fill != oldDelegate.fill ||
      track != oldDelegate.track ||
      segmented != oldDelegate.segmented;
}

class SignalFeedback extends StatelessWidget {
  const SignalFeedback({
    super.key,
    required this.message,
    required this.action,
    required this.onAction,
    required this.onDismiss,
  });

  final String message;
  final String action;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        border: Border(
          left: BorderSide(color: theme.colorScheme.secondary, width: 3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: Row(
          children: [
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(message, style: theme.textTheme.bodyMedium),
                  ),
                  TextButton(onPressed: onAction, child: Text(action)),
                ],
              ),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
              onPressed: onDismiss,
              icon: const Icon(Icons.close, size: 18),
            ),
          ],
        ),
      ),
    );
  }
}
