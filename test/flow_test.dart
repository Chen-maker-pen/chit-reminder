// End-to-end: Today → Add → Screenshot (sample) → Review → Save → alert →
// Done, plus the four scenarios in requirements section 7.

import 'package:chit_reminder/app_state.dart';
import 'package:chit_reminder/data/reminder_store.dart';
import 'package:chit_reminder/extraction/text_recognizer.dart';
import 'package:chit_reminder/l10n/strings.dart';
import 'package:chit_reminder/main.dart';
import 'package:chit_reminder/models/models.dart';
import 'package:chit_reminder/services/notification_service.dart';
import 'package:chit_reminder/services/reminder_time.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

void main() {
  tzdata.initializeTimeZones();

  late FakeNotifier notifier;
  late AppState app;

  // Wednesday 9 Dec 2026, 10:00 UTC; the phone is set to UTC.
  final now = DateTime.utc(2026, 12, 9, 10);

  Future<void> start(WidgetTester tester, {bool granted = true}) async {
    tester.view.physicalSize = const Size(1080, 7000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    notifier = FakeNotifier()..granted = granted;
    app = AppState(
      store: MemoryReminderStore(),
      notifier: notifier,
      recognizer: SampleTextRecognizer(delay: Duration.zero),
      deviceZone: 'UTC',
      contentBuilder: S.notificationContent,
      clock: () => now,
    );
    await app.load();
    await app.updatePrefs((p) => p.language = AppLanguage.english);
    await tester.pumpWidget(ChitApp(state: app));
    await tester.pumpAndSettle();
  }

  Future<void> openSample(WidgetTester tester, String label) async {
    await tester.tap(find.text('Add').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text(label), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read text'));
    await tester.pumpAndSettle();
    expect(find.text('Review'), findsOneWidget);
  }

  Future<void> tapSave(WidgetTester tester) async {
    final save = find.byKey(const Key('review-save'));
    expect(tester.widget<ButtonStyleButton>(save).onPressed, isNotNull, reason: 'Save should be enabled');
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  testWidgets('first use shows the empty state', (tester) async {
    await start(tester);
    expect(find.text('Hi! I\'m Chit, your reminder buddy'), findsOneWidget);
  });

  testWidgets('scenario 3 + full flow: two tasks, keep one, save, alert, Done', (tester) async {
    await start(tester);
    await openSample(tester, 'Two tasks (lab + report)');

    expect(find.textContaining('Lab တက်ရန်'), findsWidgets);
    expect(find.textContaining('Report တင်ရန်'), findsWidgets);
    expect(find.text('When was this message sent?'), findsOneWidget);

    // Confirm the message was sent today.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Today'));
    await tester.pumpAndSettle();

    // Keep only the Report.
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    await tapSave(tester);

    expect(find.text('Saved! I\'ll remind you.'), findsOneWidget);
    expect(app.reminders, hasLength(1));
    final r = app.reminders.single;
    expect(r.title, 'Report တင်ရန်');
    // Friday 11 Dec 17:00, alert 15 minutes before.
    expect(notifier.pending[r.notificationId]!.$1, DateTime.utc(2026, 12, 11, 16, 45));
    expect(find.textContaining('Alert set'), findsOneWidget);

    // The notification's Done action.
    await app.markDone(r.id);
    await tester.pumpAndSettle();
    expect(notifier.pending.keys.where((k) => k < 100000), isEmpty);

    await tester.tap(find.text('Back to Today'));
    await tester.pumpAndSettle();
    expect(find.text('Done today (1)'), findsOneWidget);
  });

  testWidgets('AM/PM must be chosen for "၉ နာရီ"', (tester) async {
    await start(tester);
    await openSample(tester, 'Two tasks (lab + report)');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Today'));
    await tester.pumpAndSettle();
    expect(find.text('Answer the questions above to save'), findsOneWidget);
    await tester.tap(find.textContaining('AM (morning)'));
    await tester.pumpAndSettle();
    await tapSave(tester);
    expect(find.text('Saved 2 reminders. I\'ll remind you.'), findsOneWidget);
    final lab = app.reminders.firstWhere((r) => r.title.startsWith('Lab'));
    expect(lab.due!.hour, 9);
    expect(lab.due!.day, 10);
    expect(lab.note, contains('ID card'));
  });

  testWidgets('"yesterday" moves tomorrow and Friday-relative dates', (tester) async {
    await start(tester);
    await openSample(tester, 'Two tasks (lab + report)');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Yesterday'));
    await tester.pumpAndSettle();
    // Sent on the 8th, so "tomorrow" is the 9th; 9 PM is still ahead.
    await tester.tap(find.textContaining('PM (evening)'));
    await tester.pumpAndSettle();
    await tapSave(tester);
    final lab = app.reminders.firstWhere((r) => r.title.startsWith('Lab'));
    expect(lab.due!.day, 9);
    expect(lab.due!.hour, 21);
    expect(app.sourceOf(lab)!.sentOn, DateTime(2026, 12, 8));
  });

  testWidgets('a past time blocks saving until fixed', (tester) async {
    await start(tester);
    await openSample(tester, 'Two tasks (lab + report)');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Yesterday'));
    await tester.pumpAndSettle();
    // 9 AM on the 9th is already over at 10:00.
    await tester.tap(find.textContaining('AM (morning)'));
    await tester.pumpAndSettle();
    expect(find.text('This date has already passed. Change the date or time.'), findsOneWidget);
    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('review-save'))).onPressed, isNull);
  });

  testWidgets('scenario 2: unclear date, pick the right one', (tester) async {
    await start(tester);
    await openSample(tester, 'Unclear date (03/04)');
    expect(find.textContaining('can mean two dates'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Sat, 3 Apr 2027'));
    await tester.pumpAndSettle();
    await tapSave(tester);
    expect(app.reminders.single.due!.month, 4);
  });

  testWidgets('scenario 1: clear date and time saves without questions', (tester) async {
    await start(tester);
    await openSample(tester, 'Clear date and time');
    expect(find.text('When was this message sent?'), findsNothing);
    await tapSave(tester);
    final r = app.reminders.single;
    expect(r.title, 'Assignment 2 တင်ရန်');
    expect(ReminderTime.dueInstant(r), DateTime.utc(2026, 12, 20, 23, 59));
  });

  testWidgets('scenario 4: notifications off, saved but no alert', (tester) async {
    await start(tester, granted: false);
    expect(find.text('Notifications are off'), findsOneWidget);
    await openSample(tester, 'Clear date and time');
    await tapSave(tester);
    expect(find.text('Saved! I\'ll remind you.'), findsOneWidget);
    expect(find.text('Saved · Notifications off, no alert will show'), findsOneWidget);
    expect(find.text('Notifications are off'), findsOneWidget);
    expect(notifier.pending.keys.where((k) => k < 100000), isEmpty);
  });

  testWidgets('duplicate screenshot offers to update the old reminder', (tester) async {
    await start(tester);
    await openSample(tester, 'Clear date and time');
    await tapSave(tester);
    await tester.tap(find.text('Back to Today'));
    await tester.pumpAndSettle();
    await openSample(tester, 'Clear date and time');
    expect(find.text('You already have a similar reminder'), findsOneWidget);
    await tester.tap(find.text('Update the old one'));
    await tester.pumpAndSettle();
    await tapSave(tester);
    expect(app.reminders, hasLength(1));
  });

  testWidgets('unreadable picture offers paste and manual entry', (tester) async {
    await start(tester);
    await tester.tap(find.text('Add').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Unreadable picture'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Unreadable picture'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read text'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn\'t read this picture'), findsOneWidget);
    expect(find.text('Write manually'), findsOneWidget);
  });

  testWidgets('Myanmar UI', (tester) async {
    await start(tester);
    await app.updatePrefs((p) => p.language = AppLanguage.myanmar);
    await tester.pumpAndSettle();
    expect(find.text('မင်္ဂလာပါ! ကျွန်တော် Chit ပါ၊ သင့်ရဲ့ သတိပေးသူငယ်ချင်း'), findsOneWidget);
    expect(find.text('ဆက်တင်'), findsOneWidget);
  });
}
