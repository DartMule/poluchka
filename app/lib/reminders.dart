import 'dart:async';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'budget.dart';
import 'repository.dart';

class Reminder {
  final int id;
  final DateTime at;
  final String body;
  final DateTimeComponents? repeat;
  Reminder(this.id, this.at, this.body, {this.repeat});
}

List<Reminder> reminderPlan(Budget budget, DateTime now) {
  final p = budget.preferences, result = <Reminder>[];
  final hour = p['hour'] as int? ?? 20, minute = p['minute'] as int? ?? 0;
  if (p['evening'] == true) {
    var at = DateTime(now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) {
      at = DateTime(now.year, now.month, now.day + 1, hour, minute);
    }
    result.add(
      Reminder(
        100,
        at,
        'Можно уделить минуту записям дня',
        repeat: DateTimeComponents.time,
      ),
    );
  }
  // ponytail: 52 недели без открытия; обновление при запуске, для бесконечного горизонта нужен фоновый платформенный планировщик.
  if (p['weekly'] == true) {
    for (var i = 0; i < 52; i++) {
      final at = DateTime(
        now.year,
        now.month,
        now.day + (7 - now.weekday) + 7 * i,
        hour,
        minute,
      );
      final monday = DateTime(
        at.year,
        at.month,
        at.day,
      ).subtract(const Duration(days: 6));
      if (at.isAfter(now) &&
          !budget.heads.containsKey('review:${dateKey(monday)}')) {
        result.add(
          Reminder(
            200 + i,
            at,
            'Можно спокойно посмотреть на прошедшую неделю',
          ),
        );
      }
    }
  }
  if (p['payments'] == true) {
    final through = DateTime(now.year + 1, now.month, now.day);
    var i = 0;
    for (final item in budget.duePayments(through)) {
      final date = parseDate(item['date'] as String),
          at = DateTime(date.year, date.month, date.day, hour, minute);
      if (at.isAfter(now) && !at.isAfter(through)) {
        result.add(Reminder(300 + i++, at, 'Проверьте запланированные дела'));
      }
    }
  }
  result.sort((a, b) => a.at.compareTo(b.at));
  return result.take(60).toList();
}

class Reminders {
  final FlutterLocalNotificationsPlugin plugin =
      FlutterLocalNotificationsPlugin();
  Future<void> _pending = Future.value();
  String? error;
  Future<void> initialize() async {
    tzdata.initializeTimeZones();
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone.identifier));
    const darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await plugin.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: darwin,
        macOS: darwin,
        windows: WindowsInitializationSettings(
          appName: 'Получка',
          appUserModelId: 'ru.poluchka.app',
          guid: '4cb03cf4-34ca-4c01-9541-36be503f12aa',
        ),
      ),
    );
  }

  Future<bool> requestPermission() async {
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      return await ios.requestPermissions(
            alert: true,
            sound: true,
            badge: false,
          ) ??
          false;
    }
    final mac = plugin
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >();
    if (mac != null) {
      return await mac.requestPermissions(
            alert: true,
            sound: true,
            badge: false,
          ) ??
          false;
    }
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.requestNotificationsPermission() ?? false;
    }
    return true;
  }

  Future<bool> permitted() async {
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) return (await ios.checkPermissions())?.isEnabled ?? false;
    final mac = plugin
        .resolvePlatformSpecificImplementation<
          MacOSFlutterLocalNotificationsPlugin
        >();
    if (mac != null) return (await mac.checkPermissions())?.isEnabled ?? false;
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      return await android.areNotificationsEnabled() ?? false;
    }
    return true;
  }

  Future<void> update(Repository repository) {
    final reminders = repository.signedIn
        ? reminderPlan(repository.budget, DateTime.now())
        : <Reminder>[];
    final next = _pending.then((_) async {
      await plugin.cancelAll();
      if (reminders.isNotEmpty && !await permitted()) {
        error = 'Разрешите уведомления в системных настройках';
        return;
      }
      for (final item in reminders) {
        await plugin.zonedSchedule(
          item.id,
          'Получка',
          item.body,
          tz.TZDateTime.from(item.at, tz.local),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'gentle_reminders',
              'Напоминания',
              channelDescription: 'Напоминания без финансовых подробностей',
            ),
            iOS: DarwinNotificationDetails(),
            macOS: DarwinNotificationDetails(),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: item.repeat,
        );
      }
      error = null;
    });
    _pending = next.then(
      (_) {},
      onError: (Object e, StackTrace _) {
        error = e.toString();
      },
    );
    return _pending;
  }
}
