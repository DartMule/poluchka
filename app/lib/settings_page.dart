part of 'main.dart';

class SettingsPage extends StatelessWidget {
  final Repository repo;
  final Reminders? reminders;
  final bool showHeading;
  final VoidCallback setup, export;
  const SettingsPage({
    super.key,
    required this.repo,
    required this.reminders,
    required this.showHeading,
    required this.setup,
    required this.export,
  });

  @override
  Widget build(BuildContext context) {
    final b = repo.budget;
    return AppPage(
      key: const ValueKey(5),
      children: [
        if (showHeading)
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
                  if (reminders == null)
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
                              !enabled || await reminders!.requestPermission();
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
                                builder: (_) => ConsoleClock(initial: initial),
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
                    if (reminders!.error != null)
                      Text('Планировщик: ${reminders!.error}'),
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
                  TextButton.icon(
                    onPressed: setup,
                    icon: const Icon(Icons.checklist),
                    label: const Text('Настроить бюджет по шагам'),
                  ),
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
                  if (b.everydayAccounts.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () async {
                        final count = await showDialog<int>(
                          context: context,
                          builder: (_) => StatementDialog(repository: repo),
                        );
                        if (context.mounted && count != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Добавлено операций: $count'),
                            ),
                          );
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
}
