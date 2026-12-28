part of 'main.dart';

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
                  PurchaseImpact(
                    budget: b,
                    today: now,
                    cost: money(amount.text),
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
  const PurchaseImpact({
    super.key,
    required this.budget,
    required this.today,
    required this.cost,
  });

  @override
  Widget build(BuildContext context) {
    final capacity = budget.spendingCapacity(today);
    final before = budget.allowance(today, capacity: capacity)!;
    final after = budget.allowance(today, capacity: capacity, cost: cost)!;
    return Text(
      'После покупки до дохода останется ${dashboardMoney(after.total)}. '
      'В день: ${dashboardMoney(before.daily)} → ${dashboardMoney(after.daily)}. '
      'Резервы сохранены.',
    );
  }
}
