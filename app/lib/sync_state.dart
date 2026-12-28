part of 'main.dart';

mixin _SyncState on State<Home>, WidgetsBindingObserver {
  bool syncing = false;
  String? status;
  Timer? timer;
  int failures = 0;
  DateTime? retryAt;
  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => sync(silent: true),
    );
    if (widget.repository.signedIn) unawaited(sync(silent: true));
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(sync(silent: true));
  }

  Future<void> sync({bool silent = false}) async {
    if (syncing || !widget.repository.signedIn) return;
    if (silent && retryAt?.isAfter(DateTime.now()) == true) return;
    final token = widget.repository.session?['token'];
    setState(() => syncing = true);
    try {
      await widget.repository.sync();
      if (!mounted || token != widget.repository.session?['token']) return;
      failures = 0;
      retryAt = null;
      status = null;
    } catch (e) {
      if (!mounted || token != widget.repository.session?['token']) return;
      retryAt = DateTime.now().add(Duration(seconds: 30 << failures));
      if (failures < 4) failures++;
      status = e is FormatException ? e.message : 'Нет связи с сервером';
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }
}
