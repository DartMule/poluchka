import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'repository.dart';
import 'statement.dart';
import 'dashboard.dart';
import 'design_system.dart';

class StatementDialog extends StatefulWidget {
  final Repository repository;
  const StatementDialog({super.key, required this.repository});
  @override
  State<StatementDialog> createState() => _StatementDialogState();
}

class _StatementDialogState extends State<StatementDialog> {
  String? account, error;
  bool busy = false;
  List<StatementRow> rows = [];
  final excluded = <StatementRow>{};

  Future<void> read() async {
    setState(() {
      busy = true;
      error = null;
      rows = [];
      excluded.clear();
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'CSV',
            extensions: ['csv'],
            uniformTypeIdentifiers: ['public.comma-separated-values-text'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 2000000) {
        throw const FormatException('Файл больше 2 МБ');
      }
      rows = parseStatement(utf8.decode(await file.readAsBytes()));
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'Не удалось прочитать выписку';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(String id, List<StatementRow> preview) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await widget.repository.change((b) {
        if (newRows(b, id, preview).length != preview.length) {
          throw const FormatException(
            'История изменилась. Проверьте строки снова.',
          );
        }
        for (final row in preview) {
          b.operation(
            row.amount < 0 ? 'expense' : 'income',
            id,
            row.amount.abs(),
            row.date,
            category: row.category,
            note: row.note,
          );
        }
      });
      if (mounted) Navigator.pop(context, preview.length);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = e is FormatException
              ? e.message
              : 'Не удалось сохранить выписку';
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.repository.budget;
    final accounts = {
      for (final a in b.everydayAccounts) a.entity: a.accountLabel,
    };
    final id = account ?? accounts.keys.first;
    final fresh = newRows(b, id, rows);
    final preview = fresh.where((r) => !excluded.contains(r)).toList();
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        title: const Text('Выписка CSV'),
        content: SizedBox(
          width: 520,
          child: ListView(
            shrinkWrap: true,
            children: [
              const Text(
                'До 500 строк UTF-8 в рублях. Минус — расход, плюс — доход. Исключите переводы и возвраты. Пример файла',
              ),
              const SelectableText(
                'Дата;Сумма;Категория;Описание\n15.11.2026;-250,50;Еда;Обед',
              ),
              FormSelect(
                label: 'Счёт',
                value: id,
                items: accounts,
                onChanged: (v) {
                  if (!busy) {
                    setState(() {
                      account = v;
                      excluded.clear();
                    });
                  }
                },
              ),
              TextButton(
                onPressed: busy ? null : read,
                child: const Text('Выбрать файл'),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (rows.isNotEmpty)
                Text(
                  'Пропущено совпадений по дате и сумме: ${rows.length - fresh.length}',
                ),
              for (final row in fresh)
                CheckboxListTile(
                  value: !excluded.contains(row),
                  title: Text('${row.date} · ${dashboardMoney(row.amount)}'),
                  subtitle: Text('${row.category} · ${row.note}'),
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                          if (v == true) {
                            excluded.remove(row);
                          } else {
                            excluded.add(row);
                          }
                        }),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: busy || preview.isEmpty ? null : () => save(id, preview),
            child: Text('Добавить · ${preview.length}'),
          ),
        ],
      ),
    );
  }
}
