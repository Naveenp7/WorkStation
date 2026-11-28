import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local notifications for task reminders, schedule events, focus timer and
/// desktop alerts. Fully on-device.
class Notifier {
  Notifier._();
  static final Notifier instance = Notifier._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool _exact = false;

  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      try {
        final info = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(info.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.UTC);
      }
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_workstation'),
        iOS: DarwinInitializationSettings(),
      );
      await _plugin.initialize(settings: settings);
      _ready = true;
      await refreshExact();
    } catch (e) {
      debugPrint('Notification init failed: $e');
    }
  }

  Future<void> requestPermissions() async {
    if (!_ready) return;
    if (Platform.isAndroid) {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      _exact = await android?.canScheduleExactNotifications() ?? false;
    } else if (Platform.isIOS) {
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    }
  }

  bool get exactAllowed => _exact;

  Future<bool> refreshExact() async {
    if (!_ready || !Platform.isAndroid) return true;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    _exact = await android?.canScheduleExactNotifications() ?? false;
    return _exact;
  }

  /// Opens the system page that allows on-time reminders (Android 12+).
  Future<void> requestExact() async {
    if (!_ready || !Platform.isAndroid) return;
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestExactAlarmsPermission();
    await refreshExact();
  }

  NotificationDetails _details(String channel, String name, {Importance importance = Importance.high}) =>
      NotificationDetails(
        android: AndroidNotificationDetails(channel, name,
            importance: importance, priority: Priority.high, category: AndroidNotificationCategory.reminder, icon: 'ic_stat_workstation', color: const Color(0xFFFF5A1F)),
        iOS: const DarwinNotificationDetails(),
      );

  /// Stable int id derived from a string id (FNV-1a, identical across app
  /// restarts — String.hashCode is not).
  static int idFor(String key) {
    var h = 0x811c9dc5;
    for (final c in key.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h & 0x7fffffff;
  }

  Future<void> schedule(String key, String title, String body, DateTime when) async {
    if (!_ready) return;
    await cancel(key);
    if (when.isBefore(DateTime.now())) return;
    try {
      await _plugin.zonedSchedule(
        id: idFor(key),
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(when, tz.local),
        notificationDetails: _details('reminders', 'Reminders'),
        androidScheduleMode:
            _exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Schedule failed: $e');
    }
  }

  Future<void> cancel(String key) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: idFor(key));
    } catch (_) {}
  }

  Future<void> showNow(String key, String title, String body, {String channel = 'alerts'}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
          id: idFor(key),
          title: title,
          body: body,
          notificationDetails: _details(channel, channel == 'alerts' ? 'Desktop alerts' : 'Focus timer'));
    } catch (_) {}
  }

  Future<void> cancelAll() async {
    if (!_ready) return;
    await _plugin.cancelAll();
  }
}
