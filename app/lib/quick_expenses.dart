import 'package:flutter/material.dart';
import 'budget.dart';
import 'dashboard.dart';
import 'repository.dart';

class QuickExpenses extends StatefulWidget {
  final Repository repository;
  final ValueChanged<Revision> onSaved;
  const QuickExpenses({
    super.key,
    required this.repository,
    required this.onSaved,
  });

  @override
  State<QuickExpenses> createState() => _QuickExpensesState();
}

class _QuickExpensesState extends State<QuickExpenses> {
  bool busy = false;
  Repository get repo => widget.repository;

  Future<void> save(Revision source) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      late Revision saved;
      await repo.change((b) {
        if (b.heads[source.entity]?.singleOrNull?.id != source.id) {
          throw const FormatException('Запись изменилась');
        }
        final d = source.data;
        saved = b.record(
          b.operation(
            'expense',
            d['account'] as String,
            d['amount'] as int,
            dateKey(DateTime.now()),
            category: d['category'] as String,
            note: d['note'] as String? ?? '',
          ),
        );
      });
      if (mounted) widget.onSaved(saved);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось записать расход. Проверьте исходную операцию.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = repo.budget;
    final heads = b.heads;
    final accounts = {
      for (final a in b.everydayAccounts) a.entity: a.accountLabel,
    };
    final seen = <String>{};
    final expenses = b
        .records('operation')
        .reversed
        .where(
          (op) =>
              op.data['type'] == 'expense' &&
              op.data['payment'] == null &&
              heads[op.entity]?.length == 1 &&
              accounts.containsKey(op.data['account']),
        )
        .toList();
    String title(Revision op) {
      final d = op.data;
      final name = (d['note'] as String?)?.trim();
      return '${name == null || name.isEmpty ? d['category'] : name} · ${dashboardMoney(d['amount'] as int)} · ${accounts[d['account']]}';
    }

    final pinned = expenses.where((op) => repo.favorite(op.entity)).toList();
    if (expenses.isEmpty) return const SizedBox.shrink();
    final options = [
      ...pinned,
      ...expenses,
    ].where((op) => seen.add(title(op))).toList();
    return Wrap(
      spacing: 8,
      children: [
        for (final op in pinned)
          ActionChip(
            avatar: const Icon(Icons.add, size: 16),
            label: Text(title(op)),
            onPressed: busy ? null : () => save(op),
          ),
        TextButton.icon(
          icon: const Icon(Icons.star_outline),
          label: const Text('Быстрые расходы'),
          onPressed: () async {
            final id = await showDialog<String>(
              context: context,
              builder: (context) => SimpleDialog(
                title: const Text('Избранное на этом устройстве'),
                children: [
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Выберите расход. Нажатие на его ярлык сразу запишет расход за сегодня.',
                    ),
                  ),
                  for (final op in options)
                    SimpleDialogOption(
                      onPressed: () => Navigator.pop(context, op.entity),
                      child: Row(
                        children: [
                          Icon(
                            repo.favorite(op.entity)
                                ? Icons.star
                                : Icons.star_border,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(title(op))),
                        ],
                      ),
                    ),
                ],
              ),
            );
            if (id == null || !mounted) return;
            try {
              await repo.toggleFavorite(id);
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Не удалось сохранить избранное'),
                  ),
                );
              }
            }
          },
        ),
      ],
    );
  }
}
