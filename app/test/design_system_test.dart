import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/design_system.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/repository.dart';

class _PreviewRepository extends Repository {
  _PreviewRepository() : super(Directory.systemTemp) {
    session = {'email': 'preview@poluchka.local'};
    budget.settings({'animations': false});
  }
  @override
  Future<void> sync() async {}
}

void main() {
  for (final mode in [SignalMode.modern, SignalMode.mono]) {
    testWidgets(
      '${mode.label} сохраняет навигацию без ложного выбора главной',
      (tester) async {
        final repo = _PreviewRepository();
        addTearDown(repo.dispose);
        await tester.binding.setSurfaceSize(const Size(375, 812));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          PoluchkaApp(repository: repo, initialStyle: (mode: mode, fx: false)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Профиль и настройки'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Счета'));
        await tester.pumpAndSettle();
        final bar = find.byType(MobileNavigation);
        expect(tester.widget<MobileNavigation>(bar).selected, 6);
        expect(find.text('Ваши счета'), findsNothing);
        final selected = find.descendant(
          of: bar,
          matching: find.byWidgetPredicate(
            (w) => w is Semantics && w.properties.selected == true,
          ),
        );
        expect(selected, findsNothing);
        await tester.tap(
          find.descendant(of: bar, matching: find.text('История')),
        );
        await tester.pumpAndSettle();
        expect(tester.widget<MobileNavigation>(bar).selected, 1);
        expect(selected, findsOneWidget);
        expect(find.byKey(const Key('history-summary')), findsOneWidget);
      },
    );
  }

  for (final size in [const Size(375, 812), const Size(1280, 900)]) {
    testWidgets('все разделы без переполнений на $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _PreviewRepository();
      addTearDown(repo.dispose);
      repo.budget.account('Основная карта', 12845000);
      for (final mode in SignalMode.values) {
        for (var page = 0; page < appDestinations.length; page++) {
          await tester.pumpWidget(
            MaterialApp(
              theme: mode.theme,
              builder: (context, child) => SignalScreen(
                style: (mode: mode, fx: false),
                onChanged: (_) {},
                child: child!,
              ),
              home: Scaffold(
                body: BudgetPage(
                  key: ValueKey(page),
                  repository: repo,
                  page: page,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final title = appDestinations[page].title;
          expect(
            find.text(
              mode == SignalMode.original && page != 0
                  ? title.toUpperCase()
                  : title,
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull, reason: mode.label);
        }
      }
    });
  }
  testWidgets('крупный текст на узком экране не переполняет разделы', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = _PreviewRepository();
    addTearDown(repo.dispose);
    repo.budget.account('Карта', 12845000);
    for (final mode in SignalMode.values) {
      for (var page = 0; page < appDestinations.length; page++) {
        await tester.pumpWidget(
          MaterialApp(
            theme: mode.theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(2)),
              child: SignalScreen(
                style: (mode: mode, fx: false),
                onChanged: (_) {},
                child: child!,
              ),
            ),
            home: Scaffold(
              body: BudgetPage(
                key: ValueKey(page),
                repository: repo,
                page: page,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '${mode.label} · раздел $page',
        );
      }
    }
  });
  testWidgets('навигация меняется при изменении ширины и открывает раздел', (
    tester,
  ) async {
    final repo = _PreviewRepository();
    addTearDown(repo.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(375, 812));
    await tester.pumpWidget(PoluchkaApp(repository: repo));
    await tester.pumpAndSettle();
    expect(find.byType(SignalNavigation), findsOneWidget);
    await tester.tap(find.byTooltip('Профиль и настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Проверить покупку').last);
    await tester.pumpAndSettle();
    expect(find.text('МОЖНО СЕБЕ ПОЗВОЛИТЬ?'), findsOneWidget);
    expect(find.byKey(const Key('purchase-amount')), findsOneWidget);
    expect(
      tester
          .widget<SignalNavigation>(find.byType(SignalNavigation))
          .selectedIndex,
      -1,
    );
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('История'));
    await tester.pumpAndSettle();
    expect(find.text('ИСТОРИЯ ОПЕРАЦИЙ'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
