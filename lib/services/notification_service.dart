import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Action ids used on the lock-screen notification.
const actionSnooze = 'snooze_10';
const actionDone = 'done';
const _channelId = 'reminders';
const _categoryId = 'chit_reminder';

class NotificationContent {
  const NotificationContent({required this.title, required this.body, required this.snoozeLabel, required this.doneLabel});
  final String title;
  final String body;
  final String snoozeLabel;
  final String doneLabel;
}

typedef NotificationTap = void Function(String reminderId);
typedef NotificationAction = Future<void> Function(String action, String reminderId);

/// Local notifications behind an interface so the rules can be tested.
abstract class Notifier {
  Future<void> init({required NotificationTap onTap, required NotificationAction onAction});
  Future<bool> isPermissionGranted();
  Future<bool> requestPermission();
  Future<void> schedule({
    required int id,
    required DateTime at,
    required NotificationContent content,
    required String payload,
  });
  Future<void> cancel(int id);

  /// The reminder id when the app was opened by tapping a notification.
  Future<String?> launchPayload();
  Future<void> showNow({required int id, required NotificationContent content, required String payload});
}

class LocalNotifier implements Notifier {
  LocalNotifier({this.backgroundHandler});

  /// Top-level function that handles Snooze / Done while the app is closed.
  final DidReceiveBackgroundNotificationResponseCallback? backgroundHandler;
  final _plugin = FlutterLocalNotificationsPlugin();

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  IOSFlutterLocalNotificationsPlugin? get _ios =>
      _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();

  @override
  Future<void> init({required NotificationTap onTap, required NotificationAction onAction}) async {
    final darwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: [
        DarwinNotificationCategory(_categoryId, actions: [
          DarwinNotificationAction.plain(actionSnooze, 'Snooze 10 min'),
          DarwinNotificationAction.plain(actionDone, 'Done'),
        ]),
      ],
    );
    await _plugin.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: darwin,
      ),
      onDidReceiveNotificationResponse: (r) {
        final id = r.payload;
        if (id == null) return;
        if (r.actionId == actionSnooze || r.actionId == actionDone) {
          unawaited(onAction(r.actionId!, id));
        } else {
          onTap(id);
        }
      },
      onDidReceiveBackgroundNotificationResponse: backgroundHandler,
    );
    await _android?.createNotificationChannel(const AndroidNotificationChannel(
      _channelId,
      'Reminders',
      description: 'Alerts for your saved reminders',
      importance: Importance.high,
    ));
  }

  @override
  Future<bool> isPermissionGranted() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        return await _android?.areNotificationsEnabled() ?? false;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final p = await _ios?.checkPermissions();
        return p?.isEnabled ?? false;
      }
    } on PlatformException {
      return false;
    }
    return false;
  }

  @override
  Future<bool> requestPermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final ok = await _android?.requestNotificationsPermission() ?? false;
      // Exact alarms keep alerts on time; Android 14+ asks separately.
      if (ok && !(await _android?.canScheduleExactNotifications() ?? true)) {
        await _android?.requestExactAlarmsPermission();
      }
      return ok;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    return false;
  }

  NotificationDetails _details(NotificationContent c) => NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          'Reminders',
          channelDescription: 'Alerts for your saved reminders',
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          visibility: NotificationVisibility.public,
          actions: [
            AndroidNotificationAction(actionSnooze, c.snoozeLabel),
            AndroidNotificationAction(actionDone, c.doneLabel),
          ],
        ),
        iOS: const DarwinNotificationDetails(categoryIdentifier: _categoryId),
      );

  @override
  Future<void> schedule({
    required int id,
    required DateTime at,
    required NotificationContent content,
    required String payload,
  }) async {
    final exact = defaultTargetPlatform != TargetPlatform.android ||
        (await _android?.canScheduleExactNotifications() ?? false);
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
      notificationDetails: _details(content),
      androidScheduleMode:
          exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
      title: content.title,
      body: content.body,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<String?> launchPayload() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    if (d == null || !d.didNotificationLaunchApp) return null;
    final r = d.notificationResponse;
    if (r == null || r.actionId == actionSnooze || r.actionId == actionDone) return null;
    return r.payload;
  }

  @override
  Future<void> showNow({required int id, required NotificationContent content, required String payload}) =>
      _plugin.show(
        id: id,
        title: content.title,
        body: content.body,
        notificationDetails: _details(content),
        payload: payload,
      );
}

/// Records calls; used by tests and when running without a phone.
class FakeNotifier implements Notifier {
  bool granted = true;
  final Map<int, (DateTime, NotificationContent, String)> pending = {};
  final List<int> cancelled = [];

  @override
  Future<void> init({required NotificationTap onTap, required NotificationAction onAction}) async {}
  @override
  Future<bool> isPermissionGranted() async => granted;
  @override
  Future<bool> requestPermission() async => granted;
  @override
  Future<void> schedule({
    required int id,
    required DateTime at,
    required NotificationContent content,
    required String payload,
  }) async =>
      pending[id] = (at, content, payload);
  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    pending.remove(id);
  }

  @override
  Future<String?> launchPayload() async => null;
  @override
  Future<void> showNow({required int id, required NotificationContent content, required String payload}) async {}
}
