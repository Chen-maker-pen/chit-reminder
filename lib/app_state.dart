import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'data/reminder_store.dart';
import 'extraction/task_extractor.dart';
import 'extraction/text_recognizer.dart';
import 'l10n/strings.dart';
import 'models/models.dart';
import 'services/assistant.dart';
import 'services/buddy_service.dart';
import 'services/insights.dart';
import 'services/notification_service.dart';
import 'services/reminder_time.dart';
import 'services/share_codec.dart';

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
    this.contentBuilder = S.notificationContent,
    this.assistant = const LocalAssistant(),
    DateTime Function()? clock,
    this.onChanged,
    BuddyService? buddy,
  })  : now = clock ?? DateTime.now,
        buddy = buddy ?? DisabledBuddyService();

  /// Study buddy (Firebase when configured).
  final BuddyService buddy;

  /// What buddies see: counts only.
  BuddyProgress get buddyProgress => BuddyProgress(
        doneToday: doneTodayCount,
        leftToday: todayBrief.total,
        streak: streakDays,
        weekTotal: recap.total,
      );

  /// Sends the current counts to buddies (no-op when signed out).
  Future<void> publishProgress() => buddy.publish(buddyProgress);

  /// Answers Ask Chit questions.
  final Assistant assistant;

  /// Called after every saved change (keeps the home-screen widget fresh).
  final void Function(AppState app)? onChanged;

  // Notification ids: the alert itself uses notificationId; the others are
  // offset so each reminder has its own prep and check-in slot.
  static int prepId(Reminder r) => 100000 + r.notificationId;
  static int checkInId(Reminder r) => 200000 + r.notificationId;
  static const briefBaseId = 900000;
  static const recapId = 910000;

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
    await scheduleAssistant();
  }

  Future<void> _persist() async {
    await store.save(data);
    notifyListeners();
    onChanged?.call(this);
    unawaited(publishProgress());
  }

  /// Saves and refreshes the daily brief (its text depends on every reminder).
  Future<void> _persistAndBrief() async {
    await _persist();
    await scheduleAssistant();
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

  /// When the early "maybe start tonight?" nudge goes out: 8 PM two days
  /// before (one day before for deadlines closer than three days).
  DateTime? prepTime(Reminder r) {
    final d = r.due;
    if (d == null || !r.prep || !prefs.prepReminders || r.isDone) return null;
    final due = ReminderTime.dueInstant(r)!;
    final daysLeft = due.difference(now()).inHours / 24;
    if (daysLeft < 1.2) return null;
    final back = daysLeft >= 3 ? 2 : 1;
    final at = ReminderTime.at(LocalDateTime(d.year, d.month, d.day - back, 20, 0), r.timeZone).toUtc();
    final alert = ReminderTime.nextAlert(r);
    if (!at.isAfter(now()) || (alert != null && !at.isBefore(alert))) return null;
    return at;
  }

  /// "Still on for this?" at the deadline, when the alert came earlier.
  DateTime? checkInTime(Reminder r) {
    final d = r.due;
    if (d == null || !d.hasTime || !prefs.checkIns || r.isDone) return null;
    final lead = r.alertMode.leadTime;
    if (r.alertMode == AlertMode.none || lead == Duration.zero) return null;
    final at = ReminderTime.dueInstant(r)!;
    return at.isAfter(now()) ? at : null;
  }

  /// Cancels the pending notifications of [r] and schedules at most one of
  /// each kind again.
  Future<void> _reschedule(Reminder r) async {
    await notifier.cancel(r.notificationId);
    await notifier.cancel(prepId(r));
    await notifier.cancel(checkInId(r));
    if (!notificationsAllowed) return;
    final at = ReminderTime.nextAlert(r);
    if (at != null && at.isAfter(now())) {
      await notifier.schedule(id: r.notificationId, at: at, content: contentBuilder(r, prefs), payload: r.id);
    }
    final prep = prepTime(r);
    if (prep != null) {
      await notifier.schedule(id: prepId(r), at: prep, content: S.prepContent(r, prefs), payload: r.id);
    }
    final check = checkInTime(r);
    if (check != null) {
      await notifier.schedule(id: checkInId(r), at: check, content: S.checkInContent(r, prefs), payload: r.id);
    }
  }

  /// Morning briefs for the next week and the Sunday recap. Their text is
  /// worked out now, so this runs after every change.
  Future<void> scheduleAssistant() async {
    for (var i = 0; i < 7; i++) {
      await notifier.cancel(briefBaseId + i);
    }
    await notifier.cancel(recapId);
    if (!notificationsAllowed) return;
    final t = ReminderTime.inZone(now().toUtc(), deviceZone);
    if (prefs.dailyBrief) {
      for (var i = 0; i < 7; i++) {
        final day = DateTime(t.year, t.month, t.day + i);
        final at = ReminderTime.at(
                LocalDateTime(day.year, day.month, day.day, prefs.briefHour, prefs.briefMinute), deviceZone)
            .toUtc();
        if (!at.isAfter(now())) continue;
        final b = briefFor(reminders, day, at, deviceZone);
        await notifier.schedule(id: briefBaseId + i, at: at, content: S.briefContent(b, prefs), payload: 'brief');
      }
    }
    if (prefs.weeklyRecap) {
      final daysToSunday = (7 - t.weekday) % 7;
      var sunday = DateTime(t.year, t.month, t.day + daysToSunday);
      var at = ReminderTime.at(LocalDateTime(sunday.year, sunday.month, sunday.day, 19, 0), deviceZone).toUtc();
      if (!at.isAfter(now())) {
        sunday = DateTime(sunday.year, sunday.month, sunday.day + 7);
        at = ReminderTime.at(LocalDateTime(sunday.year, sunday.month, sunday.day, 19, 0), deviceZone).toUtc();
      }
      await notifier.schedule(id: recapId, at: at, content: S.recapContent(prefs), payload: 'recap');
    }
  }

  // ---------------------------------------------------------------- insights

  int get streakDays => streak(data.completions, now().toUtc(), deviceZone);
  int get doneTodayCount => doneToday(data.completions, now().toUtc(), deviceZone);
  WeekRecap get recap => weekRecap(data.completions, reminders, now().toUtc(), deviceZone);
  BriefSummary get todayBrief {
    final t = ReminderTime.inZone(now().toUtc(), deviceZone);
    return briefFor(reminders, DateTime(t.year, t.month, t.day), now().toUtc(), deviceZone);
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
    await _persistAndBrief();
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
    await _persistAndBrief();
    await _reschedule(edited);
  }

  /// What [markDone] changed, so the snackbar's Undo can put it back.
  Map<String, Object?>? _undoBefore;
  String? _undoCopyId;

  /// Marks done. A repeating reminder moves on to its next date and a done
  /// copy is kept for history. Returns the cheer to show (or null).
  Future<String?> markDone(String id) async {
    final r = byId(id);
    if (r == null || r.isDone) return null;
    final at = now();
    final due = ReminderTime.dueInstant(r);
    data.completions.add(Completion(at.toUtc(), onTime: due == null || !at.isAfter(due), title: r.title));
    _undoBefore = r.toJson();
    _undoCopyId = null;
    await notifier.cancel(r.notificationId);
    await notifier.cancel(prepId(r));
    await notifier.cancel(checkInId(r));

    if (r.repeat != Repeat.none && r.due != null) {
      final copy = Reminder.fromJson({
        ...r.toJson(),
        'id': _uuid.v4(),
        'repeat': Repeat.none.name,
        'notificationId': _nextNotificationId(),
      });
      applyDone(copy, at);
      reminders.add(copy);
      _undoCopyId = copy.id;
      // Next date that is still ahead.
      var next = r.due!;
      do {
        next = next.withDate(r.repeat.next(next.dateOnly));
      } while (ReminderTime.at(next, r.timeZone).isBefore(at) && next.year < at.year + 2);
      r
        ..due = next
        ..snoozedUntil = null;
      await _persistAndBrief();
      await _reschedule(r);
    } else {
      applyDone(r, at);
      if (prefs.retention == SourceRetention.deleteWhenDone) await _applyRetention();
      await _persistAndBrief();
    }
    if (!prefs.celebrate) return null;
    return cheerKey(doneTodayCount: doneTodayCount, leftToday: todayBrief.total);
  }

  Future<void> undoLastDone() async {
    final before = _undoBefore;
    if (before == null) return;
    final restored = Reminder.fromJson(before);
    final i = reminders.indexWhere((r) => r.id == restored.id);
    if (i >= 0) reminders[i] = restored;
    if (_undoCopyId != null) reminders.removeWhere((r) => r.id == _undoCopyId);
    if (data.completions.isNotEmpty) data.completions.removeLast();
    _undoBefore = null;
    await _persistAndBrief();
    await _reschedule(restored);
  }

  /// Edit only this occurrence of a repeating reminder: [edited] becomes a
  /// one-off and the series moves on to its next date.
  Future<void> updateOnlyThis(Reminder series, Reminder edited) async {
    final oneOff = Reminder.fromJson({
      ...edited.toJson(),
      'id': _uuid.v4(),
      'repeat': Repeat.none.name,
      'notificationId': _nextNotificationId(),
      'snoozedUntil': null,
    });
    reminders.add(oneOff);
    final s = byId(series.id)!;
    if (s.due != null) {
      s
        ..due = s.due!.withDate(s.repeat.next(s.due!.dateOnly))
        ..snoozedUntil = null;
    }
    await _persistAndBrief();
    await _reschedule(oneOff);
    await _reschedule(s);
  }

  Future<void> reopen(String id) async {
    final r = byId(id);
    if (r == null) return;
    r
      ..status = ReminderStatus.open
      ..completedAt = null
      ..snoozedUntil = null;
    await _persistAndBrief();
    await _reschedule(r);
  }

  /// Moves only the alert; the deadline stays.
  Future<void> snooze(String id, Duration by) async {
    final r = byId(id);
    if (r == null) return;
    applySnooze(r, now(), by);
    await _persistAndBrief();
    await _reschedule(r);
  }

  Future<void> delete(String id) async {
    final r = byId(id);
    if (r == null) return;
    await notifier.cancel(r.notificationId);
    await notifier.cancel(prepId(r));
    await notifier.cancel(checkInId(r));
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
    await _persistAndBrief();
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

  /// A reminder a friend shared, saved as a new reminder of ours.
  Future<Reminder> importShared(SharedReminder shared) async {
    final r = newReminder(title: shared.title)
      ..note = shared.note
      ..location = shared.location
      ..due = shared.due
      ..repeat = shared.repeat
      ..prep = shared.prep
      ..timeZone = shared.timeZone ?? deviceZone;
    final saved = await saveNew([r], source: null);
    return saved.single;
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
