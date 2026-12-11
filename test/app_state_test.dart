import 'package:chit_reminder/app_state.dart';
import 'package:chit_reminder/data/reminder_store.dart';
import 'package:chit_reminder/extraction/text_recognizer.dart';
import 'package:chit_reminder/l10n/strings.dart';
import 'package:chit_reminder/models/models.dart';
import 'package:chit_reminder/services/notification_service.dart';
import 'package:chit_reminder/services/reminder_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

void main() {
  tzdata.initializeTimeZones();

  // 9 Dec 2026, 10:00 in Kuala Lumpur (UTC+8).
  var now = DateTime.utc(2026, 12, 9, 2, 0);
  late FakeNotifier notifier;
  late MemoryReminderStore store;
  late AppState app;

  Future<AppState> make({bool granted = true}) async {
    notifier = FakeNotifier()..granted = granted;
    store = MemoryReminderStore();
    final a = AppState(
      store: store,
      notifier: notifier,
      recognizer: SampleTextRecognizer(delay: Duration.zero),
      deviceZone: 'Asia/Kuala_Lumpur',
      contentBuilder: S.notificationContent,
      clock: () => now,
    );
    await a.load();
    return a;
  }

  Reminder lab(AppState a, {AlertMode alert = AlertMode.min15}) => a.newReminder(title: 'Lab တက်ရန်')
    ..due = const LocalDateTime(2026, 12, 10, 9, 0)
    ..alertMode = alert;

  setUp(() async {
    now = DateTime.utc(2026, 12, 9, 2, 0);
    app = await make();
  });

  test('saving schedules exactly one alert at due minus lead time', () async {
    final r = (await app.saveNew([lab(app)])).single;
    expect(notifier.pending, hasLength(1));
    // 10 Dec 09:00 MYT = 01:00 UTC; minus 15 min.
    expect(notifier.pending[r.notificationId]!.$1, DateTime.utc(2026, 12, 10, 0, 45));
    expect(app.alertInfo(r).state, AlertState.scheduled);
  });

  test('scenario 4: notifications off still saves, and says no alert will show', () async {
    app = await make(granted: false);
    final r = (await app.saveNew([lab(app)])).single;
    expect(app.reminders, hasLength(1));
    expect(notifier.pending, isEmpty);
    expect(app.alertInfo(r).state, AlertState.notificationsOff);

    // Allowing later schedules it.
    notifier.granted = true;
    await app.refreshPermission();
    expect(notifier.pending, hasLength(1));
  });

  test('editing the time cancels the old alert and schedules one new one', () async {
    final r = (await app.saveNew([lab(app)])).single;
    final edited = r.copy()..due = const LocalDateTime(2026, 12, 10, 14, 0);
    await app.update(edited);
    expect(notifier.cancelled, contains(r.notificationId));
    expect(notifier.pending, hasLength(1));
    expect(notifier.pending[r.notificationId]!.$1, DateTime.utc(2026, 12, 10, 5, 45));
  });

  test('done and delete cancel the pending alert', () async {
    final a = (await app.saveNew([lab(app)])).single;
    final b = (await app.saveNew([lab(app)..title = 'Report'])).single;
    await app.markDone(a.id);
    expect(notifier.pending.containsKey(a.notificationId), isFalse);
    expect(app.byId(a.id)!.isDone, isTrue);
    await app.delete(b.id);
    expect(notifier.pending, isEmpty);
    expect(app.byId(b.id), isNull);
  });

  test('reopen schedules again', () async {
    final a = (await app.saveNew([lab(app)])).single;
    await app.markDone(a.id);
    await app.reopen(a.id);
    expect(notifier.pending, hasLength(1));
  });

  test('snooze moves only the alert, not the deadline', () async {
    final r = (await app.saveNew([lab(app)])).single;
    now = DateTime.utc(2026, 12, 10, 0, 45);
    await app.snooze(r.id, const Duration(minutes: 10));
    final after = app.byId(r.id)!;
    expect(after.due, const LocalDateTime(2026, 12, 10, 9, 0));
    expect(notifier.pending[r.notificationId]!.$1, DateTime.utc(2026, 12, 10, 0, 55));
    expect(notifier.pending, hasLength(1));
  });

  test('changing the deadline clears a snooze', () async {
    final r = (await app.saveNew([lab(app)])).single;
    await app.snooze(r.id, const Duration(minutes: 10));
    await app.update(app.byId(r.id)!.copy()..due = const LocalDateTime(2026, 12, 11, 9, 0));
    expect(app.byId(r.id)!.snoozedUntil, isNull);
  });

  test('a date with no time gets no alert until a time is chosen', () async {
    final r = (await app.saveNew([app.newReminder(title: 'Report')..due = const LocalDateTime(2026, 12, 11)])).single;
    expect(notifier.pending, isEmpty);
    expect(app.alertInfo(r).state, AlertState.needsTime);
  });

  test('a no-date task can still have a custom alert', () async {
    final r = (await app.saveNew([
      app.newReminder(title: 'Report တင်ရန်')
        ..alertMode = AlertMode.custom
        ..customAlert = const LocalDateTime(2026, 12, 9, 20, 0),
    ]))
        .single;
    expect(app.bucket(r), Bucket.noDate);
    expect(notifier.pending[r.notificationId]!.$1, DateTime.utc(2026, 12, 9, 12, 0));
  });

  test('buckets: overdue, today, upcoming, no date, completed', () async {
    final items = await app.saveNew([
      app.newReminder(title: 'old')..due = const LocalDateTime(2026, 12, 9, 8, 0),
      app.newReminder(title: 'today')..due = const LocalDateTime(2026, 12, 9, 18, 0),
      app.newReminder(title: 'later')..due = const LocalDateTime(2026, 12, 12, 9, 0),
      app.newReminder(title: 'none'),
    ]);
    await app.markDone(items[3].id);
    expect(app.inBucket(Bucket.overdue).map((r) => r.title), ['old']);
    expect(app.inBucket(Bucket.today).map((r) => r.title), ['today']);
    expect(app.inBucket(Bucket.upcoming).map((r) => r.title), ['later']);
    expect(app.inBucket(Bucket.completed).map((r) => r.title), ['none']);
  });

  test('time zone is stored per reminder and the instant stays fixed', () async {
    final r = (await app.saveNew([lab(app, alert: AlertMode.atTime)])).single;
    expect(r.timeZone, 'Asia/Kuala_Lumpur');
    // The phone moves to Yangon (UTC+6:30): same instant, earlier wall clock.
    app.deviceZone = 'Asia/Yangon';
    final due = ReminderTime.dueInstant(r)!;
    final local = ReminderTime.inZone(due, app.deviceZone);
    expect(local.hour, 7);
    expect(local.minute, 30);
    expect(notifier.pending[r.notificationId]!.$1, DateTime.utc(2026, 12, 10, 1, 0));
  });

  test('duplicates match the same title and date/time', () async {
    await app.saveNew([lab(app)]);
    expect(app.findDuplicate('lab  တက်ရန်', const LocalDateTime(2026, 12, 10, 9, 0)), isNotNull);
    expect(app.findDuplicate('Lab တက်ရန်', const LocalDateTime(2026, 12, 10, 10, 0)), isNull);
  });

  test('search looks at title and note, including completed', () async {
    final r = (await app.saveNew([lab(app)..note = 'ID card ယူခဲ့ပါ'])).single;
    await app.markDone(r.id);
    expect(app.search('id card'), hasLength(1));
    expect(app.search('report'), isEmpty);
  });

  test('data survives a restart (reload from the store)', () async {
    final src = app.newSource(SourceKind.pastedText, text: 'hello');
    await app.saveNew([lab(app)..sourceId = src.id], source: src);
    final again = AppState(
      store: store,
      notifier: notifier,
      recognizer: SampleTextRecognizer(),
      deviceZone: 'Asia/Kuala_Lumpur',
      contentBuilder: S.notificationContent,
      clock: () => now,
    );
    await again.load();
    expect(again.reminders.single.title, 'Lab တက်ရန်');
    expect(again.sourceOf(again.reminders.single)!.text, 'hello');
  });

  test('notification preview hides the title when asked', () async {
    final r = lab(app);
    final shown = S.notificationContent(r, Preferences(language: AppLanguage.english));
    expect(shown.title, 'Lab တက်ရန်');
    final hidden = S.notificationContent(
        r, Preferences(language: AppLanguage.english, preview: NotificationPreview.generic));
    expect(hidden.title, 'Reminder due');
    expect(hidden.body, isNot(contains('Lab')));
  });

  test('every English string has a Myanmar translation', () {
    final missing = S.englishKeys.toSet().difference(S.myanmarKeys.toSet())
      ..removeAll(['appName', 'lang_english', 'lang_myanmar', 'previewTitle', 'crop', 'tzLabel', 'detailTitle']);
    expect(missing, isEmpty);
  });
}
