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
  for (final size in [const Size(375, 812), const Size(1280, 900)]) {
    testWidgets('все разделы без переполнений на $size', (tester) async {
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final repo = _PreviewRepository();
      addTearDown(repo.dispose);
      repo.budget.account('Основная карта', 12845000);
      for (var page = 0; page < appDestinations.length; page++) {
        await tester.pumpWidget(
          MaterialApp(
            theme: PoluchkaTheme.light,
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
        expect(find.text(appDestinations[page].title), findsOneWidget);
        expect(tester.takeException(), isNull);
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
    for (var page = 0; page < appDestinations.length; page++) {
      await tester.pumpWidget(
        MaterialApp(
          theme: PoluchkaTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: BudgetPage(key: ValueKey(page), repository: repo, page: page),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final failure = tester.takeException();
      expect(failure, isNull, reason: 'Раздел $page');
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
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.tap(find.byTooltip('Профиль и настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Проверить покупку').last);
    await tester.pumpAndSettle();
    expect(find.text('Можно себе позволить?'), findsOneWidget);
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('История'));
    await tester.pumpAndSettle();
    expect(find.text('История операций'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
