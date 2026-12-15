import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poluchka_app/kopi.dart';
import 'package:poluchka_app/kopi_mascot.dart';
import 'package:rive/rive.dart' as rive;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(rive.RiveNative.init);

  test(
    'файл Копи проигрывает реакции и возвращается в спокойное состояние',
    () async {
      final file = await rive.File.decode(
        await File('assets/kopi.riv').readAsBytes(),
        riveFactory: rive.Factory.flutter,
      );
      expect(file, isNotNull);
      final controller = rive.RiveWidgetController(file!);
      final vm = controller.dataBind(rive.DataBind.auto());
      final character = controller.artboard.component('Character')!;
      final paw = controller.artboard.component('PawRight')!;
      final eyes = controller.artboard.component('Eyes')!;
      final ear = controller.artboard.component('EarLeft')!;
      final shadow = controller.artboard.component('Shadow')!;
      addTearDown(() {
        character.dispose();
        paw.dispose();
        eyes.dispose();
        ear.dispose();
        shadow.dispose();
        controller.dispose();
        vm.dispose();
        file.dispose();
      });
      void frames(int count) {
        for (var i = 0; i < count; i++) {
          controller.stateMachine.advanceAndApply(1 / 60);
        }
      }

      frames(1);
      vm.trigger('greet')!.trigger();
      frames(30);
      expect(paw.y, lessThan(-45));
      frames(90);
      expect(paw.y, inInclusiveRange(-28, -26));
      vm.trigger('celebrate')!.trigger();
      frames(32);
      expect(character.y, lessThan(140));
      expect(ear.rotation.abs(), greaterThan(.01));
      expect(shadow.scaleX, lessThan(.95));
      frames(100);
      expect(character.y, closeTo(142, .01));
      vm.boolean('motionEnabled')!.value = false;
      frames(20);
      expect(ear.rotation, closeTo(0, .001));
      expect(shadow.scaleX, closeTo(1, .001));
      final y = character.y;
      final scale = eyes.scaleY;
      frames(180);
      expect(character.y, y);
      expect(eyes.scaleY, scale);
      vm.boolean('motionEnabled')!.value = true;
      frames(190);
      expect(controller.artboard.animationCount(), 4);
    },
  );

  for (final reducedMotion in [false, true]) {
    testWidgets('статичная Копи при ограничении движения: $reducedMotion', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reducedMotion),
            child: SizedBox(
              width: 96,
              height: 96,
              child: KopiMascot(
                progressCount: 1,
                animationsEnabled: reducedMotion,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(KopiPortrait), findsOneWidget);
      expect(find.byType(rive.RiveWidget), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'новый прогресс запускает реакцию один раз, фон останавливает движение',
    (tester) async {
      await tester.pumpWidget(const _Host(count: 2));
      for (
        var i = 0;
        i < 30 && find.byType(rive.RiveWidget).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byType(rive.RiveWidget), findsOneWidget);
      final controller = tester
          .widget<rive.RiveWidget>(find.byType(rive.RiveWidget))
          .controller;
      final character = controller.artboard.component('Character')!;
      addTearDown(character.dispose);
      for (var i = 0; i < 130; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(character.y, closeTo(142, .01));
      await tester.pumpWidget(const _Host(count: 3));
      for (var i = 0; i < 32; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(character.y, lessThan(140));
      for (var i = 0; i < 110; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      await tester.pumpWidget(const _Host(count: 3));
      for (var i = 0; i < 32; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(character.y, closeTo(142, .01));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(controller.active, false);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(controller.active, true);
      await tester.pumpWidget(const _Host(count: 3, enabled: false));
      expect(find.byType(rive.RiveWidget), findsNothing);
      expect(find.byType(KopiPortrait), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

class _Host extends StatelessWidget {
  final int count;
  final bool enabled;
  const _Host({required this.count, this.enabled = true});

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 96,
          height: 96,
          child: KopiMascot(progressCount: count, animationsEnabled: enabled),
        ),
      ),
    ),
  );
}
