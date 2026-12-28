import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'plan_dialog.dart';
import 'appearance.dart';
import 'macos_update.dart';
import 'console_pickers.dart';
import 'limit_transfer_dialog.dart';
import 'budget.dart';
import 'money_input.dart';
import 'savings_dialog.dart';
import 'interest_panel.dart';
import 'design_system.dart';
import 'kopi_mascot.dart';
import 'dashboard.dart';
import 'statement_dialog.dart';
import 'review_insights.dart';
import 'quick_expenses.dart';
import 'budget_views.dart';
import 'repository.dart';
import 'reminders.dart';
import 'receipt_dialog.dart';
import 'entry_dialog.dart';
import 'income_panel.dart';
import 'cash_flow_panel.dart';
import 'event_expenses_panel.dart';
export 'entry_dialog.dart';
import 'package:share_plus/share_plus.dart';

const operationLabels = {
  'expense': 'Расход',
  'income': 'Доход',
  'transfer': 'Перевод',
  'adjustment': 'Сверка',
  'refund': 'Возврат',
  'reimbursement': 'Возмещение',
};

const localDebugLogin =
    kDebugMode && bool.fromEnvironment('ENABLE_DEBUG_LOGIN');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final directory = await getApplicationSupportDirectory();
  final repo = Repository(
    kDebugMode ? directory : Directory('${directory.path}/production'),
  );
  String? error;
  try {
    await repo.load();
  } catch (e) {
    error = e.toString();
  }
  final reminders = Reminders();
  try {
    await reminders.initialize();
    await reminders.update(repo);
    repo.addListener(() => unawaited(reminders.update(repo)));
  } catch (e) {
    error = 'Напоминания пока недоступны: $e';
  }
  final appearance = AppearanceStore(repo.directory);
  runApp(
    PoluchkaApp(
      repository: repo,
      store: appearance,
      initialStyle: await appearance.read(),
      initialError: error,
      reminders: reminders,
    ),
  );
}

class PoluchkaApp extends StatefulWidget {
  final AppearanceStore? store;
  final SignalStyle initialStyle;
  final Repository repository;
  final String? initialError;
  final Reminders? reminders;
  const PoluchkaApp({
    this.store,
    this.initialStyle = defaultStyle,
    super.key,
    required this.repository,
    this.initialError,
    this.reminders,
  });
  @override
  State<PoluchkaApp> createState() => _PoluchkaAppState();
}

class _PoluchkaAppState extends State<PoluchkaApp> {
  late SignalStyle style = widget.initialStyle;
  final messenger = GlobalKey<ScaffoldMessengerState>();

