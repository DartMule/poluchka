import 'package:flutter/material.dart';
import 'package:rive/rive.dart' as rive;
import 'kopi.dart';

/// Реакции Копи управляются прогрессом, а не суммой денег пользователя.
class KopiMascot extends StatelessWidget {
  final int progressCount;
  final bool animationsEnabled;

  const KopiMascot({
    super.key,
    required this.progressCount,
    required this.animationsEnabled,
  });

  @override
  Widget build(BuildContext context) {
    if (!animationsEnabled || MediaQuery.disableAnimationsOf(context)) {
      return KopiPortrait(celebrating: progressCount > 0);
    }
    return _AnimatedKopi(progressCount: progressCount);
  }
}

class _AnimatedKopi extends StatefulWidget {
  final int progressCount;
  const _AnimatedKopi({required this.progressCount});

  @override
  State<_AnimatedKopi> createState() => _AnimatedKopiState();
}

class _AnimatedKopiState extends State<_AnimatedKopi>
    with WidgetsBindingObserver {
  rive.File? _file;
  rive.RiveWidgetController? _controller;
  rive.ViewModelInstance? _viewModel;
  rive.ViewModelInstanceTrigger? _celebrate;
  late final int _initialCount;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    _initialCount = widget.progressCount;
    _resumed =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    rive.File? file;
    rive.RiveWidgetController? controller;
    rive.ViewModelInstance? viewModel;
    try {
      await rive.RiveNative.init();
      if (!mounted) return;
      file = await rive.File.asset(
        'assets/kopi.riv',
        riveFactory: rive.Factory.flutter,
      );
      if (file == null) {
        throw const FormatException('Не удалось загрузить Копи');
      }
      if (!mounted) {
        file.dispose();
        return;
      }
      controller = rive.RiveWidgetController(
        file,
        artboardSelector: rive.ArtboardSelector.byName('Kopi'),
        stateMachineSelector: rive.StateMachineSelector.byName(
          'KopiController',
        ),
      );
      viewModel = controller.dataBind(rive.DataBind.auto());
      final greet = viewModel.trigger('greet');
      final celebrate = viewModel.trigger('celebrate');
      if (greet == null || celebrate == null) {
        throw const FormatException('Отсутствуют реакции Копи');
      }
      setState(() {
        _file = file;
        _controller = controller;
        _viewModel = viewModel;
        _celebrate = celebrate;
      });
      _updateActive();
      // Старые записи не запускают повторное празднование при открытии экрана.
      (widget.progressCount > _initialCount ? celebrate : greet).trigger();
    } catch (error) {
      controller?.dispose();
      viewModel?.dispose();
      file?.dispose();
      debugPrint('Копи: используется статичный рисунок ($error)');
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedKopi oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progressCount > oldWidget.progressCount) _celebrate?.trigger();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateActive();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _updateActive();
  }

  void _updateActive() {
    final controller = _controller;
    final active = _resumed && TickerMode.valuesOf(context).enabled;
    if (controller != null && controller.active != active) {
      controller.active = active;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    _viewModel?.dispose();
    _file?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return controller == null
        ? KopiPortrait(celebrating: widget.progressCount > 0)
        : IgnorePointer(
            child: rive.RiveWidget(
              controller: controller,
              fit: rive.Fit.contain,
            ),
          );
  }
}
