import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/main.dart';
import 'package:poluchka_app/repository.dart';

class LoginRepository extends Repository {
  LoginRepository() : super(Directory.systemTemp);
  int requested = 0;
  List<Object>? submitted;
  @override
  Future<void> requestCode(String server, String email) async {
    requested++;
  }

  @override
  Future<void> login(
    String server,
    String email,
    String code, {
    bool debug = false,
    bool telegram = false,
  }) async {
    submitted = [server, email, code, debug, telegram];
  }
}

void main() {
  testWidgets(
    'debug-вход использует отдельный маршрут без запроса почтового кода',
    (tester) async {
      final repo = LoginRepository();
      addTearDown(repo.dispose);
      await tester.pumpWidget(MaterialApp(home: LoginPage(repository: repo)));
      if (!localDebugLogin) {
        expect(find.byKey(const Key('email')), findsNothing);
        expect(find.text('Войти без кода (debug)'), findsNothing);
        expect(repo.submitted, isNull);
        return;
      }
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('email')))
            .controller!
            .text,
        'debug@poluchka.local',
      );
      await tester.scrollUntilVisible(
        find.text('Войти без кода (debug)'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Войти без кода (debug)'));
      await tester.pumpAndSettle();
      expect(repo.requested, 0);
      expect(repo.submitted, [
        'http://127.0.0.1:8080',
        'debug@poluchka.local',
        '',
        true,
        false,
      ]);
      expect(find.byKey(const Key('code')), findsOneWidget);
    },
  );
  testWidgets('SC-01: вход передаёт только одноразовый код Telegram', (
    tester,
  ) async {
    final repo = LoginRepository();
    addTearDown(repo.dispose);
    await tester.pumpWidget(MaterialApp(home: LoginPage(repository: repo)));
    expect(find.text('Получить код'), findsNothing);
    await tester.enterText(
      find.byKey(const Key('code')),
      ' aabbccdd0011223344556677 ',
    );
    await tester.scrollUntilVisible(
      find.text('Войти'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Войти'));
    await tester.pumpAndSettle();
    expect(repo.requested, 0);
    expect(repo.submitted, [
      'http://127.0.0.1:8080',
      '',
      'aabbccdd0011223344556677',
      false,
      true,
    ]);
  });
}
