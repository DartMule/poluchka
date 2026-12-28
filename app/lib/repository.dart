import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'budget.dart';

class Api {
  final Uri base;
  Api(this.base) {
    if (base.scheme != 'https' &&
        !(base.scheme == 'http' &&
            [
              '127.0.0.1',
              'localhost',
              '::1',
              '10.0.2.2',
            ].contains(base.host))) {
      throw const FormatException('Для сервера требуется HTTPS');
    }
    if (base.userInfo.isNotEmpty || base.hasQuery || base.hasFragment) {
      throw const FormatException(
        'Укажите адрес сервера без секретов и параметров',
      );
    }
  }
  Future<Map<String, dynamic>> post(
    String path,
    Map<String, dynamic> body, {
    String? token,
    String? cursor,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client
          .postUrl(base.resolve(path))
          .timeout(const Duration(seconds: 15));
      request.headers.contentType = ContentType.json;
      if (token != null) request.headers.set('Authorization', 'Bearer $token');
      if (cursor != null) request.headers.set("X-Sync-Cursor", cursor);
      request.write(jsonEncode(body));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 20));
      final data = jsonDecode(text) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        if (response.statusCode == 401) {
          throw const FormatException(
            'Код неверен, истёк или требуется повторный вход',
          );
        }
        if (response.statusCode == 429) {
          throw const FormatException(
            'Слишком много запросов. Попробуйте позже',
          );
        }
        throw FormatException(
          'Сервер: ${data['error'] ?? response.statusCode}',
        );
      }
      return data;
    } finally {
      client.close(force: true);
    }
  }
}

class Repository extends ChangeNotifier {
  final Directory directory;
  final FlutterSecureStorage credentials;
  Budget budget = Budget();
  Map<String, dynamic>? session;
  String? syncedAt;
  Future<void> _pending = Future.value();
  Future<void>? _syncing;
  Set<String> _favorites = {};
  bool favorite(String id) => _favorites.contains(id);

  Future<void> toggleFavorite(String id) => _serial(() async {
    final updated = {..._favorites};
    if (!updated.remove(id)) updated.add(id);
    await _save(budgetId, budget, syncedAt, favorites: updated);
    _favorites = updated;
    notifyListeners();
  });

