import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/macos_update.dart';

Map<String, dynamic> release(
  String version, {
  bool draft = false,
  String? url,
}) {
  final build = MacUpdate(version, true);
  return {
    'tag_name': 'v$version',
    'draft': draft,
    'prerelease': true,
    'assets': [
      {
        'name': build.filename,
        'state': 'uploaded',
        'browser_download_url': url ?? build.url.toString(),
      },
    ],
  };
}

void main() {
  test('Выбирается самая новая опубликованная универсальная сборка', () {
    final releases = [
      release('0.9.9'),
      release('0.11.0', draft: true),
      release('0.10.0'),
      release('0.8.1'),
      release('1.0.0', url: 'https://example.com/archive.zip'),
      release('0.12.0')..['assets'] = [],
    ];
    final result = MacUpdate.latest('0.9.10', releases)!;
    expect(result.version, '0.10.0');
    expect(
      result.url.toString(),
      'https://github.com/DartMule/poluchka/releases/download/v0.10.0/Poluchka-0.10.0-macOS-universal.zip',
    );
    expect(MacUpdate.latest('0.10.0', releases), isNull);
    expect(MacUpdate.latest('1.0.0', releases), isNull);
  });
  testWidgets('Проверка по кнопке, ошибка сети и повторная попытка', (t) async {
    const channel = MethodChannel('ru.poluchka.poluchkaApp/version');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => '0.2.1');
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MacUpdatePanel(
            check: (installed) async {
              expect(installed, '0.2.1');
              if (++calls == 1) throw const FormatException();
              return const MacUpdate('0.3.0', true);
            },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(calls, 0);
    await t.tap(find.text('Проверить обновления'));
    await t.pumpAndSettle();
    expect(find.text('Открыть выпуски на GitHub'), findsOneWidget);
    await t.tap(find.text('Проверить обновления'));
    await t.pumpAndSettle();
    expect(find.text('Скачать обновление'), findsOneWidget);
    expect(find.textContaining('предварительная версия 0.3.0'), findsOneWidget);
  });
}
