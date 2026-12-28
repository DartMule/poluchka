import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/repository.dart';

void main() {
  test(
    'Курсор и избранное переживают перезапуск, старый сервер возвращает журнал целиком',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final dir = await Directory.systemTemp.createTemp('poluchka-delta-');
      addTearDown(() => dir.delete(recursive: true));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final repo = Repository(dir);
      final id = 'a' * 64;
      repo.session = {
        'budget': id,
        'token': 'local',
        'server': 'http://127.0.0.1:${server.port}',
      };
      await repo.credentials.write(
        key: 'poluchka:${dir.path}',
        value: jsonEncode(repo.session),
      );
      final cursors = <String?>[];
      final events = <dynamic>[];
      bool legacy = false;
      server.listen((request) async {
        final cursor = request.headers.value('X-Sync-Cursor');
        cursors.add(cursor);
        final input = jsonDecode(await utf8.decoder.bind(request).join());
        final delta = !legacy && cursor == '${events.length}';
        events.addAll(input['events']);
        request.response.write(
          jsonEncode({
            'budget': id,
            'at': '2026-11-15T00:00:00Z',
            'events': delta ? input['events'] : events,
            if (!legacy) ...{'delta': delta, 'cursor': '${events.length}'},
          }),
        );
        await request.response.close();
      });
      late String expense;
      await repo.change((b) {
        final card = b.account('Карта', 1000);
        expense = b.operation(
          'expense',
          card,
          500,
          '2026-11-15',
          category: 'Еда',
        );
      });
      expect(repo.hasPendingChanges, isTrue);
      await repo.sync();
      await repo.toggleFavorite(expense);
      final other = Repository(dir);
      await other.load();
      expect(other.favorite(expense), isTrue);
      await other.sync();
      expect(cursors.last, '2');
      expect(other.hasPendingChanges, isFalse);
      legacy = true;
      await other.sync();
      await other.sync();
      expect(cursors.last, isNull);
      expect(other.budget.total, 500);
      expect(events.length, 2);
    },
  );
}