  String? _cursor;
  Set<String> _remoteIds = {};
  bool get hasPendingChanges =>
      budget.events.any((e) => !_remoteIds.contains(e.id));
  Repository(
    this.directory, {
    this.credentials = const FlutterSecureStorage(
      mOptions: MacOsOptions(usesDataProtectionKeychain: false),
    ),
  });
  String get _key => 'poluchka:${directory.path}';
  bool get signedIn => session != null;
  String get budgetId => session!['budget'] as String;
  File _file(String id) {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(id)) {
      throw const FormatException('Некорректный бюджет');
    }
    return File('${directory.path}/$id.json');
  }

  Future<void> load() async {
    await directory.create(recursive: true);
    final raw = await credentials.read(key: _key);
    if (raw == null) return;
    final saved = jsonDecode(raw) as Map<String, dynamic>,
        file = _file(saved['budget'] as String);
    if (!await file.exists()) {
      throw const FormatException(
        'Локальная копия отсутствует. Войдите при подключении к серверу',
      );
    }
    final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    budget = Budget.fromJson(data['events'] as List);
    _remoteIds = Set<String>.from(data['remoteIds'] as List? ?? []);
    _favorites = Set<String>.from(data['favorites'] as List? ?? []);
    _cursor = data['cursor'] as String?;
    syncedAt = data['syncedAt'] as String?;
    session = saved;
    notifyListeners();
  }

  Future<void> requestCode(String server, String email) => Api(
    Uri.parse(server),
  ).post('/auth/request', {'email': email}).then((_) {});
  Future<void> login(
    String server,
    String email,
    String code, {
    bool debug = false,
    bool telegram = false,
  }) => _serial(() async {
    if (debug && !kDebugMode) {
      throw const FormatException(
        'Вход без кода доступен только в debug-сборке',
      );
    }
    final api = Api(Uri.parse(server)),
        auth = await api.post(
          debug
              ? '/auth/debug'
              : telegram
              ? '/auth/telegram'
              : '/auth/verify',
          {if (!telegram || debug) 'email': email, if (!debug) 'code': code},
        );
    final response = await api.post('/sync', {
      'events': <dynamic>[],
    }, token: auth['token'] as String);
    final id = auth['budget'] as String, file = _file(id);
    var next = Budget();
    var favorites = <String>{};
    if (await file.exists()) {
      final cached =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      favorites = Set<String>.from(cached['favorites'] as List? ?? []);
      next = Budget.fromJson(cached['events'] as List);
    }
    next.merge(
      (response['events'] as List)
          .map((e) => Revision.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
    final at = response['at'] as String;
    final cursor = response['cursor'] as String?;
    final ids = (response['events'] as List)
        .map((e) => e['id'] as String)
        .toSet();
    await _save(
      id,
      next,
      at,
      favorites: favorites,
      remote: ids,
      cursor: cursor,
    );
    final newSession = <String, dynamic>{...auth, 'server': server};
    await credentials.write(key: _key, value: jsonEncode(newSession));
    _cursor = cursor;
    _remoteIds = ids;
    _favorites = favorites;
    session = newSession;
    budget = next;
    syncedAt = at;
    notifyListeners();
  });
  Future<void> logout() => _serial(() async {
    await credentials.delete(key: _key);
    _favorites = {};
    session = null;
    budget = Budget();
    syncedAt = null;
    notifyListeners();
  });
  Future<void> change(void Function(Budget) action) => _serial(() async {
    if (!signedIn) throw const FormatException('Сначала войдите');
    final next = budget.copy();
    action(next);
    await _save(budgetId, next, syncedAt);
    budget = next;
    notifyListeners();
  });
  Future<void> sync() =>
      _syncing ??= _synchronize().whenComplete(() => _syncing = null);
  Future<void> _synchronize() async {
    if (!signedIn) return;
    final auth = Map<String, dynamic>.from(session!), snapshot = budget.copy();
    final api = Api(Uri.parse(auth['server'] as String));
    final token = auth['token'] as String;
    Future<Set<String>> exchange(List<Revision> events) async {
      final response = await api.post(
        '/sync',
        {'events': events.map((e) => e.toJson()).toList()},
        token: token,
        cursor: _cursor,
      );
      if (response['budget'] != auth['budget']) {
        throw const FormatException('Сервер вернул другой бюджет');
      }
      final incoming = (response['events'] as List)
          .map((e) => Revision.fromJson(e as Map<String, dynamic>))
          .toList();
      final ids = <String>{
        if (response['delta'] == true) ..._remoteIds,
        ...incoming.map((e) => e.id),
      };
      await _serial(() async {
        if (session?['token'] != token) return;
        final next = budget.copy();
        next.merge(incoming);
        final at = response['at'] as String;
        final cursor = response['cursor'] as String?;
        await _save(budgetId, next, at, remote: ids, cursor: cursor);
        _cursor = cursor;
        _remoteIds = ids;
        budget = next;
        syncedAt = at;
        notifyListeners();
      });
      return ids;
    }

    final ids = await exchange([]);
    final missing = snapshot.events.where((e) => !ids.contains(e.id)).toList();
    for (var i = 0; i < missing.length; i += 500) {
      if (session?['token'] != token) return;
      await exchange(missing.sublist(i, (i + 500).clamp(0, missing.length)));
    }
  }

  Future<void> _save(
    String id,
    Budget next,
    String? at, {
    Set<String>? remote,
    Set<String>? favorites,
    String? cursor,
  }) async {
    final file = _file(id), temporary = File('${_file(id).path}.tmp');
    await directory.create(recursive: true);
    await temporary.writeAsString(
      jsonEncode({
        'version': 1,
        'events': next.toJson(),
        'syncedAt': at,
        'favorites': (favorites ?? _favorites).toList(),
        'remoteIds': (remote ?? _remoteIds).toList(),
        'cursor': remote == null ? _cursor : cursor,
      }),
      flush: true,
    );
    await temporary.rename(file.path);
  }

  Future<void> _serial(Future<void> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
