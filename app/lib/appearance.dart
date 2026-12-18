import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:signal_ui/signal_ui.dart';

const defaultStyle = (mode: SignalMode.original, fx: true);

class AppearanceStore {
  AppearanceStore(Directory directory)
    : file = File('${directory.path}/appearance.json');
  final File file;
  Future<void> _pending = Future.value();

  Future<SignalStyle> read() async {
    try {
      if (jsonDecode(await file.readAsString()) case {
        'mode': String name,
        'fx': bool fx,
      }) {
        for (final mode in SignalMode.values) {
          if (mode.name == name) return (mode: mode, fx: fx);
        }
      }
    } on FileSystemException {
      return defaultStyle;
    } on FormatException {
      return defaultStyle;
    }
    return defaultStyle;
  }

  Future<void> save(SignalStyle style) {
    final write = _pending.then((_) async {
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(
        jsonEncode({'mode': style.mode.name, 'fx': style.fx}),
      );
      await temp.rename(file.path);
    });
    _pending = write.catchError((Object _) {});
    return write;
  }
}

class AppearanceButton extends StatelessWidget {
  const AppearanceButton({super.key});
  @override
  Widget build(BuildContext context) {
    if (SignalScreen.maybeOf(context) == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: 'Оформление',
      icon: signalOriginal(context)
          ? const SignalKeyIcon(Icons.tune)
          : const Icon(Icons.palette_outlined),
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) {
          final screen = SignalScreen.maybeOf(context)!;
          if (signalOriginal(context)) {
            return SignalDialog(
              title: 'Оформление',
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  const SignalLabel('Стиль интерфейса'),
                  SignalControls(
                    value: screen.style,
                    onChanged: screen.onChanged,
                  ),
                  Text(
                    'FX добавляет свечение, зерно и строки развёртки.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              actions: [
                SignalDialogAction(
                  'Готово',
                  primary: true,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            );
          }
          return AlertDialog(
            scrollable: true,
            title: const Text('Оформление'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SignalControls(
                  value: screen.style,
                  onChanged: screen.onChanged,
                ),
                Text(
                  'Зерно, тонкие полосы и затемнение краёв. В Original также светятся суммы, график и кнопки.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Готово'),
              ),
            ],
          );
        },
      ),
    );
  }
}
