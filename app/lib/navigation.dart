part of 'main.dart';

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

class _HomeState extends State<Home> with WidgetsBindingObserver, _SyncState {
  int selected = 0;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.repository,
    builder: (context, _) {
      final repo = widget.repository;
      if (!repo.signedIn) {
        return LoginPage(repository: repo, error: widget.initialError);
      }
      final problem = status != null;
      final pending = repo.hasPendingChanges;
      final icon = problem
          ? Icons.cloud_off_outlined
          : pending
          ? Icons.cloud_upload_outlined
          : Icons.check_circle_outline;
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
              tooltip: syncing
                  ? 'Синхронизация'
                  : problem
                  ? 'Повторить синхронизацию'
                  : pending
                  ? 'Сохранено на устройстве. Отправить изменения'
                  : 'Синхронизировано',
              onPressed: syncing ? null : () => sync(),
              icon: syncing
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : original
                  ? SignalKeyIcon(icon, active: !problem && !pending)
                  : Icon(icon, size: 20),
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
                    if (mounted) {
                      setState(() {
                        status = null;
                        retryAt = null;
                        failures = 0;
                        selected = 0;
                      });
                    }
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
                    if (mounted) {
                      setState(() {
                        status = null;
                        retryAt = null;
                        failures = 0;
                        selected = 0;
                      });
                    }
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
