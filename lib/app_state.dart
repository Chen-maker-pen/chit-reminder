import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'data/reminder_store.dart';
import 'extraction/task_extractor.dart';
import 'extraction/text_recognizer.dart';
import 'models/models.dart';
import 'services/notification_service.dart';
import 'services/reminder_time.dart';

/// What the UI says about a reminder's alert. "Saved" and "alert scheduled"
/// are shown separately (requirements section 3).
enum AlertState { scheduled, notificationsOff, noAlert, needsTime, passed, done }

class AlertInfo {
  const AlertInfo(this.state, [this.at]);
  final AlertState state;
  final DateTime? at;
}

/// Content of a notification, worked out from preferences and language.
typedef ContentBuilder = NotificationContent Function(Reminder r, Preferences p);

class AppState extends ChangeNotifier {
  AppState({
    required this.store,
    required this.notifier,
    required this.recognizer,
    this.extractor = const RuleBasedTaskExtractor(),
    required this.deviceZone,
    required this.contentBuilder,
    DateTime Function()? clock,
  }) : now = clock ?? DateTime.now;

  final ReminderStore store;
  final Notifier notifier;
  final TextRecognizer recognizer;
  final TaskExtractor extractor;
  final ContentBuilder contentBuilder;
  final DateTime Function() now;

  /// IANA zone of the phone right now.
  String deviceZone;
  StoreData data = StoreData();
  bool notificationsAllowed = false;
  bool loaded = false;
  static const _uuid = Uuid();

  List<Reminder> get reminders => data.reminders;
  Preferences get prefs => data.prefs;

  Future<void> load() async {
    data = await store.load();
    notificationsAllowed = await notifier.isPermissionGranted();
    loaded = true;
    await _applyRetention();
    notifyListeners();
  }

  /// Re-read from disk (a notification action may have changed it while the
  /// app was in the background) and make the alarms match the data.
  Future<void> reload() async {
    data = await store.load();
    notificationsAllowed = await notifier.isPermissionGranted();
    notifyListeners();
  }

  Future<void> resyncAll() async {
    for (final r in reminders) {
      await _reschedule(r);
    }
  }

  Future<void> _persist() async {
    await store.save(data);
    notifyListeners();
  }

  Reminder? byId(String id) {
    for (final r in reminders) {
      if (r.id == id) return r;
    }
    return null;
  }

  Source? sourceOf(Reminder r) {
    if (r.sourceId == null) return null;
    for (final s in data.sources) {
      if (s.id == r.sourceId) return s;
    }
    return null;
  }

  // ---------------------------------------------------------------- lists

  Bucket bucket(Reminder r) => bucketOf(r, now().toUtc(), deviceZone);

  List<Reminder> inBucket(Bucket b) {
    final list = reminders.where((r) => bucket(r) == b).toList();
    int byDue(Reminder a, Reminder c) {
      final x = ReminderTime.dueInstant(a);
      final y = ReminderTime.dueInstant(c);
      if (x == null || y == null) return c.createdAt.compareTo(a.createdAt);
      return x.compareTo(y);
    }

    if (b == Bucket.completed) {
      list.sort((a, c) => (c.completedAt ?? c.createdAt).compareTo(a.completedAt ?? a.createdAt));
    } else {
      list.sort(byDue);
    }
    return list;
  }

