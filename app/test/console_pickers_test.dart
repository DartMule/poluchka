import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/console_pickers.dart';
import 'package:poluchka_app/design_system.dart';

void main() {
  testWidgets(
    'Календарь выбирает високосный день и позволяет отменить правки',
    (tester) async {
      DateTime? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  saved = await showDialog<DateTime>(
                    context: context,
                    builder: (_) =>
                        ConsoleCalendar(initial: DateTime(2024, 1, 31)),
                  );
                },
                child: const Text('Дата'),
              ),
            ),
          ),
        ),
      );
      for (final confirm in [false, true]) {
        await tester.tap(find.text('Дата'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Следующий месяц'));
        await tester.pumpAndSettle();
        expect(find.text('30'), findsNothing);
        await tester.tap(find.text('29'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(confirm ? 'Выбрать' : 'Отмена'));
        await tester.pumpAndSettle();
        expect(saved, confirm ? DateTime(2024, 2, 29) : null);
      }
    },
  );

  testWidgets('Часы проверяют ввод и сохраняют точные минуты', (tester) async {
    TimeOfDay? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: SignalMode.original.theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await showDialog<TimeOfDay>(
                  context: context,
                  builder: (_) => const ConsoleClock(
                    initial: TimeOfDay(hour: 20, minute: 0),
                  ),
                );
              },
              child: const Text('Время'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Время'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('Минуты')), '65');
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.tap(find.text('08:00'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Минуты +1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(saved, const TimeOfDay(hour: 8, minute: 1));
  });

  testWidgets('Календарь и часы на узком экране с крупным шрифтом', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final picker in [
      ConsoleCalendar(initial: DateTime(2026, 12, 16)),
      const ConsoleClock(initial: TimeOfDay(hour: 20, minute: 0)),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: SignalMode.original.theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(body: picker),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Отмена').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
