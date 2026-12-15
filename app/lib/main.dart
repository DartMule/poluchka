import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'budget.dart';
import 'design_system.dart';
import 'kopi_mascot.dart';
import 'dashboard.dart';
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
  runApp(
    PoluchkaApp(repository: repo, initialError: error, reminders: reminders),
  );
}

class PoluchkaApp extends StatelessWidget {
  final Repository repository;
  final String? initialError;
  final Reminders? reminders;
  const PoluchkaApp({
    super.key,
    required this.repository,
    this.initialError,
    this.reminders,
  });
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Получка',
    debugShowCheckedModeBanner: false,
    theme: PoluchkaTheme.light,
    home: Home(
      repository: repository,
      initialError: initialError,
      reminders: reminders,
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
  @override
  void initState() {
    super.initState();
    status = widget.initialError;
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
    setState(() => syncing = true);
    try {
      await widget.repository.sync();
      if (mounted) setState(() => status = 'Синхронизировано');
    } catch (e) {
      if (mounted) {
        setState(
          () => status = 'Изменения сохранены на устройстве. ${e.toString()}',
        );
      }
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repository,
    builder: (context, _) {
      final repo = widget.repository;
      if (!repo.signedIn) return LoginPage(repository: repo, error: status);
      return Scaffold(
        appBar: AppBar(
          title: Text(
            selected == 0 ? 'Получка' : appDestinations[selected].label,
          ),
          leading: mainPages.contains(selected)
              ? null
              : IconButton(
                  tooltip: 'На главную',
                  onPressed: () => setState(() => selected = 0),
                  icon: const Icon(Icons.arrow_back),
                ),
          actions: [
            IconButton(
              key: const Key('sync-status'),
              tooltip: syncing ? 'Синхронизация' : status ?? 'Синхронизировать',
              onPressed: syncing ? null : () => sync(),
              icon: syncing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      status == 'Синхронизировано'
                          ? Icons.check_circle_outline
                          : Icons.sync,
                      size: 20,
                    ),
            ),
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
                        : 0,
                    onDestinationSelected: (i) =>
                        setState(() => selected = mainPages[i]),
                    destinations: [
                      for (final page in mainPages)
                        NavigationRailDestination(
                          icon: Icon(appDestinations[page].icon),
                          label: Text(appDestinations[page].label),
                        ),
                    ],
                  ),
                Expanded(
                  child: Column(
                    children: [
                      if (status != null && status != 'Синхронизировано')
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 8,
                          ),
                          child: Text(
                            status!,
                            key: const Key('sync-message'),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      Expanded(
                        child: BudgetPage(
                          repository: repo,
                          page: selected,
                          onNavigate: (page) => setState(() => selected = page),
                          reminders: widget.reminders,
                        ),
                      ),
                      if (!wide)
                        NavigationBar(
                          selectedIndex: mainPages.contains(selected)
                              ? mainPages.indexOf(selected)
                              : 0,
                          onDestinationSelected: (i) =>
                              setState(() => selected = mainPages[i]),
                          destinations: [
                            for (final page in mainPages)
                              NavigationDestination(
                                icon: Icon(appDestinations[page].icon),
                                label: appDestinations[page].label,
                              ),
                          ],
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
    setState(() => busy = true);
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

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(24),
          children: [
            const AppMark(),
            const SizedBox(height: 24),
            Text('Получка', style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 8),
            const Text(
              'Личный бюджет. Ваши данные доступны без интернета после первого входа.',
            ),
            const SizedBox(height: 28),
            TextField(
              key: const Key('server'),
              controller: server,
              enabled: !busy,
              decoration: const InputDecoration(labelText: 'Сервер'),
            ),
            const SizedBox(height: 16),
            const Text(
              'Откройте VPN-бота в Telegram и выберите «Получка». '
              'При первом входе владелец одобрит доступ. '
              'Вставьте одноразовый код из личного сообщения бота.',
            ),
            const SizedBox(height: 8),
            const SelectableText(
              'https://t.me/focused_villani_bot?start=poluchka',
            ),
            TextButton.icon(
              onPressed: () => Clipboard.setData(
                const ClipboardData(
                  text: 'https://t.me/focused_villani_bot?start=poluchka',
                ),
              ),
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Скопировать ссылку на бота'),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('code'),
              controller: code,
              enabled: !busy,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(labelText: 'Код из Telegram'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => submit(),
              child: const Text('Войти'),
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
            if (busy) const LinearProgressIndicator(),
            if (message ?? widget.error case final String text) Text(text),
          ],
        ),
      ),
    ),
  );
}

class BudgetPage extends StatefulWidget {
  final Repository repository;
  final int page;
  final ValueChanged<int>? onNavigate;
  final Reminders? reminders;
  const BudgetPage({
    super.key,
    required this.repository,
    required this.page,
    this.onNavigate,
    this.reminders,
  });
  @override
  State<BudgetPage> createState() => _BudgetPageState();
}

class _BudgetPageState extends State<BudgetPage> {
  String month = monthKey(DateTime.now());
  Repository get repo => widget.repository;
  Budget get b => repo.budget;
  String get today => dateKey(DateTime.now());
  Map<String, String> get accounts => {
    for (final a in b.records('account')) a.entity: a.data['name'] as String,
  };
  Map<String, String> get paymentGoals => {
    'none': 'Без цели — резерв целиком',
    for (final goal in b.records('goal'))
      goal.entity: goal.data['name'] as String,
  };
  String get lastAccount {
    final operations = b.records('operation');
    return operations.isNotEmpty
        ? operations.last.data['account'] as String
        : accounts.keys.firstOrNull ?? '';
  }

  Future<void> selectMonth() => edit(
    context,
    'Выбрать месяц',
    [FieldSpec('month', 'ГГГГ-ММ', value: month)],
    (v) async {
      parseDate('${v['month']}-01');
      setState(() => month = v['month']!);
    },
  );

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

  Future<void> account() => edit(
    context,
    'Новый счёт',
    const [
      FieldSpec('name', 'Название счёта'),
      FieldSpec(
        'opening',
        'Начальный остаток, ₽',
        value: '0',
        numeric: true,
        prominent: true,
      ),
      FieldSpec(
        'kind',
        'Тип счёта',
        value: 'account',
        choices: {'account': 'Денежный счёт', 'cash': 'Наличные'},
      ),
    ],
    (v) => repo.change((b) {
      b.account(v['name']!, money(v['opening']!), cash: v['kind'] == 'cash');
    }),
    icon: Icons.account_balance_wallet_outlined,
    description: 'Карта, накопительный счёт или наличные.',
  );
  Future<void> operation([Revision? op, String type = 'expense']) {
    final d = op?.data ?? <String, dynamic>{};
    type = d['type'] as String? ?? type;
    if (accounts.isEmpty) {
      return edit(
        context,
        'Сначала создайте счёт',
        const [],
        (_) => Future.error(
          const FormatException('Добавьте счёт в разделе «Счета»'),
        ),
      );
    }
    final selectedType = type;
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
    return edit(
      context,
      op == null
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
            numeric: true,
            prominent: true,
          ),
        FieldSpec(
          'category',
          'Категория',
          value: d['category'] as String? ?? '',
          suggestions: b
              .records('operation')
              .reversed
              .map((e) => e.data['category'] as String)
              .where((e) => e.isNotEmpty)
              .toSet()
              .take(8)
              .toList(),
        ),
        if (type != 'adjustment')
          FieldSpec(
            'account',
            'Счёт',
            value: d['account'] as String? ?? lastAccount,
            choices: accounts,
          ),
        if (type == 'transfer')
          FieldSpec(
            'to',
            'Счёт получения',
            value: d['to'] as String? ?? '',
            choices: accounts,
          ),
        if (type != 'adjustment')
          FieldSpec(
            'date',
            'Дата, ГГГГ-ММ-ДД',
            value: d['date'] as String? ?? today,
          ),
        FieldSpec('note', 'Заметка', value: d['note'] as String? ?? ''),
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
        if (type == 'income')
          FieldSpec(
            'expected',
            'Связать с ожидаемым доходом',
            value: d['expected'] as String? ?? 'none',
            choices: {
              'none': 'Без связи',
              for (final item in b.expectations)
                item.entity:
                    '${item.data['date']} · ${rub(item.data['amount'] as int)} · ${b.expectedStatus(item, DateTime.now())}',
            },
          ),
      ],
      (v) => repo.change((b) {
        if (op != null && selectedType == 'adjustment') {
          b.clarify(op.entity, v['category']!, note: v['note']);
        } else {
          b.operation(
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
        }
      }),
      icon: switch (type) {
        'expense' => Icons.shopping_bag_outlined,
        'income' => Icons.south_west,
        'transfer' => Icons.swap_horiz,
        _ => Icons.fact_check_outlined,
      },
      description: switch (type) {
        'expense' => 'Укажите сумму, категорию и счёт списания.',
        'income' => 'Запишите фактически полученные деньги.',
        'transfer' => 'Укажите сумму и счета перевода.',
        _ => 'Уточните категорию и пояснение к сверке.',
      },
    );
  }

  Future<void> plan() => edit(
    context,
    'Месячный план',
    [
      FieldSpec('month', 'Месяц, ГГГГ-ММ', value: month),
      FieldSpec(
        'total',
        'Общий бюджет, RUB',
        value: (b.monthPlan(month)?.data['total'] as int? ?? 0)
            .toStringAsFixedKopecks(),
        numeric: true,
      ),
      FieldSpec(
        'limits',
        'Лимиты: категория=рубли; категория=рубли',
        value: b
            .limits(month)
            .entries
            .map((e) => '${e.key}=${e.value.toStringAsFixedKopecks()}')
            .join('; '),
      ),
    ],
    (v) => repo.change((b) {
      final limits = <String, int>{};
      for (final item
          in v['limits']!.split(';').where((e) => e.trim().isNotEmpty)) {
        final pair = item.split('=');
        if (pair.length != 2) {
          throw const FormatException('Лимит: категория=рубли');
        }
        limits[pair[0].trim()] = money(pair[1]);
      }
      b.plan(v['month']!, money(v['total']!), limits);
    }),
  );
  Future<void> expected([Revision? item]) => edit(
    context,
    'Ожидаемый доход',
    [
      FieldSpec(
        'amount',
        'Сумма, RUB',
        value: item == null
            ? ''
            : (item.data['amount'] as int).toStringAsFixedKopecks(),
        numeric: true,
      ),
      FieldSpec(
        'date',
        'Дата, ГГГГ-ММ-ДД',
        value: item?.data['date'] as String? ?? today,
      ),
      FieldSpec(
        'income-confirmed',
        'Определённость поступления',
        value: item?.data['confirmed'] == false ? 'no' : 'yes',
        choices: const {
          'yes': 'Подтверждено для горизонта покупки',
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
  );
  Future<void> payment() => edit(
    context,
    'Обязательный платёж',
    [
      const FieldSpec('name', 'Название'),
      const FieldSpec('amount', 'Сумма, RUB', numeric: true),
      FieldSpec('date', 'Первая дата, ГГГГ-ММ-ДД', value: today),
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
  );
  Future<void> pay(Map<String, dynamic> item, {bool change = false}) => edit(
    context,
    change ? 'Изменить ожидаемый платёж' : 'Подтвердить фактическую оплату',
    [
      FieldSpec(
        'amount',
        'Фактическая сумма, RUB',
        value: (item['amount'] as int).toStringAsFixedKopecks(),
        numeric: true,
      ),
      FieldSpec(
        'date',
        'Дата, ГГГГ-ММ-ДД',
        value: change ? item['date'] as String : today,
      ),
      if (!change)
        FieldSpec('account', 'Счёт', value: lastAccount, choices: accounts),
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
      FieldSpec('amount', 'Целевая сумма, RUB', numeric: true),
      FieldSpec('deadline', 'Срок, ГГГГ-ММ-ДД (необязательно)'),
    ],
    (v) => repo.change((b) {
      b.goal(v['name']!, money(v['amount']!), deadline: v['deadline']);
    }),
  );
  Future<void> contribute(Revision goal) => edit(
    context,
    'Подтвердить пополнение «${goal.data['name']}»',
    [
      const FieldSpec(
        'amount',
        'Резерв из существующих денег, RUB',
        numeric: true,
      ),
      FieldSpec('date', 'Дата', value: today),
    ],
    (v) => repo.change(
      (b) => b.contribute(goal.entity, money(v['amount']!), v['date']!),
    ),
  );
  Future<void> reconcile(Revision account) => edit(
    context,
    'Сверить «${account.data['name']}»',
    [
      FieldSpec(
        'actual',
        'Фактический остаток, ₽',
        value: b.balance(account.entity).toStringAsFixedKopecks(),
        numeric: true,
        prominent: true,
      ),
      FieldSpec('date', 'Дата', value: today),
      const FieldSpec('note', 'Пояснение'),
    ],
    (v) => repo.change((b) {
      b.reconcile(
        account.entity,
        money(v['actual']!),
        v['date']!,
        note: v['note']!,
      );
    }),
    icon: Icons.fact_check_outlined,
    description: 'Укажите текущий остаток и дату сверки.',
  );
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
                      budget: b,
                      now: now,
                      month: month,
                      onMonth: (value) => setState(() => month = value),
                      onNavigate: openPage,
                      onOperation: operation,
                      onAccount: account,
                      onExpense: () => b.records('account').isEmpty
                          ? account()
                          : operation(),
                      operationLabels: operationLabels,
                    ),
                  ],
                ),
              ),
              if (!desktop)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => b.records('account').isEmpty
                              ? account()
                              : operation(),
                          icon: const Icon(Icons.add),
                          label: const Text('Записать расход'),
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
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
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
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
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
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: b.preferences['hour'] as int? ?? 20,
                              minute: b.preferences['minute'] as int? ?? 0,
                            ),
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
                    OutlinedButton.icon(
                      onPressed: export,
                      icon: const Icon(Icons.file_download_outlined, size: 18),
                      label: const Text('Выгрузить мои данные'),
                    ),
                  ],
                ),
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
        PageHeading(
          title: appDestinations[widget.page].title,
          subtitle: appDestinations[widget.page].subtitle,
        ),
        for (final issue in b.receiptProblems) Text(issue),
        if (widget.page == 6)
          AccountsView(
            budget: b,
            now: now,
            onAccount: account,
            onReconcile: reconcile,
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
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () => operation(null, 'income'),
                      icon: const Icon(Icons.south_west, size: 18),
                      label: const Text('Записать доход'),
                    ),
                    TextButton.icon(
                      onPressed: () => operation(null, 'transfer'),
                      icon: const Icon(Icons.swap_horiz, size: 18),
                      label: const Text('Перевести между счетами'),
                    ),
                    for (final type in receiptTypes)
                      TextButton.icon(
                        onPressed: () => operation(null, type),
                        icon: const Icon(Icons.undo, size: 18),
                        label: Text(
                          type == 'refund'
                              ? 'Записать возврат'
                              : 'Записать возмещение',
                        ),
                      ),
                  ],
                ),
                if (b
                    .records('operation')
                    .any((e) => (e.data['category'] as String).isNotEmpty)) ...[
                  const SectionHeading('Недавние категории'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final category
                          in b
                              .records('operation')
                              .reversed
                              .map((e) => e.data['category'] as String)
                              .where((e) => e.isNotEmpty)
                              .toSet()
                              .take(8))
                        Chip(label: Text(category)),
                    ],
                  ),
                ],
              ],
            ),
          ),
        if (widget.page == 3) PurchasePanel(repository: repo),
        if (widget.page == 4)
          ReviewView(
            budget: b,
            now: now,
            weekStart: weekStart,
            month: month,
            operations: weekOps.toList(),
            labels: operationLabels,
            companion: Companion(budget: b),
            onConfirm: () => repo.change((b) => b.confirmFresh(now)),
            onComplete: () => repo.change((b) => b.completeReview(now)),
            onPlan: plan,
            onOperation: operation,
          ),
      ],
    );
  }
}

