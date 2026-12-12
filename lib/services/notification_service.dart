import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Action ids used on the lock-screen notification.
const actionSnooze = 'snooze_10';
const actionSnooze60 = 'snooze_60';
const actionDone = 'done';
const _channelId = 'reminders';
const _assistantChannelId = 'assistant';

/// Which kind of message this is; picks the iOS action set and the channel.
enum NotificationKind { reminder, prep, checkIn, brief }

class NotifAction {
  const NotifAction(this.id, this.label);
  final String id;
  final String label;
}

class NotificationContent {
  const NotificationContent({
    required this.title,
    required this.body,
    this.actions = const [],
    this.category = NotificationKind.reminder,
  });
  final String title;
  final String body;
  final List<NotifAction> actions;
  final NotificationKind category;
}

bool isKnownAction(String? id) => id == actionSnooze || id == actionSnooze60 || id == actionDone;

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
        DarwinNotificationCategory(NotificationKind.reminder.name, actions: [
          DarwinNotificationAction.plain(actionSnooze, 'Snooze 10 min'),
          DarwinNotificationAction.plain(actionDone, 'Done'),
        ]),
        DarwinNotificationCategory(NotificationKind.checkIn.name, actions: [
          DarwinNotificationAction.plain(actionSnooze60, 'Snooze 1 hour'),
          DarwinNotificationAction.plain(actionDone, 'Done'),
        ]),
        DarwinNotificationCategory(NotificationKind.prep.name, actions: [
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
        if (isKnownAction(r.actionId)) {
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
    await _android?.createNotificationChannel(const AndroidNotificationChannel(
      _assistantChannelId,
      'Daily brief and check-ins',
      description: 'Morning brief, weekly recap and gentle check-ins',
      importance: Importance.defaultImportance,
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

  NotificationDetails _details(NotificationContent c) {
    final assistant = c.category == NotificationKind.brief;
    return NotificationDetails(
      android: AndroidNotificationDetails(
        assistant ? _assistantChannelId : _channelId,
        assistant ? 'Daily brief and check-ins' : 'Reminders',
        importance: assistant ? Importance.defaultImportance : Importance.high,
        priority: assistant ? Priority.defaultPriority : Priority.high,
        category: assistant ? AndroidNotificationCategory.recommendation : AndroidNotificationCategory.reminder,
        visibility: NotificationVisibility.public,
        styleInformation: BigTextStyleInformation(c.body),
        actions: [for (final a in c.actions) AndroidNotificationAction(a.id, a.label)],
      ),
      iOS: DarwinNotificationDetails(categoryIdentifier: c.category.name),
    );
  }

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
    if (r == null || isKnownAction(r.actionId)) return null;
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
  final List<NotificationContent> shown = [];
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
  Future<void> showNow({required int id, required NotificationContent content, required String payload}) async =>
      shown.add(content);
}
