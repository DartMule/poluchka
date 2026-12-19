import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:poluchka_app/macos_update.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'macOS читает версию сборки и проверяет выпуски на GitHub',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(home: Scaffold(body: MacUpdatePanel())),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Установлена версия'), findsOneWidget);
      await t.tap(find.text('Проверить обновления'));
      await t.pump();
      for (
        var i = 0;
        i < 80 && find.text('Проверяем…').evaluate().isNotEmpty;
        i++
      ) {
        await t.pump(const Duration(milliseconds: 200));
      }
      await t.pumpAndSettle();
      expect(find.text('Открыть выпуски на GitHub'), findsNothing);
      expect(
        find.text('Скачать обновление').evaluate().length +
            find.text('Новых версий нет.').evaluate().length,
        1,
      );
      for (final text in t.widgetList<Text>(find.byType(Text))) {
        debugPrint(text.data);
      }
    },
    skip: !Platform.isMacOS || !const bool.fromEnvironment('LIVE_GITHUB'),
  );
}