class PurchasePanel extends StatefulWidget {
  final Repository repository;
  const PurchasePanel({super.key, required this.repository});
  @override
  State<PurchasePanel> createState() => _PurchasePanelState();
}

class _PurchasePanelState extends State<PurchasePanel> {
  final amount = TextEditingController(), category = TextEditingController();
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
    Purchase? result;
    if (checked) {
      try {
        result = b.purchase(money(amount.text), category.text, now);
      } catch (e) {
        error = e is FormatException ? e.message : e.toString();
      }
    }
    final r = result,
        need = r == null
            ? 0
            : money(amount.text) -
                  (b.limits(month).containsKey(category.text)
                      ? b.remaining(month, category.text)
                      : 0);
    return AdaptiveColumns(
      primary: Column(
        key: const Key('purchase-input'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          ContentSection(
            title: 'Что хотите купить?',
            icon: Icons.shopping_bag_outlined,
            children: [
              TextField(
                key: const Key('purchase-amount'),
                controller: amount,
                onChanged: resetResult,
                decoration: const InputDecoration(labelText: 'Сумма, ₽'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
              TextField(
                key: const Key('purchase-category'),
                controller: category,
                onChanged: resetResult,
                decoration: const InputDecoration(labelText: 'Категория'),
              ),
              FilledButton.icon(
                onPressed: () => setState(() {
                  error = null;
                  checked = true;
                }),
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Проверить покупку'),
              ),
              if (error != null)
                StatusNotice(
                  title: 'Проверьте ввод',
                  message: error,
                  warning: true,
                ),
              Text(
                'Проверка не записывает расход. Фактическую покупку можно внести в разделе «Счета».',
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
          ContentSection(
            title: 'Результат проверки',
            icon: Icons.fact_check_outlined,
            children: [
              if (r == null)
                StatusNotice(
                  title: error == null
                      ? 'Сначала укажите покупку'
                      : 'Исправьте данные покупки',
                  message:
                      'Оценка учитывает месячный план, резервы и расходы до дохода.',
                ),
              if (r != null) ...[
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
                if (need > 0 && b.limits(month).containsKey(category.text))
                  for (final source
                      in b
                          .limits(month)
                          .keys
                          .where(
                            (k) =>
                                k != category.text &&
                                b.remaining(month, k) >= need,
                          ))
                    OutlinedButton(
                      onPressed: () => edit(
                        context,
                        'Подтвердить перенос лимита',
                        [
                          FieldSpec(
                            'proposal',
                            'Перенос из «$source» в «${category.text}», RUB',
                            value: need.toStringAsFixedKopecks(),
                            numeric: true,
                          ),
                        ],
                        (v) => widget.repository.change(
                          (b) => b.reallocate(
                            month,
                            source,
                            category.text,
                            money(v['proposal']!),
                          ),
                        ),
                      ),
                      child: Text(
                        'Из «$source» ${dashboardMoney(need)}: ${dashboardMoney(b.limits(month)[source]! - need)} / ${dashboardMoney(b.limits(month)[category.text]! + need)}',
                      ),
                    ),
              ],
            ],
          ),
          if (r != null)
            ExpansionTile(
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

class Companion extends StatelessWidget {
  final Budget budget;
  const Companion({super.key, required this.budget});
  @override
  Widget build(BuildContext context) {
    final reviews = budget.records('review').length,
        goals = budget.records('contribution').length;
    final text = reviews + goals == 0
        ? 'Копи рядом. Можно начать с одного небольшого шага.'
        : 'Копи замечает ваш прогресс: обзоров $reviews, пополнений целей $goals. Спасибо за внимание к себе.';
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.accentSoft,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: KopiMascot(
                    progressCount: reviews + goals,
                    animationsEnabled:
                        budget.preferences['animations'] != false,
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
        '${d['name']} · начальный остаток ${rub(d['opening'] as int)}',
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
            : 'Подтверждено для горизонта покупки',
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
            backgroundColor: AppColors.border,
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
          ExpansionTile(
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
                'Защищённая сумма, RUB (0 — отключить)',
                value: b.bufferTarget.toStringAsFixedKopecks(),
                numeric: true,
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
