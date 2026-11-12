import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/main.dart';

void main() {
  testWidgets(
    'недавняя категория выбирается прямо в форме, отмена не сохраняет ввод',
    (tester) async {
      Map<String, String>? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                onPressed: () => edit(
                  context,
                  'Расход',
                  const [
                    FieldSpec('amount', 'Сумма', numeric: true),
                    FieldSpec(
                      'category',
                      'Категория',
                      suggestions: ['Еда', 'Кафе'],
                    ),
                  ],
                  (value) async {
                    saved = value;
                  },
                ),
                child: const Text('Ввести'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ввести'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '100,01');
      await tester.tap(find.text('Кафе'));
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(saved, null);
      await tester.tap(find.text('Ввести'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), '100,01');
      await tester.tap(find.text('Еда'));
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(saved, {'amount': '100,01', 'category': 'Еда'});
    },
  );
}
