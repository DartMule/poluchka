part of 'signal_ui.dart';

class SignalEffects extends StatelessWidget {
  const SignalEffects({super.key, required this.enabled, required this.child});
  final Widget child;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final mode =
        SignalScreen.maybeOf(context)?.style.mode ?? SignalMode.original;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        if (enabled)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: _ScreenTexture(mode)),
              ),
            ),
          ),
      ],
    );
  }
}

class _ScreenTexture extends CustomPainter {
  const _ScreenTexture(this.mode);
  final SignalMode mode;

  // Один маленький тайл на все экраны. Зерно не меняется при прокрутке.
  static final _grain = _createGrain();

  static ui.ImageShader _createGrain() {
    const side = 128;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final random = math.Random(47);
    for (final alpha in [4, 8, 12]) {
      final dots = Float32List(4096);
      for (var i = 0; i < dots.length; i++) {
        dots[i] = random.nextInt(side) + .5;
      }
      canvas.drawRawPoints(
        ui.PointMode.points,
        dots,
        Paint()
          ..color = Colors.white.withAlpha(alpha)
          ..strokeWidth = 1,
      );
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(side, side);
    picture.dispose();
    final shader = ui.ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.diagonal3Values(.5, .5, 1).storage,
      filterQuality: FilterQuality.none,
    );
    image.dispose();
    return shader;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final original = mode == SignalMode.original;
    if (original) {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.7, -.65),
            radius: 1.45,
            colors: [Color(0x09ff7512), Colors.transparent],
          ).createShader(bounds),
      );
    }
    canvas.drawRect(bounds, Paint()..shader = _grain);
    final line = Paint()
      ..color = Color(original ? 0x1c000000 : 0x12000000)
      ..strokeWidth = .8;
    for (double y = 1; y < size.height; y += 3) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = RadialGradient(
          radius: size.longestSide / size.shortestSide * .61,
          colors: [
            Colors.transparent,
            Color(original ? 0x36000000 : 0x28000000),
          ],
          stops: const [.46, 1],
        ).createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_ScreenTexture oldDelegate) => oldDelegate.mode != mode;
}

class SignalGlow extends StatelessWidget {
  const SignalGlow({super.key, required this.child});
  final Widget child;

  static bool active(BuildContext context) {
    final style = SignalScreen.maybeOf(context)?.style;
    return style?.mode == SignalMode.original && style!.fx;
  }

  static List<Shadow>? text(BuildContext context) {
    if (!active(context)) return null;
    final color = Theme.of(context).colorScheme.primary;
    return [
      Shadow(color: color.withValues(alpha: .70), blurRadius: 6),
      Shadow(color: color.withValues(alpha: .46), blurRadius: 18),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return DecoratedBox(
      decoration: BoxDecoration(
        boxShadow: active(context)
            ? [
                BoxShadow(color: color.withValues(alpha: .46), blurRadius: 9),
                BoxShadow(color: color.withValues(alpha: .22), blurRadius: 22),
              ]
            : null,
      ),
      child: child,
    );
  }
}

class SignalFxButton extends StatelessWidget {
  const SignalFxButton({super.key});
  @override
  Widget build(BuildContext context) {
    final screen = SignalScreen.maybeOf(context);
    if (screen == null) return const SizedBox.shrink();
    final on = screen.style.fx;
    final scheme = Theme.of(context).colorScheme;
    final color = on ? scheme.primary : scheme.onSurfaceVariant;
    return MergeSemantics(
      child: Semantics(
        toggled: on,
        child: TextButton(
          key: const Key('signal-fx'),
          style: TextButton.styleFrom(
            foregroundColor: color,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            minimumSize: const Size(48, 48),
          ),
          onPressed: () => screen.onChanged((mode: screen.style.mode, fx: !on)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: on ? color : scheme.outlineVariant),
              borderRadius: BorderRadius.circular(
                screen.style.mode == SignalMode.original ? 0 : 6,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'FX',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      shadows: SignalGlow.text(context),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    on ? Icons.circle : Icons.circle_outlined,
                    size: 8,
                    color: on ? scheme.secondary : color,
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