  Future<void> changeStyle(SignalStyle next) async {
    setState(() => style = next);
    try {
      await widget.store?.save(next);
    } on FileSystemException {
      messenger.currentState?.showSnackBar(
        const SnackBar(content: Text('Не удалось сохранить оформление')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Получка',
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('ru')],
    scaffoldMessengerKey: messenger,
    debugShowCheckedModeBanner: false,
    theme: style.mode.theme,
    themeAnimationDuration: Duration.zero,
    builder: (context, child) => SignalScreen(
      style: style,
      onChanged: changeStyle,
      child: SignalEffects(enabled: style.fx, child: child!),
    ),
    home: Home(
      repository: widget.repository,
      initialError: widget.initialError,
      reminders: widget.reminders,
    ),
  );
}

class Home extends StatefulWidget {
  final Repository repository;
  final String? initialError;
  final Reminders? reminders;
  const Home({
    super.key,
    required this.repository,
    this.initialError,
    this.reminders,
  });
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int selected = 0;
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repository,
    builder: (context, _) {
      final repo = widget.repository;
      if (!repo.signedIn) return LoginPage(repository: repo, error: widget.initialError);
      final problem = status != null;
      final pending = repo.hasPendingChanges;
      final icon = problem ? Icons.cloud_off_outlined : pending ? Icons.cloud_upload_outlined : Icons.check_circle_outline;
      final original =
          SignalScreen.maybeOf(context)?.style.mode == SignalMode.original;
      final accent = Theme.of(context).colorScheme.primary;
      return Scaffold(
        appBar: AppBar(
          title: Row(
            children: [
              if (selected == 0 &&
                  MediaQuery.sizeOf(context).width >= 375 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 18) ...[
                const AppMark(size: 28),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  selected == 0
                      ? 'Получка'
                      : !original && selected == 4
                      ? 'Итоги недели'
                      : appDestinations[selected].label,
                  style: original
                      ? TextStyle(
                          color: accent,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          shadows: SignalGlow.text(context),
                        )
                      : null,
                ),
              ),
            ],
          ),
          bottom: original
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(2),
                  child: SignalGlow(
                    child: ColoredBox(
                      color: accent,
                      child: const SizedBox(height: 2, width: double.infinity),
                    ),
                  ),
                )
              : null,
          leading: mainPages.contains(selected)
              ? null
              : IconButton(
                  tooltip: 'На главную',
                  onPressed: () => setState(() => selected = 0),
                  icon: const Icon(Icons.arrow_back),
                ),
          actions: [
            if (selected == 0 &&
                MediaQuery.sizeOf(context).width >= 350 &&
                MediaQuery.textScalerOf(context).scale(14) <= 18)
              const SignalFxButton(),
            const AppearanceButton(),
            IconButton(
              key: const Key('sync-status'),
              tooltip: syncing ? 'Синхронизация' : problem ? 'Повторить синхронизацию' : pending ? 'Сохранено на устройстве. Отправить изменения' : 'Синхронизировано',
              onPressed: syncing ? null : () => sync(),
              icon: syncing
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : original ? SignalKeyIcon(icon, active: !problem && !pending) : Icon(icon, size: 20),
            ),
            if (original)
              IconButton(
                tooltip: 'Профиль и настройки',
                icon: const SignalKeyIcon(Icons.menu),
                onPressed: () async {
                  final page = await showDialog<int>(
                    context: context,
                    builder: (ctx) => SignalDialog(
                      title: 'Меню',
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 8,
                        children: [
                          for (final option in const {
                            6: 'Счета',
                            3: 'Проверить покупку',
                            5: 'Настройки',
                          }.entries)
                            SignalDialogAction(
                              option.value,
                              primary: option.key == selected,
                              onPressed: () => Navigator.pop(ctx, option.key),
                            ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, -1),
                          child: const Text('Выйти из аккаунта'),
                        ),
                        SignalDialogAction(
                          'Закрыть',
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  );
                  if (!mounted || page == null) return;
                  if (page == -1) {
                    await repo.logout();
                  } else {
                    setState(() => selected = page);
                  }
                },
              )
            else
              PopupMenuButton<int>(
                tooltip: 'Профиль и настройки',
                icon: const Icon(Icons.account_circle_outlined),
                onSelected: (page) async {
                  if (page == -1) {
                    await repo.logout();
                  } else {
                    setState(() => selected = page);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 6, child: Text('Счета')),
                  PopupMenuItem(value: 3, child: Text('Проверить покупку')),
                  PopupMenuItem(value: 5, child: Text('Настройки')),
                  PopupMenuItem(value: -1, child: Text('Выйти')),
                ],
              ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 840;
            return Row(
              children: [
                if (wide)
                  NavigationRail(
                    extended: constraints.maxWidth >= 1100,
                    selectedIndex: mainPages.contains(selected)
                        ? mainPages.indexOf(selected)
                        : null,
                    onDestinationSelected: (i) =>
                        setState(() => selected = mainPages[i]),
                    destinations: [
                      for (final page in mainPages)
                        NavigationRailDestination(
                          icon: original
                              ? SignalChannel(
                                  number: mainPages.indexOf(page) + 1,
                                  selected: selected == page,
                                )
                              : Icon(appDestinations[page].icon),
                          label: Text(appDestinations[page].label),
                        ),
                    ],
                  ),
                Expanded(
                  child: Column(
                    children: [
                      if (problem)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 8,
                          ),
                          child: Text(
                            'Ошибка синхронизации. $status. Нажмите на облако, чтобы повторить.',
                            key: const Key('sync-message'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      Expanded(
                        child: MediaQuery.removePadding(
                          context: context,
                          removeBottom: !wide,
                          child: BudgetPage(
                            repository: repo,
                            page: selected,
                            showHeading:
                                original ||
                                selected == 3 ||
                                constraints.maxWidth >= 600,
                            onNavigate: (page) =>
                                setState(() => selected = page),
                            reminders: widget.reminders,
                          ),
                        ),
                      ),
                      if (!wide && original)
                        SignalNavigation(
                          labels: [
                            for (final page in mainPages)
                              appDestinations[page].label,
                          ],
                          selectedIndex: mainPages.indexOf(selected),
                          onSelected: (i) =>
                              setState(() => selected = mainPages[i]),
                        )
                      else if (!wide)
                        MobileNavigation(
                          selected: selected,
                          onSelected: (page) => setState(() => selected = page),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      );
    },
  );
}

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

class BudgetPage extends StatefulWidget {
  final Repository repository;
  final int page;
  final bool showHeading;
  final ValueChanged<int>? onNavigate;
  final Reminders? reminders;
  const BudgetPage({
    super.key,
    required this.repository,
    required this.page,
    this.showHeading = true,
    this.onNavigate,
    this.reminders,
  });
  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  String month = monthKey(DateTime.now());
  Revision? lastExpense;
  bool undoing = false;
  Repository get repo => widget.repository;
  Budget get b => repo.budget;
  String get today => dateKey(DateTime.now());
  Map<String, String> get accounts => {
    for (final a in b.records('account')) a.entity: a.accountLabel,
  };
  Map<String, String> get paymentGoals => {
    'none': 'Без цели — резерв целиком',
    for (final goal in b.records('goal'))
      goal.entity: goal.data['name'] as String,
  };
  Map<String, String> get spendingAccounts => {
    for (final a in b.everydayAccounts) a.entity: a.accountLabel,
  };
  String get lastAccount {
    final available = spendingAccounts;
    for (final op in b.records('operation').reversed) {
      final id = op.data['account'] as String;
      if (available.containsKey(id)) return id;
    }
    return available.keys.firstOrNull ?? accounts.keys.firstOrNull ?? '';
  }

  FieldSpec accountKind(AccountType current) => FieldSpec(
    'kind',
    'Тип счёта',
    value: current.name,
    choices: {for (final type in AccountType.values) type.name: type.label},
  );

  void selectMonth(String value) => setState(() => month = value);

  void openPage(int page) {
    if (widget.onNavigate != null) {
      widget.onNavigate!(page);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(appDestinations[page].label)),
            body: ListenableBuilder(
              listenable: repo,
              builder: (_, _) => BudgetPage(
                repository: repo,
                page: page,
                reminders: widget.reminders,
              ),
            ),
          ),
        ),
      );
    }
  }

  Future<void> setup() async {
    final current = monthKey(DateTime.now());
    final steps = <(String, Future<void> Function(), bool Function())>[
      ('Счёт для повседневных расходов', account, () => b.everydayAccounts.isNotEmpty),
      ('Следующее поступление', () => expected(), () => b.nextIncome(DateTime.now()) != null),
      ('Месячный план', () => editPlan(current), () => b.monthPlan(current) != null),
      ('Обязательный платёж', payment, () => b.records('payment').isNotEmpty),
    ];
    for (final (index, step) in steps.indexed) {
      if (!mounted || !repo.signedIn) return;
      if (step.$3()) continue;
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text('Шаг ${index + 1} из ${steps.length}'),
          content: Text(step.$1),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Завершить')),
            if (index > 0) TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Пропустить')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Заполнить')),
          ],
        ),
      );
      if (!mounted || proceed == null) return;
      if (proceed) {
        await step.$2();
        if (!mounted || !step.$3()) return;
      }
    }
  }

  Future<void> account() => edit(
    context,
    'Новый счёт',
    [
      accountKind(AccountType.account),
      FieldSpec('name', 'Название счёта'),
      FieldSpec(
        'opening',
        'Начальный остаток, ₽',
        value: '0',
        monetary: true,
        prominent: true,
      ),
      ...interestFields(b),
    ],
    (v) => repo.change((b) {
      final type = AccountType.values.byName(v['kind']!);
      final terms = readInterest(v, type);
      final id = b.account(v['name']!, money(v['opening']!), type: type);
      if (terms != null) b.setInterest(id, terms);
    }),
    icon: Icons.account_balance_wallet_outlined,
    description: 'Накопления и вклады не входят в доступный остаток.',
  );

  Future<void> undoExpense(Revision saved) async {
    if (undoing) return;
    setState(() => undoing = true);
    try {
      await repo.change((budget) {
        final versions = budget.heads[saved.entity];
        if (versions == null ||
            versions.length != 1 ||
            versions.single.id != saved.id) {
          throw const FormatException(
            'Расход изменился. Проверьте его в истории.',
          );
        }
        budget.cancelOperation(saved.entity);
      });
      if (mounted && lastExpense == saved) setState(() => lastExpense = null);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is FormatException
                ? error.message
                : 'Не удалось отменить расход. Попробуйте ещё раз.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => undoing = false);
    }
  }

  Future<void> operation([Revision? op, String type = 'expense']) =>
      enterOperation(op: op, type: type);

  Future<void> enterOperation({
    Revision? op,
    String type = 'expense',
    Revision? repeat,
    ({int amount, String category})? purchase,
    VoidCallback? onSaved,
  }) {
    final d =
        op?.data ??
        <String, dynamic>{
          if (purchase != null) ...{
            'amount': purchase.amount,
            'category': purchase.category,
          },
          if (repeat != null) ...{
            'category': repeat.data['category'],
            'amount': repeat.data['amount'],
            if (spendingAccounts.containsKey(repeat.data['account']))
              'account': repeat.data['account'],
          },
        };
    type = d['type'] as String? ?? type;
    if (accounts.isEmpty ||
        (op == null && type == 'expense' && spendingAccounts.isEmpty) ||
        (type == 'transfer' && accounts.length < 2)) {
      return account();
    }
    final selectedType = type;
    final quickExpense = op == null && type == 'expense';
    final compact = quickExpense || (op == null && type == 'income');
    final transfer = type == 'transfer';
    if (d['cancelled'] == true) {
      return edit(
        context,
        'Восстановить отменённую запись',
        const [],
        (_) =>
            repo.change((b) => b.cancelOperation(op!.entity, cancelled: false)),
      );
    }
    if (receiptTypes.contains(type)) {
      return showDialog<void>(
        context: context,
        builder: (_) =>
            ReceiptDialog(repository: repo, type: selectedType, operation: op),
      );
    }
    final now = DateTime.now();
    final dates = {
      dateKey(now): 'Сегодня',
      dateKey(DateTime(now.year, now.month, now.day - 1)): 'Вчера',
    };
    return edit(
      context,
      repeat != null
          ? 'Повторить расход'
          : op == null
          ? {
                  'expense': 'Расход',
                  'income': 'Доход',
                  'transfer': 'Перевод',
                }[type] ??
                'Операция'
          : type == 'adjustment'
          ? 'Уточнить сверку ${rub(d['amount'] as int)} от ${d['date']}'
          : {
                  'expense': 'Изменить расход',
                  'income': 'Изменить доход',
                  'transfer': 'Изменить перевод',
                }[type] ??
                'Изменить операцию',
      [
        if (type != 'adjustment')
          FieldSpec(
            'amount',
            'Сумма, ₽',
            value: d['amount'] == null
                ? ''
                : (d['amount'] as int).abs().toStringAsFixedKopecks(),
            monetary: true,
            prominent: true,
          ),
        if (!transfer)
          FieldSpec(
            'category',
            type == 'income' ? 'Источник дохода' : 'Категория',
            value: d['category'] as String? ?? '',
            suggestions: {
              for (final entry in b.records('operation').reversed)
                if (entry.data['type'] == type &&
                    (entry.data['category'] as String).isNotEmpty)
                  entry.data['category'] as String,
              if (type == 'expense') ...b.limits(monthKey(DateTime.now())).keys,
              if (quickExpense) ...['Продукты', 'Транспорт', 'Кафе'],
              if (type == 'income') ...['Зарплата', 'Премия', 'Подработка'],
            }.take(5).toList(),
          ),
        if (type != 'adjustment')
          FieldSpec(
            'account',
            transfer ? 'Откуда' : 'Счёт',
            detail:
                compact && !(type == 'income' && b.savingsAccounts.isNotEmpty),
            value: d['account'] as String? ?? lastAccount,
            choices: type != 'expense'
                ? accounts
                : {
                    ...spendingAccounts,
                    if (op != null)
                      d['account'] as String: accounts[d['account']]!,
                  },
          ),
        if (type == 'transfer')
          FieldSpec(
            'to',
            'Куда',
            value:
                d['to'] as String? ??
                (accounts.length == 2
                    ? accounts.keys.firstWhere((id) => id != lastAccount)
                    : ''),
            choices: accounts,
          ),
        if (transfer)
          FieldSpec(
            'category',
            'Категория',
            detail: true,
            value: d['category'] as String? ?? '',
          ),
        if (type != 'adjustment')
          FieldSpec(
            'date',
            'Дата',
            isDate: true,
            detail: compact || transfer,
            value: d['date'] as String? ?? dateKey(now),
            suggestions: dates.keys.toList(),
            suggestionLabels: dates,
          ),
        FieldSpec(
          'note',
          'Заметка',
          detail: compact || transfer,
          value: d['note'] as String? ?? '',
        ),
        if (op != null && type == 'expense')
          const FieldSpec(
            'state',
            'Состояние записи',
            value: 'active',
            choices: {
              'active': 'Сохранить запись',
              'cancelled': 'Отменить запись',
            },
          ),
        if (type == 'income' &&
            (b.expectations.isNotEmpty || d['expected'] != null))
          FieldSpec(
            'expected',
            'Ожидаемый доход',
            value: d['expected'] as String? ?? 'none',
            choices: {
              'none': 'Без связи',
              for (final item in b.expectations)
                item.entity:
                    '${item.data['date']} · ${rub(item.data['amount'] as int)} · ${b.expectedStatus(item, DateTime.now())}',
            },
          ),
      ],
      (v) async {
        Revision? candidate;
        await repo.change((b) {
          if (op != null && selectedType == 'adjustment') {
            b.clarify(op.entity, v['category']!, note: v['note']);
          } else {
            final id = b.operation(
              selectedType,
              v['account']!,
              money(v['amount']!),
              v['date']!,
              category: v['category']!,
              note: v['note']!,
              to: v['to'],
              id: op?.entity,
              payment: d['payment'] as String?,
              expected: v['expected'] == 'none' ? null : v['expected'],
              goal: d['goal'] as String?,
              cancelled: v['state'] == 'cancelled',
            );
            if (quickExpense) candidate = b.record(id);
          }
        });
        final saved = candidate;
        if (saved != null) onSaved?.call();
        if (mounted && saved != null && widget.page == 0) {
          setState(() {
            lastExpense = saved;
            month = monthKey(parseDate(saved.data['date'] as String));
          });
        }
      },
      icon: switch (type) {
        'expense' => Icons.shopping_bag_outlined,
        'income' => Icons.south_west,
        'transfer' => Icons.swap_horiz,
        _ => Icons.fact_check_outlined,
      },
      description: switch (type) {
        'expense' =>
          quickExpense ? null : 'Укажите сумму, категорию и счёт списания.',
        'income' => null,
        'transfer' =>
          b.savingsAccounts.isEmpty
              ? null
              : 'Перевод между своими счетами не меняет общий баланс, доходы и расходы.',
        _ => 'Уточните категорию и пояснение к сверке.',
      },
    );
  }

  Future<void> plan() => editPlan(month);
  Future<void> editPlan(String month) => showDialog<void>(
    context: context,
    builder: (_) => PlanDialog(month: month, repository: repo),
  );
  Future<void> expected([Revision? item]) => edit(
    context,
    'Ожидаемый доход',
    [
      FieldSpec(
        'amount',
        'Сумма, ₽',
        value: item == null
            ? ''
            : (item.data['amount'] as int).toStringAsFixedKopecks(),
        monetary: true,
      ),
      FieldSpec(
        'date',
        'Дата',
        isDate: true,
        value: item?.data['date'] as String? ?? today,
      ),
      FieldSpec(
        'income-confirmed',
        'Определённость поступления',
        value: item?.data['confirmed'] == false ? 'no' : 'yes',
        choices: const {
          'yes': 'Учитывать при покупках',
          'no': 'Предварительная оценка',
        },
      ),
      if (item?.data['manual'] == true)
        const FieldSpec(
          'income-reset',
          'Ручная правка расчётной выплаты',
          value: 'keep',
          choices: {
            'keep': 'Сохранить ручные значения',
            'reset': 'Вернуть значения из расчёта вместо полей формы',
          },
        ),
      if (item != null)
        FieldSpec(
          'state',
          'Ожидание остатка',
          value: item.data['closed'] == true ? 'closed' : 'open',
          choices: const {
            'open': 'Ждать остаток',
            'closed': 'Закрыть с текущим расхождением',
          },
        ),
    ],
    (v) => repo.change((b) {
      if (v['income-reset'] == 'reset') {
        b.resetIncomeOverride(item!.entity);
        return;
      }
      b.expected(
        money(v['amount']!),
        v['date']!,
        id: item?.entity,
        closed: item == null ? null : v['state'] == 'closed',
        confirmed: v['income-confirmed'] == 'yes',
      );
    }),
    icon: Icons.event_available_outlined,
  );
  Future<void> payment() => edit(
    context,
    'Обязательный платёж',
    [
      const FieldSpec('name', 'Название'),
      const FieldSpec('amount', 'Сумма, ₽', monetary: true),
      FieldSpec('date', 'Первая дата', isDate: true, value: today),
      const FieldSpec(
        'monthly',
        'Повторение',
        value: 'yes',
        choices: {'yes': 'Ежемесячно', 'yearly': 'Ежегодно', 'no': 'Один раз'},
      ),
      FieldSpec(
        'goal',
        'Копить через цель',
        value: 'none',
        choices: paymentGoals,
      ),
    ],
    (v) => repo.change((b) {
      b.payment(
        v['name']!,
        money(v['amount']!),
        v['date']!,
        monthly: v['monthly'] == 'yes',
        yearly: v['monthly'] == 'yearly',
        goal: v['goal'] == 'none' ? null : v['goal'],
      );
    }),
    icon: Icons.receipt_long_outlined,
  );
  Future<void> pay(Map<String, dynamic> item, {bool change = false}) =>
      !change && spendingAccounts.isEmpty
      ? account()
      : edit(
          context,
          change ? 'Изменить платёж' : 'Оплатить «${item['name']}»',
          [
            FieldSpec(
              'amount',
              change ? 'Ожидаемая сумма, ₽' : 'Оплачено, ₽',
              value: (item['amount'] as int).toStringAsFixedKopecks(),
              monetary: true,
            ),
            FieldSpec(
              'date',
              'Дата',
              isDate: true,
              value: change ? item['date'] as String : today,
            ),
            if (!change)
              FieldSpec(
                'account',
                'Счёт',
                value: lastAccount,
                choices: spendingAccounts,
              ),
            if (change)
              FieldSpec(
                'goal',
                'Копить через цель',
                value: item['goal'] as String? ?? 'none',
                choices: paymentGoals,
              ),
          ],
          (v) => repo.change((b) {
            if (change) {
              b.changePayment(
                item,
                money(v['amount']!),
                v['date']!,
                goal: v['goal'] == 'none' ? null : v['goal'],
                clearGoal: v['goal'] == 'none',
              );
            } else {
              b.pay(item, v['account']!, money(v['amount']!), v['date']!);
            }
          }),
        );
  Future<void> goal() => edit(
    context,
    'Новая цель',
    const [
      FieldSpec('name', 'Название'),
      FieldSpec('amount', 'Целевая сумма, ₽', monetary: true),
      FieldSpec('deadline', 'Срок (необязательно)', isDate: true),
    ],
    (v) => repo.change((b) {
      b.goal(v['name']!, money(v['amount']!), deadline: v['deadline']);
    }),
    icon: Icons.flag_outlined,
  );
  Future<void> contribute(Revision goal) => edit(
    context,
    'Пополнить «${goal.data['name']}»',
    [
      const FieldSpec('amount', 'Отложить, ₽', monetary: true),
      FieldSpec('date', 'Дата', isDate: true, value: today),
    ],
    (v) => repo.change(
      (b) => b.contribute(goal.entity, money(v['amount']!), v['date']!),
    ),
  );
  Future<void> reconcile(Revision account) {
    final balance = b.balance(account.entity);
    return edit(
      context,
      'Сверить «${account.data['name']}»',
      [
        accountKind(account.accountType),
        FieldSpec(
          'actual',
          'Фактический остаток, ₽',
          value: balance.toStringAsFixedKopecks(),
          monetary: true,
          prominent: true,
        ),
        FieldSpec('date', 'Дата', isDate: true, value: today),
        const FieldSpec('note', 'Пояснение'),
      ],
      (v) => repo.change((b) {
        final type = AccountType.values.byName(v['kind']!);
        final actual = money(v['actual']!);
        if (b.record(account.entity).id != account.id ||
            balance != b.balance(account.entity)) {
          throw const FormatException('Счёт изменился. Откройте его заново.');
        }
        if (type != account.accountType) {
          b.changeAccountType(account.entity, type);
          if (actual == b.balance(account.entity)) return;
        }
        b.reconcile(account.entity, actual, v['date']!, note: v['note']!);
      }),
      icon: Icons.fact_check_outlined,
      description: account.terms == null
          ? 'При смене типа история сохранится.'
          : 'Смена типа отключит расчёт процентов. История сохранится.',
    );
  }

  Future<void> export() async {
    try {
      final bytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert({
          ...b.export(repo.budgetId, repo.syncedAt),
          'hasPendingChanges': repo.hasPendingChanges,
        }),
      );
      final file = XFile.fromData(
        bytes,
        mimeType: 'application/json',
        name: 'poluchka-$today.json',
      );
      if (Platform.isIOS || Platform.isAndroid) {
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            files: [file],
            sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
          ),
        );
      } else {
        final location = await getSaveLocation(
          suggestedName: 'poluchka-$today.json',
        );
        if (location == null) return;
        await file.saveTo(location.path);
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Выгрузка сохранена')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(),
        payments = b.paymentPlan(
          now,
          b.nextIncome(DateTime.now()) ?? DateTime(now.year, now.month + 1, 0),
        );
    final operations =
        b
            .records('operation', includeCancelled: true)
            .where((o) => (o.data['date'] as String).startsWith(month))
            .toList()
          ..sort(
            (a, c) =>
                (c.data['date'] as String).compareTo(a.data['date'] as String),
          );
    final weekStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    final weekOps = b
        .records('operation')
        .where(
          (o) =>
              parseDate(
                o.data['date'] as String,
              ).isAfter(weekStart.subtract(const Duration(days: 1))) &&
              !parseDate(o.data['date'] as String).isAfter(now),
        );
    if (widget.page == 0) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final desktop =
              constraints.maxWidth - 2 * AppSpace.page >= dashboardBreakpoint;
          return Column(
            children: [
              Expanded(
                child: AppPage(
                  children: [
                    BudgetDashboard(
                      quickExpenses: QuickExpenses(repository: repo, onSaved: (saved) => setState(() {
                      lastExpense = saved;
                      month = monthKey(DateTime.now());
                    })),
                      budget: b,
                      now: now,
                      month: month,
                      onMonth: (value) => setState(() {
                        month = value;
                        lastExpense = null;
                      }),
                      onNavigate: openPage,
                      onOperation: operation,
                      onRepeat: (source) => enterOperation(repeat: source),
                      onAccount: account,
                      onSetup: setup,
                      onExpense: operation,
                      onIncome: () => operation(null, 'income'),
                      onPlan: () => editPlan(monthKey(now)),
                      onExpected: expected,
                      operationLabels: operationLabels,
                    ),
                  ],
                ),
              ),
              if (lastExpense case final saved?
                  when b.heads[saved.entity]?.singleOrNull?.id == saved.id)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: SignalFeedback(
                      message:
                          'Записан расход ${dashboardMoney(saved.data['amount'] as int)}',
                      action: 'Отменить',
                      onAction: undoing ? null : () => undoExpense(saved),
                      onDismiss: () => setState(() => lastExpense = null),
                    ),
                  ),
                ),
              if (!desktop && accounts.isNotEmpty)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: SizedBox(
                        width: double.infinity,
                        child: SignalGlow(
                          child: FilledButton.icon(
                            onPressed: operation,
                            icon: const Icon(Icons.add),
                            label: const Text('Записать расход'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }
    if (widget.page == 1 || widget.page == 2) {
      return AppPage(
        key: ValueKey(widget.page),
        children: [
          if (widget.showHeading)
            PageHeading(
              title: appDestinations[widget.page].title,
              subtitle: appDestinations[widget.page].subtitle,
            ),
          for (final issue in b.receiptProblems) Text(issue),
          if (widget.page == 1)
            HistoryView(
              budget: b,
              month: month,
              operations: operations,
              labels: operationLabels,
              onMonth: selectMonth,
              onOperation: operation,
            )
          else
            PlanView(
              budget: b,
              now: now,
              month: month,
              payments: payments,
              onMonth: selectMonth,
              onPlan: plan,
              onExpected: expected,
              onPayment: payment,
              onGoal: goal,
              onEditExpected: expected,
              onContribute: contribute,
              onPay: (item, change) => pay(item, change: change),
              incomeSettings: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 24,
                children: [
                  IncomePanel(repository: repo),
                  EventExpensesPanel(repository: repo),
                  CashFlowPanel(budget: b),
                ],
              ),
            ),
        ],
      );
    }
    if (widget.page == 5) {
      return AppPage(
        key: const ValueKey(5),
        children: [
          if (widget.showHeading)
            PageHeading(
              title: appDestinations[5].title,
              subtitle: appDestinations[5].subtitle,
            ),
          AdaptiveColumns(
            primary: Column(
              key: const Key('settings-preferences'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 28,
              children: [
                ContentSection(
                  title: 'Внешний вид',
                  icon: Icons.palette_outlined,
                  children: [
                    if (SignalScreen.maybeOf(context) case final screen?)
                      SignalControls(
                        value: screen.style,
                        onChanged: screen.onChanged,
                      ),
                    SignalSwitchTile(
                      title: const Text('Анимации'),
                      subtitle: const Text('Плавные движения персонажа'),
                      value: b.preferences['animations'] != false,
                      onChanged: (v) =>
                          repo.change((b) => b.settings({'animations': v})),
                    ),
                  ],
                ),
                ContentSection(
                  title: 'Напоминания',
                  icon: Icons.notifications_outlined,
                  children: [
                    if (widget.reminders == null)
                      Text(
                        'Напоминания недоступны в этом сеансе',
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    else ...[
                      for (final setting in {
                        'evening': 'Вечернее напоминание',
                        'weekly': 'Еженедельный обзор',
                        'payments': 'Напоминания о платежах',
                      }.entries)
                        SignalSwitchTile(
                          title: Text(setting.value),
                          value: b.preferences[setting.key] == true,
                          onChanged: (enabled) async {
                            final allowed =
                                !enabled ||
                                await widget.reminders!.requestPermission();
                            if (!context.mounted) return;
                            if (!allowed) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Уведомления отключены в системных настройках',
                                  ),
                                ),
                              );
                              return;
                            }
                            await repo.change(
                              (b) => b.settings({setting.key: enabled}),
                            );
                          },
                        ),
                      TextButton(
                        onPressed: () async {
                          final initial = TimeOfDay(
                            hour: b.preferences['hour'] ?? 20,
                            minute: b.preferences['minute'] ?? 0,
                          );
                          final picked = signalOriginal(context)
                              ? await showDialog<TimeOfDay>(
                                  context: context,
                                  builder: (_) =>
                                      ConsoleClock(initial: initial),
                                )
                              : await showTimePicker(
                                  context: context,
                                  initialTime: initial,
                                );
                          if (picked != null) {
                            await repo.change(
                              (b) => b.settings({
                                'hour': picked.hour,
                                'minute': picked.minute,
                              }),
                            );
                          }
                        },
                        child: Text(
                          'Время напоминаний: ${b.preferences['hour'] ?? 20}:${(b.preferences['minute'] as int? ?? 0).toString().padLeft(2, '0')}',
                        ),
                      ),
                      if (widget.reminders!.error != null)
                        Text('Планировщик: ${widget.reminders!.error}'),
                    ],
                  ],
                ),
              ],
            ),
            secondary: Column(
              key: const Key('settings-data'),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 28,
              children: [
                ContentSection(
                  title: 'Данные и синхронизация',
                  icon: Icons.cloud_done_outlined,
                  children: [
                    TextButton.icon(onPressed: setup, icon: const Icon(Icons.checklist), label: const Text('Настроить бюджет по шагам')),
                    DetailRow(
                      icon: Icons.sync,
                      title: 'Последняя синхронизация',
                      value: '',
                      details: syncLabel(repo.syncedAt),
                    ),
                    Text(
                      'Счетов: ${b.records('account').length} · операций: ${b.records('operation', includeCancelled: true).length}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (spendingAccounts.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final count = await showDialog<int>(context: context, builder: (_) => StatementDialog(repository: repo));
                          if (context.mounted && count != null) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Добавлено операций: $count')));
                          }
                        },
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Загрузить выписку CSV'),
                      ),
                    OutlinedButton.icon(
                      onPressed: export,
                      icon: const Icon(Icons.file_download_outlined, size: 18),
                      label: const Text('Выгрузить мои данные'),
                    ),
                  ],
                ),
                if (Platform.isMacOS) const MacUpdatePanel(),
                ContentSection(
                  title: 'Конфликты изменений',
                  icon: Icons.verified_outlined,
                  children: [
                    if (b.conflicts.isEmpty)
                      Text(
                        'Всё в порядке — конфликтов нет',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    for (final group in b.heads.values.where(
                      (v) => v.length > 1,
                    )) ...[
                      const Text('Выберите подходящую версию'),
                      for (final version in group)
                        ConflictOption(
                          version: version,
                          budget: b,
                          onChoose: () => repo.change(
                            (b) => b.resolve(version.entity, version.id),
                          ),
                        ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    }
    return AppPage(
      key: ValueKey(widget.page),
      children: [
        if (widget.showHeading)
          PageHeading(
            title: appDestinations[widget.page].title,
            subtitle: appDestinations[widget.page].subtitle,
          ),
        for (final issue in b.receiptProblems) Text(issue),
        if (widget.page == 6)
          AccountsView(
            repository: repo,
            now: now,
            onAccount: account,
            onReconcile: reconcile,
            onMove: (account, withdraw) => showDialog<void>(
              context: context,
              builder: (_) => SavingsDialog(
                repository: repo,
                savings: account,
                withdraw: withdraw,
                initialAccount: lastAccount,
              ),
            ),
            buffer: BufferPanel(repository: repo),
            operations: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => operation(),
                  icon: const Icon(Icons.add),
                  label: const Text('Записать расход'),
                ),

                ActionGrid(
                  children: [
                    for (final option in {
                      'income': 'Записать доход',
                      'transfer': 'Перевести между счетами',
                      for (final type in receiptTypes)
                        type: type == 'refund'
                            ? 'Записать возврат'
                            : 'Записать возмещение',
                    }.entries)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: signalOriginal(context)
                              ? const RoundedRectangleBorder()
                              : null,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 10,
                          ),
                        ),
                        onPressed: () => operation(null, option.key),
                        child: Text(option.value, textAlign: TextAlign.center),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (widget.page == 3)
          PurchasePanel(
            repository: repo,
            onRecord: (amount, category, onSaved) => enterOperation(
              purchase: (amount: amount, category: category),
              onSaved: onSaved,
            ),
          ),
        if (widget.page == 4)
          ReviewView(
            budget: b,
            now: now,
            weekStart: weekStart,
            month: monthKey(now),
            operations: weekOps.toList(),
            labels: operationLabels,
            companion: Companion(budget: b),
            onConfirm: () => repo.change((b) => b.confirmFresh(now)),
            onComplete: () => repo.change((b) => b.completeReview(now)),
            onPlan: () => editPlan(monthKey(now)),
            onOperation: operation,
          ),
      ],
    );
  }
}

class PurchasePanel extends StatefulWidget {
  final Repository repository;
  final void Function(int, String, VoidCallback) onRecord;
  const PurchasePanel({
    super.key,
    required this.repository,
    required this.onRecord,
  });
  @override
  State<PurchasePanel> createState() => _PurchasePanelState();
}

class _PurchasePanelState extends State<PurchasePanel> {
  final amount = TextEditingController(), category = TextEditingController();
  final resultKey = GlobalKey();
  bool checked = false;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    category.dispose();
    super.dispose();
  }

  void resetResult(String _) => setState(() {
    checked = false;
    error = null;
  });

  @override
  Widget build(BuildContext context) {
    final b = widget.repository.budget,
        now = DateTime.now(),
        month = monthKey(DateTime.now());
    final console = signalOriginal(context);
    final selectedCategory = category.text.trim();
    final categories = {
      ...b.limits(month).keys,
      for (final op in b.records('operation').reversed)
        if (op.data['type'] == 'expense' &&
            (op.data['category'] as String).isNotEmpty)
          op.data['category'] as String,
    }.take(4);
    Purchase? result;
    if (checked) {
      try {
        result = b.purchase(money(amount.text), selectedCategory, now);
      } catch (e) {
        error = e is FormatException ? e.message : e.toString();
      }
    }
    final r = result,
        need = r == null
            ? 0
            : money(amount.text) -
                  (b.limits(month).containsKey(selectedCategory)
                      ? b.remaining(month, selectedCategory)
                      : 0);
    return AdaptiveColumns(
      primary: Column(
        key: const Key('purchase-input'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              SignalField(
                label: 'Сумма, ₽',
                child: TextField(
                  key: const Key('purchase-amount'),
                  controller: amount,
                  onChanged: resetResult,
                  decoration: console
                      ? signalInput(context)
                      : const InputDecoration(labelText: 'Сумма, ₽'),
                  inputFormatters: const [MoneyInputFormatter()],
                  selectAllOnFocus: true,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
              SignalField(
                label: 'Категория',
                child: TextField(
                  key: const Key('purchase-category'),
                  controller: category,
                  onChanged: resetResult,
                  decoration: console
                      ? signalInput(context)
                      : const InputDecoration(labelText: 'Категория'),
                ),
              ),
              if (categories.isNotEmpty)
                if (console)
                  SignalOptions<String>(
                    items: {for (final name in categories) name: name},
                    value: selectedCategory,
                    onChanged: (name) {
                      category.text = selectedCategory == name ? '' : name;
                      resetResult(selectedCategory);
                      FocusScope.of(context).unfocus();
                    },
                  )
                else
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final name in categories)
                        ChoiceChip(
                          label: Text(name),
                          selected: selectedCategory == name,
                          onSelected: (selected) {
                            category.text = selected ? name : '';
                            resetResult(selectedCategory);
                            FocusScope.of(context).unfocus();
                          },
                        ),
                    ],
                  ),
              SignalGlow(
                child: FilledButton.icon(
                  style: console
                      ? FilledButton.styleFrom(
                          shape: const RoundedRectangleBorder(),
                        )
                      : null,
                  onPressed: () {
                    FocusScope.of(context).unfocus();
                    setState(() {
                      error = null;
                      checked = true;
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      final target = resultKey.currentContext;
                      if (target != null) {
                        Scrollable.ensureVisible(
                          target,
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          alignment: 0.15,
                        );
                      }
                    });
                  },
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Проверить покупку'),
                ),
              ),
              if (error != null)
                StatusNotice(
                  title: 'Проверьте ввод',
                  message: error,
                  warning: true,
                ),
              Text(
                'Проверка учитывает план и резервы. Деньги не списываются.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
      secondary: Column(
        key: const Key('purchase-assessment'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          if (r != null)
            ContentSection(
              key: resultKey,
              title: 'Результат проверки',
              icon: Icons.fact_check_outlined,
              children: [
                StatusNotice(
                  key: const Key('purchase-result'),
                  title: r.available == null
                      ? 'Недостаточно данных'
                      : r.allowed
                      ? 'В рамках текущего плана'
                      : 'План требует внимания',
                  warning: !r.allowed,
                ),
                if (r.available != null)
                  MoneyMetric(
                    label: 'Доступно по плану',
                    value: dashboardMoney(r.available!),
                    emphasized: true,
                  ),
                if (r.allowed && b.allowance(now) != null)
                  PurchaseImpact(budget: b, today: now, cost: money(amount.text)),
                if (r.horizon != null)
                  Text(
                    'До дохода ${budgetDate(r.horizon!)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                Text(
                  'Актуальность: ${b.freshDate == null ? 'не подтверждена' : budgetDate(b.freshDate!)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (!r.fresh) const Text('Проверьте, что все операции внесены'),
                for (final reason in r.reasons)
                  Text(reason, style: Theme.of(context).textTheme.bodyMedium),
                if (r.allowed && b.everydayAccounts.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () => widget.onRecord(
                      money(amount.text),
                      selectedCategory,
                      () {
                        if (!mounted) return;
                        amount.clear();
                        category.clear();
                        resetResult('');
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Расход записан')),
                        );
                      },
                    ),
                    icon: const Icon(Icons.add),
                    label: const Text('Записать расход'),
                  ),
                if (need > 0 && b.limits(month).containsKey(selectedCategory))
                  for (final source
                      in b
                          .limits(month)
                          .keys
                          .where(
                            (k) =>
                                k != selectedCategory &&
                                b.remaining(month, k) >= need,
                          ))
                    OutlinedButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => LimitTransferDialog(
                          repository: widget.repository,
                          month: month,
                          source: source,
                          destination: selectedCategory,
                          amount: need,
                        ),
                      ),
                      child: Text(
                        'Из «$source» ${dashboardMoney(need)}: ${dashboardMoney(b.limits(month)[source]! - need)} / ${dashboardMoney(b.limits(month)[selectedCategory]! + need)}',
                      ),
                    ),
              ],
            ),
          if (r != null)
            SignalDisclosure(
              title: const Text('Прогноз после покупки'),
              leading: const Icon(Icons.calendar_month_outlined, size: 20),
              children: [
                CashFlowPanel(budget: b, purchaseCost: money(amount.text)),
              ],
            ),
        ],
      ),
    );
  }
}

class PurchaseImpact extends StatelessWidget {
  final Budget budget;
  final DateTime today;
  final int cost;
  const PurchaseImpact({super.key, required this.budget, required this.today, required this.cost});

  @override
  Widget build(BuildContext context) {
    final capacity = budget.spendingCapacity(today);
    final before = budget.allowance(today, capacity: capacity)!;
    final after = budget.allowance(today, capacity: capacity, cost: cost)!;
    return Text('После покупки до дохода останется ${dashboardMoney(after.total)}. '
      'В день: ${dashboardMoney(before.daily)} → ${dashboardMoney(after.daily)}. '
      'Резервы сохранены.');
  }
}

class Companion extends StatelessWidget {
  final Budget budget;
  const Companion({super.key, required this.budget});
  @override
  Widget build(BuildContext context) {
    final reviews = budget.records('review').length,
        goals = budget.records('contribution').length;
    final insights = reviewInsights(budget, DateTime.now());
    final text = insights.isNotEmpty ? insights.join('\n\n') : reviews + goals == 0
        ? 'Копи рядом. Можно начать с одного небольшого шага.'
        : 'Копи замечает ваш прогресс: обзоров $reviews, пополнений целей $goals. Спасибо за внимание к себе.';
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(
              signalOriginal(context) ? 0 : 16,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: MonoArtwork(
                    child: KopiMascot(
                      progressCount: reviews + goals,
                      animationsEnabled:
                          budget.preferences['animations'] != false,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ConflictOption extends StatelessWidget {
  final Revision version;
  final Budget budget;
  final VoidCallback onChoose;
  const ConflictOption({
    super.key,
    required this.version,
    required this.budget,
    required this.onChoose,
  });
  @override
  Widget build(BuildContext context) {
    final d = version.data;
    final rule = version.kind == 'incomeRule' ? IncomeRule.fromJson(d) : null;
    final benefit = version.kind == 'incomeAbsence' && d['benefit'] is Map
        ? AbsenceBenefit.fromJson(d['benefit'] as Map)
        : null;
    final title = switch (version.kind) {
      'operation' =>
        '${operationLabels[d['type']] ?? 'Операция'} · ${rub(d['amount'] as int)} · ${d['category']}',
      'account' =>
        '${d['name']} · ${version.accountType.label} · начальный остаток ${rub(d['opening'] as int)}',
      'plan' => 'План ${d['month']} · ${rub(d['total'] as int)}',
      'payment' => '${d['name']} · ${rub(d['amount'] as int)}',
      'goal' => 'Цель «${d['name']}» · ${rub(d['target'] as int)}',
      'contribution' => 'Пополнение цели · ${rub(d['amount'] as int)}',
      'expected' => 'Ожидаемый доход · ${rub(d['amount'] as int)}',
      'freshness' => 'Данные проверены ${d['date']}',
      'review' => 'Обзор недели ${d['week']}',
      'settings' => 'Настройки напоминаний и анимации',
      'incomeSource' => 'Источник дохода «${d['name']}»',
      'eventLink' => 'Связь с событием · ${d['label']}',
      'incomeRule' =>
        'Правила ${incomeTargets[d['target']]} · ${budget.record(d['source'] as String).data['name']}',
      'incomeAbsence' =>
        '${absenceTypes[d['type']]} · ${budget.record(d['source'] as String).data['name']}',
      _ => 'Запись бюджета',
    };
    final details = <String>[
      if (version.terms case final t?) ...[
        '${t.rate.toStringAsFixedKopecks()}% годовых · ${t.start} — ${t.end ?? "без срока"}',
        '${t.payout.label}${t.payout == Payout.monthly ? " · день ${t.day}" : ""} · ${t.minimum ? "минимум за месяц" : "ежедневный остаток"}',
        t.target == null
            ? 'Капитализация'
            : 'Выплата на ${budget.record(t.target!).accountLabel}',
        '${t.topUp ? "С пополнением" : "Без пополнения"} · ${t.withdraw ? "со снятием" : "без снятия"}',
      ],
      if (d['date'] != null) 'Дата ${d['date']}',
      if (d['account'] != null)
        'Счёт ${budget.record(d['account'] as String).data['name']}',
      if (d['type'] == 'transfer' && d['to'] is String)
        'Получатель ${budget.record(d['to'] as String).data['name']}',
      if (d['note'] is String && (d['note'] as String).isNotEmpty)
        d['note'] as String,
      if (d['deadline'] != null) 'Срок ${d['deadline']}',
      if (version.kind == 'incomeSource')
        'Работа ${d['start'] ?? 'без даты начала'} — ${d['end'] ?? 'продолжается'}',
      if (version.kind == 'eventLink') ...[
        'Событие ${absenceTypes[budget.record(d['event'] as String).data['type']]} ${budget.record(d['event'] as String).data['start']} — ${budget.record(d['event'] as String).data['end']}',
        'Запись ${budget.record(d['record'] as String).data['name'] ?? budget.record(d['record'] as String).data['category'] ?? 'компенсация'} · ${budget.record(d['record'] as String).data['date']}',
      ],
      if (benefit != null) ...[
        '${benefit.paid ? 'Оплачивается' : 'Без оплаты'}; ручная сумма ${rub(benefit.amount)}, дневная база ${rub(benefit.daily)}, ${benefit.rate / 100}%, пределы ${rub(benefit.minimum)} — ${rub(benefit.maximum)}',
        'Выплата ${benefit.date}; ${benefit.confirmed ? 'подтверждена' : 'оценка'}; ${benefit.provisional ? 'окончание неизвестно' : 'окончание известно'}; исключены ${benefit.excluded.join(', ')}',
        for (final p in benefit.parts)
          'Часть ${p['date']} · ${p['amount'] == 0 ? 'остаток' : rub(p['amount'] as int)}',
      ],
      if (version.kind == 'incomeAbsence')
        '${d['start']} — ${d['end']}; ${d['cancelled'] == true ? 'период отменён' : 'учитывается'}',
      if (version.kind == 'expected') ...[
        d['confirmed'] == false
            ? 'Предварительная оценка'
            : 'Учитывать при покупках',
        if (d['closed'] == true) 'Ожидание закрыто',
        if (d['suppressed'] == true) 'Исключено из расчёта',
        if (d['manual'] == true) 'Ручная правка',
        if (d['calculation'] is String) d['calculation'] as String,
      ],
      if (rule != null) ...[
        'Включено: ${rule.enabled}; ставка ${rule.fraction / 100}%; деление месяца ${const {'period': 'с начала периода', 'calendar': 'календарные дни', 'working': 'рабочие дни'}[rule.proration]}',
        'База премии ${const {'fixed': 'фиксированная', 'start': 'зарплата на начало × месяцы', 'monthly': 'зарплата по месяцам'}[rule.bonusBasis]}, доля ${rule.bonusRate / 100}%, коэффициент ${rule.factor / 100}%; неполная занятость ${rule.prorateEmployment}, ${rule.employmentCalendar == 'calendar' ? 'календарные' : 'рабочие'} дни',
        'Правила с ${rule.from}; база ${rub(rule.amount)} ${rule.gross ? 'до удержаний' : 'на руки'}',
        'Удержания ${rule.deduction.toStringAsFixedKopecks()}%; округление ${incomeRoundings[rule.rounding]}',
        'Дни и доли выплат: ${rule.payments.entries.map((e) => '${e.key} — ${e.value.toStringAsFixedKopecks()}%').join('; ')}',
        'Выплата через ${rule.offset} мес. после последнего месяца периода; перенос: ${const {'none': 'без переноса', 'previous': 'назад на рабочий день', 'next': 'вперёд на рабочий день'}[rule.shift]}',
        'Рабочая неделя (1 — пн): ${rule.weekdays.join(',')}; нерабочие даты: ${rule.holidays.join(',')}; рабочие исключения: ${rule.workdays.join(',')}',
        rule.confirmed
            ? 'Поступление подтверждено'
            : 'Поступление предварительное',
        for (final effect in rule.effects.entries)
          '${absenceTypes[effect.key]}: ${incomeModes[effect.value.mode]}, ${effect.value.basis == 'gross' ? 'к исходной базе' : 'на руки'}, ${effect.value.calendar == 'working' ? 'рабочие' : 'календарные'} дни; доля ${effect.value.rate.toStringAsFixedKopecks()}%; ручная поправка ${rub(effect.value.amount)}',
      ],
      if (d['limits'] is Map)
        for (final e in (d['limits'] as Map).entries)
          '${e.key}: ${rub(e.value as int)}',
      if (version.kind == 'settings') ...[
        'Анимации: ${d['animations'] == false ? 'выключены' : 'включены'}',
        'Вечерние: ${d['evening'] == true ? 'включены' : 'выключены'}; обзоры: ${d['weekly'] == true ? 'включены' : 'выключены'}; платежи: ${d['payments'] == true ? 'включены' : 'выключены'}',
        'Время: ${d['hour'] ?? 20}:${(d['minute'] as int? ?? 0).toString().padLeft(2, '0')}',
      ],
    ];
    return ListTile(
      title: Text(title),
      subtitle: Text(details.join(' · ')),
      trailing: TextButton(onPressed: onChoose, child: const Text('Выбрать')),
    );
  }
}

class BufferPanel extends StatelessWidget {
  final Repository repository;
  const BufferPanel({super.key, required this.repository});
  @override
  Widget build(BuildContext context) {
    final b = repository.budget, now = DateTime.now();
    final calendar = b.bufferCalendar(now);
    final broken = calendar.where((day) => (day.missing ?? 0) > 0).firstOrNull;
    return ContentSection(
      title: 'Финансовая подушка',
      icon: Icons.shield_outlined,
      children: [
        if (b.bufferTarget == 0)
          const Text('Защищённый минимум отключён')
        else ...[
          MoneyMetric(
            label: 'Защищено',
            value: dashboardMoney(b.bufferTarget),
            emphasized: true,
          ),
          Text(
            'Обеспечено ${dashboardMoney(b.bufferFunded(now))} · не хватает ${dashboardMoney(b.bufferMissing(now))}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          LinearProgressIndicator(
            value: (b.bufferFunded(now) / b.bufferTarget).clamp(0, 1),
            minHeight: 5,
            borderRadius: BorderRadius.circular(4),
            backgroundColor: Theme.of(context).colorScheme.outlineVariant,
          ),
          if (b.bufferGoal != null)
            Text(
              'Цель: ${b.record(b.bufferGoal!).data['name']}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          if (b.bufferOverlap)
            const StatusNotice(
              title: 'Разделите цель подушки и резервы платежей',
              warning: true,
            ),
          if (b.bufferMissing(now) > 0)
            StatusNotice(
              title: 'Подушка пока не обеспечена',
              message:
                  'Для восстановления нужно ${dashboardMoney(b.bufferMissing(now))}. Можно пополнить счёт или пересмотреть план.',
              warning: true,
            ),
          if (broken != null)
            StatusNotice(
              title: 'Подушка уменьшится ${budgetDate(broken.date)}',
              message: 'Не хватает ${dashboardMoney(broken.missing!)}',
              warning: true,
            ),
          SignalDisclosure(
            title: const Text('Прогноз подушки по дням'),
            leading: const Icon(Icons.calendar_month_outlined, size: 20),
            children: [
              Text(
                'До следующего дохода, максимум 30 дней. Ожидаемые деньги не зачисляются; учитываются планы, цели и неоплаченные платежи.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (calendar.isEmpty)
                const Text(
                  'Доход ожидается сегодня. Показано текущее состояние подушки.',
                ),
              for (final day in calendar)
                DetailRow(
                  icon: Icons.shield_outlined,
                  title: budgetDate(day.date),
                  value: day.balance == null
                      ? 'Нет расчёта'
                      : dashboardMoney(day.balance!),
                  details:
                      day.note ??
                      'Нехватка подушки ${dashboardMoney(day.missing!)}',
                ),
            ],
          ),
        ],
        TextButton.icon(
          onPressed: () => edit(
            context,
            'Настроить подушку',
            [
              FieldSpec(
                'buffer-target',
                'Подушка, ₽ (0 — отключить)',
                value: b.bufferTarget.toStringAsFixedKopecks(),
                monetary: true,
              ),
              FieldSpec(
                'buffer-goal',
                'Связать с отдельной целью',
                value: b.bufferGoal ?? 'none',
                choices: {
                  'none': 'Без связи с целью',
                  for (final goal in b.records('goal'))
                    goal.entity: goal.data['name'] as String,
                },
              ),
            ],
            (v) => repository.change(
              (budget) => budget.configureBuffer(
                money(v['buffer-target']!),
                goal: v['buffer-goal'] == 'none' ? null : v['buffer-goal'],
              ),
            ),
          ),
          icon: const Icon(Icons.tune, size: 18),
          label: const Text('Настроить подушку'),
        ),
      ],
    );
  }
}
