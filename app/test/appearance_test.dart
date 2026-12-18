import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/appearance.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/repository.dart';
import 'package:signal_ui/signal_ui.dart';

void main() {
  test(
    'Настройки оформления переживают перезапуск и повреждённый файл',
    () async {
      final directory = await Directory.systemTemp.createTemp();
      addTearDown(() => directory.delete(recursive: true));
      final store = AppearanceStore(directory);
      expect(await store.read(), defaultStyle);
      await store.file.writeAsString('{');
      expect(await store.read(), defaultStyle);
      const last = (mode: SignalMode.mono, fx: false);
      await Future.wait([store.save(defaultStyle), store.save(last)]);
      expect(await AppearanceStore(directory).read(), last);
    },
  );

  testWidgets('Смена темы и FX сохраняет введённый код на узком экране', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repo = Repository(Directory.systemTemp);
    addTearDown(repo.dispose);
    await tester.pumpWidget(PoluchkaApp(repository: repo));
    await tester.pumpAndSettle();
    final code = find.byKey(const Key('code'));
    await tester.enterText(code, '1234');
    expect(find.byKey(const Key('server')), findsNothing);
    final fx = find.byKey(const Key('signal-fx'));
    await tester.ensureVisible(fx);
    await tester.pumpAndSettle();
    for (final enabled in [false, true]) {
      await tester.tap(fx);
      await tester.pumpAndSettle();
      expect(
        tester.widget<SignalEffects>(find.byType(SignalEffects)).enabled,
        enabled,
      );
      expect(tester.widget<TextField>(code).controller!.text, '1234');
    }
    await tester.tap(find.byTooltip('Оформление'));
    await tester.pumpAndSettle();
    expect(find.byType(SignalSwitchTile), findsOneWidget);
    await tester.tap(find.text('Эффекты FX'));
    await tester.pumpAndSettle();
    for (final mode in SignalMode.values) {
      await tester.tap(find.text(mode.label));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SignalEffects>(find.byType(SignalEffects)).enabled,
        isFalse,
      );
      expect(
        Theme.of(tester.element(code)).colorScheme.primary,
        mode.colors.primary,
      );
      expect(
        find.byType(Switch),
        mode == SignalMode.original ? findsNothing : findsOneWidget,
      );
      expect(
        Theme.of(tester.element(code)).textTheme.titleLarge?.fontFamily ==
            'packages/signal_ui/Oswald',
        mode == SignalMode.original,
      );
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(code).controller!.text, '1234');
  });
}
