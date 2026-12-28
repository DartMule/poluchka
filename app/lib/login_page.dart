part of 'main.dart';

class LoginPage extends StatefulWidget {
  final Repository repository;
  final String? error;
  const LoginPage({super.key, required this.repository, this.error});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final server = TextEditingController(
    text: const String.fromEnvironment(
      'API_URL',
      defaultValue: kDebugMode
          ? 'http://127.0.0.1:8080'
          : 'https://poluchka.soyjanks.online',
    ),
  );
  final email = TextEditingController(
        text: localDebugLogin ? 'debug@poluchka.local' : '',
      ),
      code = TextEditingController();
  bool busy = false;
  String? message;
  @override
  void dispose() {
    server.dispose();
    email.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> submit({bool debug = false}) async {
    if (busy) return;
    if (!debug && code.text.trim().isEmpty) {
      setState(() => message = 'Вставьте код из Telegram');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await widget.repository.login(
        server.text.trim(),
        debug ? email.text.trim() : '',
        code.text.trim(),
        debug: debug,
        telegram: !debug,
      );
    } catch (e) {
      if (mounted) setState(() => message = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  static const bot = 'https://t.me/focused_villani_bot?start=poluchka';
  Future<void> openBot() async {
    try {
      if (await launchUrl(
        Uri.parse(bot),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } on PlatformException {
      // Ссылка остаётся доступна для ручного открытия.
    }
    if (!mounted) return;
    setState(
      () => message =
          'Скопируйте ссылку рядом с кнопкой и откройте её в браузере.',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              const Row(
                children: [
                  AppMark(),
                  Spacer(),
                  SignalFxButton(),
                  AppearanceButton(),
                ],
              ),
              const SizedBox(height: 16),
              if (signalOriginal(context))
                const SignalHeading(title: 'Получка')
              else
                Text(
                  'Получка',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    shadows: SignalGlow.text(context),
                  ),
                ),
              const Text('Личный бюджет с доступом офлайн после входа.'),
              const SizedBox(height: 24),
              SignalPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    const SignalLabel('01 / Получите код'),
                    const Text(
                      'Выберите «Получка» в боте. При первом входе дождитесь одобрения владельца.',
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: busy ? null : openBot,
                            child: const Text('Открыть Telegram'),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Скопировать ссылку на бота',
                          onPressed: () async {
                            await Clipboard.setData(
                              const ClipboardData(text: bot),
                            );
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Ссылка скопирована'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_outlined),
                        ),
                      ],
                    ),
                    const Divider(height: 1),
                    const SignalLabel('02 / Вставьте код'),
                    TextField(
                      key: const Key('code'),
                      controller: code,
                      enabled: !busy,
                      autocorrect: false,
                      enableSuggestions: false,
                      onSubmitted: (_) => submit(),
                      decoration: signalOriginal(context)
                          ? signalInput(
                              context,
                              hint: 'Код из Telegram',
                            ).copyWith(helperText: 'Действует 10 минут')
                          : const InputDecoration(
                              labelText: 'Код из Telegram',
                              helperText: 'Действует 10 минут',
                            ),
                    ),
                    if (message ?? widget.error case final String text)
                      Text(
                        text,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (signalOriginal(context))
                      SignalDialogAction(
                        'Войти',
                        primary: true,
                        onPressed: busy ? null : () => submit(),
                      )
                    else
                      SignalGlow(
                        child: FilledButton(
                          onPressed: busy ? null : () => submit(),
                          child: const Text('Войти'),
                        ),
                      ),
                    if (busy) const LinearProgressIndicator(),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              SignalDisclosure(
                title: const Text('Настройки сервера'),
                children: [
                  TextField(
                    key: const Key('server'),
                    controller: server,
                    enabled: !busy,
                    decoration: signalOriginal(context)
                        ? signalInput(context, hint: 'Адрес сервера')
                        : const InputDecoration(labelText: 'Сервер'),
                  ),
                ],
              ),
              if (localDebugLogin) ...[
                TextField(
                  key: const Key('email'),
                  controller: email,
                  enabled: !busy,
                  decoration: const InputDecoration(
                    labelText: 'Локальный debug-профиль',
                  ),
                ),
                OutlinedButton(
                  onPressed: busy ? null : () => submit(debug: true),
                  child: const Text('Войти без кода (debug)'),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
