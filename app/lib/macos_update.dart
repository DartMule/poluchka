import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'design_system.dart';

const _releases = 'https://github.com/DartMule/poluchka/releases';
final _version = RegExp(r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$');

class MacUpdate {
  final String version;
  final bool preview;
  const MacUpdate(this.version, this.preview);

  String get filename => 'Poluchka-$version-macOS-universal.zip';
  Uri get url => Uri.parse('$_releases/download/v$version/$filename');

  static MacUpdate? latest(String installed, List<dynamic> releases) {
    if (!_version.hasMatch(installed)) throw const FormatException();
    var best = installed.split('.').map(int.parse).toList();
    MacUpdate? result;
    for (final release in releases) {
      if (release is! Map || release['draft'] != false) continue;
      final tag = release['tag_name'];
      if (tag is! String || !tag.startsWith('v')) continue;
      final number = tag.substring(1);
      if (!_version.hasMatch(number)) continue;
      final parts = number.split('.').map(int.parse).toList();
      final difference = List.generate(
        3,
        (i) => parts[i].compareTo(best[i]),
      ).firstWhere((value) => value != 0, orElse: () => 0);
      if (difference <= 0) continue;
      final candidate = MacUpdate(number, release['prerelease'] == true);
      final assets = release['assets'];
      if (assets is! List ||
          !assets.any(
            (a) =>
                a is Map &&
                a['state'] == 'uploaded' &&
                a['name'] == candidate.filename &&
                a['browser_download_url'] == candidate.url.toString(),
          )) {
        continue;
      }
      best = parts;
      result = candidate;
    }
    return result;
  }
}

Future<MacUpdate?> checkMacUpdate(String installed) async {
  final client = HttpClient()..userAgent = 'Poluchka/$installed';
  try {
    Future<MacUpdate?> fetch() async {
      final request = await client.getUrl(
        Uri.https('api.github.com', '/repos/DartMule/poluchka/releases', {
          'per_page': '30',
        }),
      );
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('GitHub ${response.statusCode}');
      }
      final data = jsonDecode(await response.transform(utf8.decoder).join());
      if (data is! List || data.isEmpty) throw const FormatException();
      return MacUpdate.latest(installed, data);
    }

    return await fetch().timeout(const Duration(seconds: 12));
  } finally {
    client.close(force: true);
  }
}

class MacUpdatePanel extends StatefulWidget {
  const MacUpdatePanel({super.key, this.check = checkMacUpdate});
  final Future<MacUpdate?> Function(String) check;

  @override
  State<MacUpdatePanel> createState() => _MacUpdatePanelState();
}

class _MacUpdatePanelState extends State<MacUpdatePanel> {
  static const channel = MethodChannel('ru.poluchka.poluchkaApp/version');
  String? installed, error;
  MacUpdate? update;
  bool busy = false, checked = false;
  @override
  void initState() {
    super.initState();
    readVersion();
  }

  Future<void> readVersion() async {
    try {
      final version = await channel.invokeMethod<String>('version');
      if (mounted) setState(() => installed = version);
    } on PlatformException {
      if (mounted) {
        setState(() => error = 'Не удалось определить версию приложения.');
      }
    } on MissingPluginException {
      // В тестовом окружении нет нативного окна macOS.
    }
  }

  Future<void> check() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (installed == null) await readVersion();
      final version = installed;
      if (version == null) throw const FormatException();
      final result = await widget.check(version);
      if (mounted) {
        setState(() {
          update = result;
          checked = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Не удалось проверить обновления. Попробуйте ещё раз или откройте GitHub.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(Uri url) async {
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Показываем ссылку для ручного открытия.
    }
    if (mounted) setState(() => error = 'Скопируйте ссылку в браузер\n$url');
  }

  @override
  Widget build(BuildContext context) {
    final available = update;
    return ContentSection(
      title: 'Обновления macOS',
      icon: Icons.system_update_alt,
      children: [
        if (installed != null) Text('Установлена версия $installed'),
        if (error != null)
          SelectableText(error!)
        else if (available != null) ...[
          Text(
            'Доступна ${available.preview ? "предварительная " : ""}версия ${available.version}',
          ),
          const Text(
            'Распакуйте ZIP, закройте приложение и замените Poluchka.app в папке «Программы».',
          ),
        ] else if (checked && !busy)
          const Text('Новых версий нет.'),
        if (available != null)
          FilledButton.icon(
            onPressed: () => open(available.url),
            icon: const Icon(Icons.download),
            label: const Text('Скачать обновление'),
          )
        else
          OutlinedButton(
            onPressed: busy ? null : check,
            child: Text(busy ? 'Проверяем…' : 'Проверить обновления'),
          ),
        if (error != null)
          TextButton(
            onPressed: () => open(Uri.parse(_releases)),
            child: const Text('Открыть выпуски на GitHub'),
          ),
      ],
    );
  }
}
