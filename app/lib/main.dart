import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'budget.dart';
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

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final repo = Repository(await getApplicationSupportDirectory());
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
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff406657)),
      useMaterial3: true,
    ),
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
          title: const Text('Получка'),
          actions: [
            IconButton(
              tooltip: 'Синхронизировать',
              onPressed: syncing ? null : () => sync(),
              icon: const Icon(Icons.sync),
            ),
            IconButton(
              tooltip: 'Выйти',
              onPressed: () async {
                await repo.logout();
              },
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: Column(
          children: [
            if (syncing) const LinearProgressIndicator(),
            if (status != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(status!, key: const Key('sync-status')),
              ),
            Expanded(
              child: BudgetPage(
                repository: repo,
                page: selected,
                reminders: widget.reminders,
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: selected,
          onDestinationSelected: (i) => setState(() => selected = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.account_balance_wallet),
              label: 'Счета',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long),
              label: 'История',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month),
              label: 'Планы',
            ),
            NavigationDestination(
              icon: Icon(Icons.shopping_bag_outlined),
              label: 'Покупка',
            ),
            NavigationDestination(
              icon: Icon(Icons.favorite_outline),
              label: 'Обзор',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              label: 'Настройки',
            ),
          ],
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
      defaultValue: 'http://127.0.0.1:8080',
    ),
  );
  final email = TextEditingController(
        text: kDebugMode ? 'debug@poluchka.local' : '',
      ),
      code = TextEditingController();
  bool sent = false, busy = false;
  String? message;
  @override
  void dispose() {
    server.dispose();
    email.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> submit(bool verify, {bool debug = false}) async {
    setState(() => busy = true);
    try {
      if (verify) {
        await widget.repository.login(
          server.text.trim(),
          email.text.trim(),
          code.text.trim(),
          debug: debug,
        );
      } else {
        await widget.repository.requestCode(
          server.text.trim(),
          email.text.trim(),
        );
        if (mounted) {
          setState(() {
            sent = true;
            message = 'Код отправлен. Проверьте почту';
          });
        }
      }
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
            Text('Получка', style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 16),
            const Text(
              'Личный бюджет. Ваши данные доступны без интернета после первого входа.',
            ),
            TextField(
              key: const Key('server'),
              controller: server,
              enabled: !busy,
              decoration: const InputDecoration(labelText: 'Сервер'),
            ),
            TextField(
              key: const Key('email'),
              controller: email,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Почта'),
            ),
            FilledButton(
              onPressed: busy ? null : () => submit(false),
              child: const Text('Получить код'),
            ),
            if (kDebugMode)
              OutlinedButton(
                onPressed: busy ? null : () => submit(true, debug: true),
                child: const Text('Войти без кода (debug)'),
              ),
            if (sent) ...[
              TextField(
                key: const Key('code'),
                controller: code,
                enabled: !busy,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Код из письма'),
              ),
              FilledButton(
                onPressed: busy ? null : () => submit(true),
                child: const Text('Войти'),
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
  final Reminders? reminders;
  const BudgetPage({
    super.key,
    required this.repository,
    required this.page,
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

  Future<void> account() => edit(
    context,
    'Новый счёт',
    const [
      FieldSpec('name', 'Название'),
      FieldSpec('opening', 'Начальный остаток, RUB', value: '0', numeric: true),
      FieldSpec(
        'kind',
        'Тип',
        value: 'account',
        choices: {'account': 'Денежный счёт', 'cash': 'Наличные'},
      ),
    ],
    (v) => repo.change((b) {
      b.account(v['name']!, money(v['opening']!), cash: v['kind'] == 'cash');
    }),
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
          const FormatException('Добавьте счёт на вкладке «Счета»'),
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
          : 'Изменить операцию',
      [
        if (type != 'adjustment')
          FieldSpec(
            'amount',
            'Сумма, RUB',
            value: d['amount'] == null
                ? ''
                : (d['amount'] as int).abs().toStringAsFixedKopecks(),
            numeric: true,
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
        'Фактический остаток, RUB',
        value: b.balance(account.entity).toStringAsFixedKopecks(),
        numeric: true,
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
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          key: ValueKey(widget.page),
          padding: const EdgeInsets.all(20),
          children: [
            for (final issue in b.receiptProblems) Text(issue),
            if (widget.page == 0) ...[
              Text(
                'Всего ${rub(b.total)}',
                key: const Key('total'),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(
                'Резервы ${rub(b.reserved(now))} · свободно ${rub(b.total - b.reserved(now))}',
              ),
              BufferPanel(repository: repo),
              for (final a in b.records('account'))
                ListTile(
                  title: Text(a.data['name'] as String),
                  subtitle: Text(
                    a.data['cash'] == true ? 'Наличные' : 'Денежный счёт',
                  ),
                  trailing: Text(rub(b.balance(a.entity))),
                  onTap: () => reconcile(a),
                ),
              FilledButton(
                onPressed: account,
                child: const Text('Добавить счёт'),
              ),
              FilledButton(
                onPressed: () => operation(),
                child: const Text('Записать расход'),
              ),
              OutlinedButton(
                onPressed: () => operation(null, 'income'),
                child: const Text('Записать доход'),
              ),
              OutlinedButton(
                onPressed: () => operation(null, 'transfer'),
                child: const Text('Перевести между счетами'),
              ),
              for (final type in receiptTypes)
                OutlinedButton(
                  onPressed: () => operation(null, type),
                  child: Text(
                    type == 'refund'
                        ? 'Записать возврат'
                        : 'Записать возмещение',
                  ),
                ),
              const Text('Недавние категории'),
              Wrap(
                spacing: 8,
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
              if (b.total - b.reserved(now) < 0)
                const Text(
                  'В плане есть дефицит. Можно проверить остатки и изменить план.',
                ),
            ],
            if (widget.page == 1) ...[
              TextButton(
                onPressed: () => edit(
                  context,
                  'Выбрать месяц',
                  [FieldSpec('month', 'ГГГГ-ММ', value: month)],
                  (v) async {
                    parseDate('${v['month']}-01');
                    setState(() => month = v['month']!);
                  },
                ),
                child: Text('Месяц $month'),
              ),
              Text(
                'Расходы ${rub(b.expenses(month))} · Доходы ${rub(b.income(month))}',
              ),
              Text(
                'Возвраты ${rub(b.receiptTotal(month, 'refund'))} · Возмещения ${rub(b.receiptTotal(month, 'reimbursement'))}',
              ),
              for (final op in operations)
                ListTile(
                  title: Text(
                    '${op.data['cancelled'] == true ? 'Отменено · ' : ''}${operationLabels[op.data['type']] ?? 'Операция'} · ${rub(op.data['amount'] as int)} · ${op.data['category']}',
                  ),
                  subtitle: Text(
                    '${op.data['date']} · ${accounts[op.data['account']]}${op.data['to'] == null ? '' : ' → ${accounts[op.data['to']]}'}\n${op.data['note']}'
                    '${op.data['type'] == 'expense' ? '\nВозвращено/возмещено ${rub(b.credited(op.entity))}' : ''}'
                    '${(op.data['allocations'] as Map? ?? {}).entries.map((entry) => '\n${b.record(entry.key as String).data['date']} · ${b.record(entry.key as String).data['category']} · ${rub(entry.value as int)}').join()}',
                  ),
                  onTap:
                      op.data['type'] == 'adjustment' &&
                          (op.data['amount'] as int) >= 0
                      ? null
                      : () => operation(op),
                ),
              if (operations.isEmpty)
                const Text('В этом месяце операций пока нет'),
            ],
            if (widget.page == 2) ...[
              Text(
                'Месячный бюджет $month',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (b.monthPlan(month) != null) ...[
                Text(
                  'План ${rub(b.monthPlan(month)!.data['total'] as int)} · остаток ${rub(b.remaining(month))}',
                ),
                for (final limit in b.limits(month).entries)
                  Text(
                    '${limit.key}: ${rub(limit.value)}, остаток ${rub(b.remaining(month, limit.key))}',
                  ),
              ],
              FilledButton(
                onPressed: plan,
                child: const Text('Настроить месячный план'),
              ),
              const Divider(),
              const Text('Ожидаемые доходы — деньги ещё не поступили'),
              for (final item in b.expectations)
                ListTile(
                  title: Text(
                    '${item.data['date']} · ${rub(item.data['amount'] as int)}',
                  ),
                  subtitle: Text(
                    '${item.data['confirmed'] == false ? 'Предварительно · ' : ''}${b.expectedStatus(item, now)}${item.data['manual'] == true ? ' · ручная правка' : ''}\n'
                    'Получено ${rub(b.received(item.entity))} · '
                    '${b.expectedDifference(item.entity) < 0 ? 'переплата' : 'недополучено'} '
                    '${rub(b.expectedDifference(item.entity).abs())}'
                    '${b.receivedIncomes(item.entity).map((op) => '\n${op.data['date']} · ${rub(op.data['amount'] as int)} · ${accounts[op.data['account']]}').join()}',
                  ),
                  onTap: () => expected(item),
                  trailing: item.data['calculation'] == null
                      ? null
                      : TextButton(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => AlertDialog(
                              title: const Text('Основание расчёта'),
                              content: SingleChildScrollView(
                                child: Text(item.data['calculation'] as String),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Закрыть'),
                                ),
                              ],
                            ),
                          ),
                          child: const Text('Расчёт'),
                        ),
                ),
              OutlinedButton(
                onPressed: expected,
                child: const Text('Добавить ожидаемый доход'),
              ),
              const Divider(),
              const Text('Обязательные платежи'),
              for (final item in payments) ...[
                ListTile(
                  title: Text(
                    '${item['name']} · ${rub(item['amount'] as int)}',
                  ),
                  subtitle: Text(
                    '${item['date']} · '
                    '${item['yearly'] == true
                        ? 'Ежегодно'
                        : item['monthly'] == true
                        ? 'Ежемесячно'
                        : 'Один раз'}'
                    '${item['goal'] == null ? '' : '\nРезерв ${rub(item['funded'] as int)} · не хватает ${rub(item['missing'] as int)}\nРекомендация ${rub(item['recommended'] as int)} в месяц · ${b.record(item['goal'] as String).data['name']}'}',
                  ),
                  onTap: () => pay(item, change: true),
                  trailing: TextButton(
                    onPressed: () => pay(item),
                    child: const Text('Оплатить'),
                  ),
                ),
                if (item['goal'] != null)
                  TextButton(
                    onPressed: () =>
                        contribute(b.record(item['goal'] as String)),
                    child: const Text('Зарезервировать на платёж'),
                  ),
              ],
              OutlinedButton(
                onPressed: payment,
                child: const Text('Добавить платёж'),
              ),
              const Divider(),
              const Text('Цели накоплений'),
              for (final item in b.records('goal'))
                ListTile(
                  title: Text(
                    '${item.data['name']}: ${rub(b.saved(item.entity))} / ${rub(item.data['target'] as int)}',
                  ),
                  subtitle: Text(
                    item.data['deadline'] == null
                        ? 'Без срока'
                        : 'До ${item.data['deadline']}, рекомендация ${rub(b.recommended(item.entity, now))} в месяц',
                  ),
                  onTap: () => contribute(item),
                ),
              OutlinedButton(
                onPressed: goal,
                child: const Text('Добавить цель'),
              ),
              const Divider(),
              ExpansionTile(
                title: const Text('Настроить расчёт доходов'),
                children: [
                  IncomePanel(repository: repo),
                  EventExpensesPanel(repository: repo),
                  CashFlowPanel(budget: b),
                ],
              ),
            ],
            if (widget.page == 3) PurchasePanel(repository: repo),
            if (widget.page == 4) ...[
              Companion(budget: b),
              Text(
                'Обзор недели с ${dateKey(weekStart)}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final op in weekOps)
                ListTile(
                  title: Text(
                    '${op.data['category']} · ${rub(op.data['amount'] as int)}',
                  ),
                  subtitle: Text('${op.data['date']} · ${op.data['note']}'),
                  onTap: () => operation(op),
                ),
              Text(
                'Расходы месяца ${rub(b.expenses(month))}${b.monthPlan(month) == null ? ' · задайте месячный план' : ' · остаток ${rub(b.remaining(month))}'}',
              ),
              Text('Подтверждено: ${b.freshDate ?? 'пока нет'}'),
              OutlinedButton(
                onPressed: () => repo.change((b) => b.confirmFresh(now)),
                child: const Text('Всё внесено на сегодня'),
              ),
              OutlinedButton(
                onPressed: plan,
                child: const Text('Изменить план'),
              ),
              FilledButton(
                onPressed: () => repo.change((b) => b.completeReview(now)),
                child: const Text('Завершить обзор'),
              ),
              for (final review in b.records('review'))
                Text(
                  'Обзор ${review.data['week']} завершён ${review.data['completed']}',
                ),
            ],
            if (widget.page == 5) ...[
              SwitchListTile(
                title: const Text('Анимации'),
                value: b.preferences['animations'] != false,
                onChanged: (v) =>
                    repo.change((b) => b.settings({'animations': v})),
              ),
              FilledButton(
                onPressed: export,
                child: const Text('Выгрузить мои данные'),
              ),
              Text(
                'Последняя синхронизация: ${repo.syncedAt ?? 'ещё не было'}',
              ),
              if (widget.reminders != null) ...[
                for (final setting in {
                  'evening': 'Вечернее напоминание',
                  'weekly': 'Еженедельный обзор',
                  'payments': 'Напоминания о платежах',
                }.entries)
                  SwitchListTile(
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
              const Text('Конфликты изменений'),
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
          ],
        ),
      ),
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
        error = e.toString();
      }
    }
    final r = result,
        need = r == null
            ? 0
            : money(amount.text) -
                  (b.limits(month).containsKey(category.text)
                      ? b.remaining(month, category.text)
                      : 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Могу ли я потратить?',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        TextField(
          key: const Key('purchase-amount'),
          controller: amount,
          decoration: const InputDecoration(labelText: 'Сумма, RUB'),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        TextField(
          key: const Key('purchase-category'),
          controller: category,
          decoration: const InputDecoration(labelText: 'Категория'),
        ),
        FilledButton(
          onPressed: () => setState(() {
            error = null;
            checked = true;
          }),
          child: const Text('Проверить покупку'),
        ),
        if (error != null) Text(error!),
        if (r != null) ...[
          Text(
            r.available == null
                ? 'Недостаточно данных'
                : r.allowed
                ? 'В рамках текущего плана'
                : 'План требует внимания',
            key: const Key('purchase-result'),
          ),
          if (r.available != null)
            Text('Доступно по плану ${rub(r.available!)}'),
          Text(
            'Горизонт ${r.horizon} · актуальность ${b.freshDate ?? 'не подтверждена'}',
          ),
          if (!r.fresh) const Text('Проверьте, что все операции внесены'),
          for (final reason in r.reasons) Text(reason),
          if (need > 0 && b.limits(month).containsKey(category.text))
            for (final source
                in b
                    .limits(month)
                    .keys
                    .where(
                      (k) =>
                          k != category.text && b.remaining(month, k) >= need,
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
                  'Из «$source» ${rub(need)}: ${rub(b.limits(month)[source]! - need)} / ${rub(b.limits(month)[category.text]! + need)}',
                ),
              ),
          CashFlowPanel(budget: b, purchaseCost: money(amount.text)),
          const Text(
            'Проверка не записывает расход. Фактическую покупку можно внести на вкладке «Счета».',
          ),
        ],
      ],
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
        ? 'Соня рядом. Можно начать с одного небольшого шага.'
        : 'Соня замечает ваш прогресс: обзоров $reviews, пополнений целей $goals. Спасибо за внимание к себе.';
    return Semantics(
      label: text,
      child: Column(
        children: [
          AnimatedRotation(
            turns: reviews + goals > 0 ? 0.02 : 0,
            duration: budget.preferences['animations'] == false
                ? Duration.zero
                : const Duration(milliseconds: 500),
            child: const CustomPaint(
              size: Size(140, 120),
              painter: DormousePainter(),
            ),
          ),
          Text(text),
        ],
      ),
    );
  }
}

class DormousePainter extends CustomPainter {
  const DormousePainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xff98745b);
    canvas.drawOval(const Rect.fromLTWH(28, 35, 84, 74), paint);
    canvas.drawCircle(const Offset(37, 36), 17, paint);
    canvas.drawCircle(const Offset(103, 36), 17, paint);
    paint.color = const Color(0xffe9ccb0);
    canvas.drawOval(const Rect.fromLTWH(44, 63, 52, 38), paint);
    paint.color = const Color(0xff2d342e);
    paint.strokeWidth = 3;
    paint.style = PaintingStyle.stroke;
    canvas.drawArc(
      const Rect.fromLTWH(43, 49, 17, 12),
      3.14,
      3.14,
      false,
      paint,
    );
    canvas.drawArc(
      const Rect.fromLTWH(81, 49, 17, 12),
      3.14,
      3.14,
      false,
      paint,
    );
    canvas.drawArc(const Rect.fromLTWH(62, 75, 16, 10), 0, 3.14, false, paint);
    paint.style = PaintingStyle.fill;
    canvas.drawCircle(const Offset(70, 72), 3, paint);
  }

  @override
  bool shouldRepaint(covariant DormousePainter oldDelegate) => false;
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Финансовая подушка'),
        if (b.bufferTarget == 0)
          const Text('Защищённый минимум отключён')
        else ...[
          Text(
            'Защищено ${rub(b.bufferTarget)} · обеспечено ${rub(b.bufferFunded(now))} · не хватает ${rub(b.bufferMissing(now))}',
          ),
          if (b.bufferGoal != null)
            Text('Цель: ${b.record(b.bufferGoal!).data['name']}'),
          if (b.bufferOverlap)
            const Text('Разделите цель подушки и резервы платежей'),
          if (b.bufferMissing(now) > 0)
            Text(
              'Подушка использована или ещё не обеспечена. Для восстановления нужно ${rub(b.bufferMissing(now))}; можно пополнить счёт или пересмотреть план.',
            ),
          if (broken != null)
            Text(
              'По плану подушка уменьшится ${broken.date}: не хватает ${rub(broken.missing!)}',
            ),
          ExpansionTile(
            title: const Text('Прогноз подушки по дням'),
            children: [
              const Text(
                'До следующего дохода, максимум 30 дней. Ожидаемые деньги не зачисляются; учитываются планы, цели и неоплаченные платежи.',
              ),
              if (calendar.isEmpty)
                const Text(
                  'Доход ожидается сегодня. Показано текущее состояние подушки.',
                ),
              for (final day in calendar)
                ListTile(
                  title: Text(day.date),
                  subtitle: Text(
                    day.note ??
                        'Прогноз денег ${rub(day.balance!)} · нехватка подушки ${rub(day.missing!)}',
                  ),
                ),
            ],
          ),
        ],
        TextButton(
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
          child: const Text('Настроить подушку'),
        ),
      ],
    );
  }
}