  /// Title and note search, across every list.
  List<Reminder> search(String q) {
    final query = q.trim().toLowerCase();
    if (query.isEmpty) return const [];
    return reminders
        .where((r) => r.title.toLowerCase().contains(query) || r.note.toLowerCase().contains(query))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'\s+'), '');

  /// An open reminder with the same title and the same date and time.
  Reminder? findDuplicate(String title, LocalDateTime? due, {String? exceptId}) {
    for (final r in reminders) {
      if (r.id == exceptId || r.isDone) continue;
      if (_norm(r.title) == _norm(title) && r.due == due) return r;
    }
    return null;
  }

  // ---------------------------------------------------------------- alerts

  AlertInfo alertInfo(Reminder r) {
    if (r.isDone) return const AlertInfo(AlertState.done);
    final at = ReminderTime.nextAlert(r);
    if (at == null) {
      final wantsLead = r.alertMode != AlertMode.none && r.alertMode != AlertMode.custom;
      if (wantsLead && (r.due == null || !r.due!.hasTime)) return const AlertInfo(AlertState.needsTime);
      return const AlertInfo(AlertState.noAlert);
    }
    if (!at.isAfter(now())) return AlertInfo(AlertState.passed, at);
    if (!notificationsAllowed) return AlertInfo(AlertState.notificationsOff, at);
    return AlertInfo(AlertState.scheduled, at);
  }

  /// Cancels the pending notification and schedules at most one new one.
  Future<void> _reschedule(Reminder r) async {
    await notifier.cancel(r.notificationId);
    final at = ReminderTime.nextAlert(r);
    if (at == null || !at.isAfter(now()) || !notificationsAllowed) return;
    await notifier.schedule(
      id: r.notificationId,
      at: at,
      content: contentBuilder(r, prefs),
      payload: r.id,
    );
  }

  Future<bool> requestNotificationPermission() async {
    notificationsAllowed = await notifier.requestPermission();
    await resyncAll();
    notifyListeners();
    return notificationsAllowed;
  }

  /// Call when returning from system Settings.
  Future<void> refreshPermission() async {
    final was = notificationsAllowed;
    notificationsAllowed = await notifier.isPermissionGranted();
    if (was != notificationsAllowed) await resyncAll();
    notifyListeners();
  }

  // ---------------------------------------------------------------- edits

  int _nextNotificationId() {
    var max = 0;
    for (final r in reminders) {
      if (r.notificationId > max) max = r.notificationId;
    }
    return max + 1;
  }

  Reminder newReminder({required String title, String? sourceId}) => Reminder(
        id: _uuid.v4(),
        title: title,
        timeZone: deviceZone,
        createdAt: now().toUtc(),
        notificationId: 0,
        sourceId: sourceId,
        alertMode: prefs.defaultAlert,
      );

  Source newSource(SourceKind kind, {String text = '', String? imagePath}) => Source(
        id: _uuid.v4(),
        kind: kind,
        text: text,
        imagePath: imagePath,
        createdAt: now().toUtc(),
      );

  /// Saves new reminders (and their source). Alerts are scheduled only now,
  /// never during review.
  Future<List<Reminder>> saveNew(List<Reminder> items, {Source? source}) async {
    if (source != null && !data.sources.any((s) => s.id == source.id)) {
      if (prefs.retention == SourceRetention.textOnly && source.imagePath != null) {
        await _deleteFile(source.imagePath!);
        source
          ..imagePath = null
          ..imageRemoved = true;
      }
      data.sources.add(source);
    }
    final saved = <Reminder>[];
    for (final r in items) {
      final withId = Reminder.fromJson({...r.toJson(), 'notificationId': _nextNotificationId()});
      reminders.add(withId);
      saved.add(withId);
    }
    await _persist();
    for (final r in saved) {
      await _reschedule(r);
    }
    return saved;
  }

  /// Replaces a reminder after an edit. A changed deadline or alert clears
  /// any snooze and leaves exactly one pending alert.
  Future<void> update(Reminder edited) async {
    final i = reminders.indexWhere((r) => r.id == edited.id);
    if (i < 0) return;
    final old = reminders[i];
    if (old.due != edited.due ||
        old.alertMode != edited.alertMode ||
        old.customAlert != edited.customAlert) {
      edited.snoozedUntil = null;
    }
    reminders[i] = edited;
    await _persist();
    await _reschedule(edited);
  }

  Future<void> markDone(String id) async {
    final r = byId(id);
    if (r == null) return;
    applyDone(r, now());
    await notifier.cancel(r.notificationId);
    if (prefs.retention == SourceRetention.deleteWhenDone) await _applyRetention();
    await _persist();
  }

  Future<void> reopen(String id) async {
    final r = byId(id);
    if (r == null) return;
    r
      ..status = ReminderStatus.open
      ..completedAt = null
      ..snoozedUntil = null;
    await _persist();
    await _reschedule(r);
  }

  /// Moves only the alert; the deadline stays.
  Future<void> snooze(String id, Duration by) async {
    final r = byId(id);
    if (r == null) return;
    applySnooze(r, now(), by);
    await _persist();
    await _reschedule(r);
  }

  Future<void> delete(String id) async {
    final r = byId(id);
    if (r == null) return;
    await notifier.cancel(r.notificationId);
    reminders.remove(r);
    // Drop a source nobody points to any more.
    final sid = r.sourceId;
    if (sid != null && !reminders.any((x) => x.sourceId == sid)) {
      final s = data.sources.where((s) => s.id == sid).toList();
      for (final src in s) {
        if (src.imagePath != null) await _deleteFile(src.imagePath!);
        data.sources.remove(src);
      }
    }
    await _persist();
  }

  /// Keeps the reminder and its text, deletes the stored screenshot.
  Future<void> removeSourceImage(String sourceId) async {
    for (final s in data.sources) {
      if (s.id == sourceId && s.imagePath != null) {
        await _deleteFile(s.imagePath!);
        s
          ..imagePath = null
          ..imageRemoved = true;
      }
    }
    await _persist();
  }

  Future<void> deleteAllSourceImages() async {
    for (final s in data.sources) {
      if (s.imagePath != null) {
        await _deleteFile(s.imagePath!);
        s
          ..imagePath = null
          ..imageRemoved = true;
      }
    }
    await _persist();
  }

  int get storedImageCount => data.sources.where((s) => s.imagePath != null).length;

  Future<void> updatePrefs(void Function(Preferences p) change) async {
    change(prefs);
    await _applyRetention();
    await _persist();
    // Preview text may have changed.
    await resyncAll();
  }

  Future<void> _applyRetention() async {
    for (final s in data.sources) {
      if (s.imagePath == null) continue;
      final linked = reminders.where((r) => r.sourceId == s.id).toList();
      final drop = switch (prefs.retention) {
        SourceRetention.keep => false,
        SourceRetention.textOnly => true,
        SourceRetention.deleteWhenDone => linked.isNotEmpty && linked.every((r) => r.isDone),
      };
      if (drop) {
        await _deleteFile(s.imagePath!);
        s
          ..imagePath = null
          ..imageRemoved = true;
      }
    }
  }

  Future<void> _deleteFile(String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> sendTestNotification() async {
    final r = newReminder(title: 'Chit test');
    await notifier.showNow(id: 999999, content: contentBuilder(r, prefs), payload: '');
  }
}

// Shared by the app and the background notification-action handler.

void applyDone(Reminder r, DateTime now) {
  r
    ..status = ReminderStatus.done
    ..completedAt = now.toUtc()
    ..snoozedUntil = null;
}

void applySnooze(Reminder r, DateTime now, Duration by) {
  r.snoozedUntil = now.toUtc().add(by);
}
