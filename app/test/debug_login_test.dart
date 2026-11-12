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
  }) async {
    submitted = [server, email, code, debug];
  }
}

void main() {
  testWidgets(
    'debug-вход использует отдельный маршрут без запроса почтового кода',
    (tester) async {
      final repo = LoginRepository();
      addTearDown(repo.dispose);
      await tester.pumpWidget(MaterialApp(home: LoginPage(repository: repo)));
      await tester.tap(find.text('Войти без кода (debug)'));
      await tester.pumpAndSettle();
      expect(repo.requested, 0);
      expect(repo.submitted, [
        'http://127.0.0.1:8080',
        'debug@poluchka.local',
        '',
        true,
      ]);
      expect(find.byKey(const Key('code')), findsNothing);
    },
  );
  testWidgets('обычный вход продолжает запрашивать и передавать код', (
    tester,
  ) async {
    final repo = LoginRepository();
    addTearDown(repo.dispose);
    await tester.pumpWidget(MaterialApp(home: LoginPage(repository: repo)));
    await tester.enterText(find.byKey(const Key('email')), 'user@example.com');
    await tester.tap(find.text('Получить код'));
    await tester.pumpAndSettle();
    expect(repo.requested, 1);
    await tester.enterText(find.byKey(const Key('code')), '123456');
    await tester.tap(find.text('Войти'));
    await tester.pumpAndSettle();
    expect(repo.submitted, [
      'http://127.0.0.1:8080',
      'user@example.com',
      '123456',
      false,
    ]);
  });
}
