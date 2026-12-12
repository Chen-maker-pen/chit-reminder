// Renders every screen and state to PNG for the UI preview.
// Run:  flutter test --update-goldens screenshots/screens_test.dart
// Images land in screenshots/out/.

import 'dart:io';

import 'package:chit_reminder/app_state.dart';
import 'package:chit_reminder/data/reminder_store.dart';
import 'package:chit_reminder/extraction/text_recognizer.dart';
import 'package:chit_reminder/l10n/strings.dart';
import 'package:chit_reminder/main.dart';
import 'package:chit_reminder/models/models.dart';
import 'package:chit_reminder/screens/add_screen.dart';
import 'package:chit_reminder/screens/detail_screen.dart';
import 'package:chit_reminder/screens/edit_screen.dart';
import 'package:chit_reminder/screens/preview_screen.dart';
import 'package:chit_reminder/screens/review_screen.dart';
import 'package:chit_reminder/services/notification_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    final bytes = File(p).readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

void main() {
  tzdata.initializeTimeZones();
  const fonts = '/opt/flutter/bin/cache/artifacts/material_fonts';

  setUpAll(() async {
    await _loadFont('Roboto', [
      '$fonts/Roboto-Regular.ttf',
      '$fonts/Roboto-Medium.ttf',
      '$fonts/Roboto-Bold.ttf',
    ]);
    await _loadFont('MaterialIcons', ['$fonts/MaterialIcons-Regular.otf']);
    await _loadFont('NotoSansMyanmar', [
      'screenshots/NotoSansMyanmar-Regular.ttf',
      'screenshots/NotoSansMyanmar-SemiBold.ttf',
    ]);
  });

  // Saturday 12 Dec 2026, 10:00 in Kuala Lumpur.
  var now = DateTime.utc(2026, 12, 12, 2, 0);
  late AppState app;
  late FakeNotifier notifier;

  Future<void> boot(WidgetTester tester, bool myanmar,
      {bool granted = true, Duration ocrDelay = Duration.zero, bool tall = false}) async {
    // Drawn shadows instead of the test framework's black outlines.
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    // Phone size; "tall" shows a whole scrolling screen in one picture.
    tester.view.physicalSize = Size(824, tall ? 3400 : 1830);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    now = DateTime.utc(2026, 12, 12, 2, 0);
    notifier = FakeNotifier()..granted = granted;
    app = AppState(
      store: MemoryReminderStore(),
      notifier: notifier,
      recognizer: SampleTextRecognizer(delay: ocrDelay),
      deviceZone: 'Asia/Kuala_Lumpur',
      contentBuilder: S.notificationContent,
      clock: () => now,
    );
    await app.load();
    app.prefs.language = myanmar ? AppLanguage.myanmar : AppLanguage.english;
  }

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(ChitApp(state: app, fontFallback: const ['NotoSansMyanmar']));
    await tester.pumpAndSettle();
  }

  Future<void> push(WidgetTester tester, Widget screen) async {
    navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => screen));
    await tester.pumpAndSettle();
  }

  Future<void> tab(WidgetTester tester, int i) async {
    await tester.tap(find.byType(NavigationDestination).at(i));
    await tester.pumpAndSettle();
  }

  Future<void> snap(String name) =>
      expectLater(find.byType(ChitApp), matchesGoldenFile('out/$name.png'));

  /// Typical data: one overdue, two today, a few later, one undated, one done.
  Future<void> seed() async {
    final src = app.newSource(SourceKind.screenshot,
        text: sampleChats.firstWhere((s) => s.id == 'two').text)
      ..sentOn = DateTime(2026, 12, 12)
      ..sentOnConfirmed = true;
    final items = await app.saveNew([
      app.newReminder(title: 'Library book ပြန်အပ်ရန်')
        ..due = const LocalDateTime(2026, 12, 11, 17, 0)
        ..alertMode = AlertMode.hour1,
      app.newReminder(title: 'Lab တက်ရန်', sourceId: src.id)
        ..due = const LocalDateTime(2026, 12, 12, 14, 0)
        ..note = 'ID card ယူခဲ့ပါ'
        ..location = 'Block B2'
        ..alertMode = AlertMode.min15,
      app.newReminder(title: 'အမေ့ဆီ ဖုန်းဆက်ရန်')
        ..due = const LocalDateTime(2026, 12, 12, 20, 0)
        ..alertMode = AlertMode.atTime,
      app.newReminder(title: 'Report တင်ရန်', sourceId: src.id)
        ..due = const LocalDateTime(2026, 12, 18, 17, 0)
        ..alertMode = AlertMode.day1,
      app.newReminder(title: 'Assignment 2 တင်ရန်')
        ..due = const LocalDateTime(2026, 12, 20, 23, 59)
        ..note = 'PDF နဲ့ပဲ တင်ပါ'
        ..alertMode = AlertMode.hour1,
      app.newReminder(title: 'Shift change')
        ..due = const LocalDateTime(2026, 12, 13, 14, 0)
        ..location = 'Block B2'
        ..alertMode = AlertMode.hour1,
      app.newReminder(title: 'ကျောင်းလခ ပေးရန်'),
      app.newReminder(title: 'Midterm slides ပို့ရန်')..due = const LocalDateTime(2026, 12, 10, 9, 0),
    ], source: src);
    await app.markDone(items.last.id);
  }

  for (final myanmar in [false, true]) {
    final l = myanmar ? 'my' : 'en';

    testWidgets('$l 01 today first use', (t) async {
      await boot(t, myanmar);
      await show(t);
      await snap('${l}_01_today_empty');
    });

    testWidgets('$l 02 today items', (t) async {
      await boot(t, myanmar);
      await seed();
      await show(t);
      await snap('${l}_02_today_items');
    });

    testWidgets('$l 03 today notifications off', (t) async {
      await boot(t, myanmar, granted: false);
      await seed();
      await show(t);
      await snap('${l}_03_today_notifications_off');
    });

    testWidgets('$l 04 add', (t) async {
      await boot(t, myanmar);
      await show(t);
      await push(t, const AddScreen());
      await t.tap(find.byIcon(Icons.content_paste).first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Report တင်ဖို့ မမေ့နဲ့။ Friday 5 PM နောက်ဆုံး');
      await t.pumpAndSettle();
      await snap('${l}_04_add_pasted');
    });

    testWidgets('$l 05 preview', (t) async {
      await boot(t, myanmar);
      await show(t);
      await push(t, PreviewScreen(sample: sampleChats.firstWhere((s) => s.id == 'two')));
      await snap('${l}_05_preview');
    });

    testWidgets('$l 06 preview reading', (t) async {
      await boot(t, myanmar, ocrDelay: const Duration(seconds: 5));
      await show(t);
      await push(t, PreviewScreen(sample: sampleChats.firstWhere((s) => s.id == 'two')));
      await t.tap(find.byIcon(Icons.document_scanner_outlined));
      await t.pump(const Duration(milliseconds: 300));
      await snap('${l}_06_preview_reading');
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    });

    for (final id in ['blurry', 'failed']) {
      testWidgets('$l 07 preview $id', (t) async {
        await boot(t, myanmar);
        await show(t);
        await push(t, PreviewScreen(sample: sampleChats.firstWhere((s) => s.id == id)));
        await t.tap(find.byIcon(Icons.document_scanner_outlined));
        await t.pumpAndSettle();
        await snap('${l}_07_preview_$id');
      });
    }

    testWidgets('$l 08 review two tasks', (t) async {
      await boot(t, myanmar, tall: true);
      await show(t);
      final s = sampleChats.firstWhere((s) => s.id == 'two');
      await push(t, ReviewScreen(kind: SourceKind.screenshot, text: s.text, sample: s));
      await t.tap(find.byIcon(Icons.image_outlined)); // keep layout stable
      await t.pumpAndSettle();
      await snap('${l}_08_review_two_tasks');
    });

    testWidgets('$l 09 review unclear date', (t) async {
      await boot(t, myanmar, tall: true);
      await show(t);
      final s = sampleChats.firstWhere((s) => s.id == 'unclear');
      await push(t, ReviewScreen(kind: SourceKind.screenshot, text: s.text, sample: s));
      await snap('${l}_09_review_unclear_date');
    });

    testWidgets('$l 10 review duplicate', (t) async {
      await boot(t, myanmar, tall: true);
      await seed();
      await show(t);
      await push(t, const ReviewScreen(kind: SourceKind.pastedText, text: 'Assignment 2 ကို ၂၀.၁၂.၂၀၂၆ ည ၁၁:၅၉ နောက်ဆုံးတင်ရမယ်'));
      await snap('${l}_10_review_duplicate');
    });

    testWidgets('$l 11 saved notifications off', (t) async {
      await boot(t, myanmar, granted: false);
      await show(t);
      final s = sampleChats.firstWhere((s) => s.id == 'clear');
      await push(t, ReviewScreen(kind: SourceKind.screenshot, text: s.text, sample: s));
      await t.tap(find.byKey(const Key('review-save')));
      await t.pumpAndSettle();
      await snap('${l}_11_saved_notifications_off');
    });

    testWidgets('$l 12 upcoming', (t) async {
      await boot(t, myanmar);
      await seed();
      await show(t);
      await tab(t, 1);
      await snap('${l}_12_upcoming');
    });

    testWidgets('$l 13 upcoming search none', (t) async {
      await boot(t, myanmar);
      await seed();
      await show(t);
      await tab(t, 1);
      await t.enterText(find.byType(TextField).first, 'exam');
      await t.pumpAndSettle();
      await snap('${l}_13_upcoming_search_none');
    });

    testWidgets('$l 14 upcoming empty', (t) async {
      await boot(t, myanmar);
      await show(t);
      await tab(t, 1);
      await snap('${l}_14_upcoming_empty');
    });

    testWidgets('$l 15 detail', (t) async {
      await boot(t, myanmar);
      await seed();
      await show(t);
      final lab = app.reminders.firstWhere((r) => r.title.startsWith('Lab'));
      await push(t, DetailScreen(reminderId: lab.id));
      await snap('${l}_15_detail_upcoming');
    });

    testWidgets('$l 16 detail overdue', (t) async {
      await boot(t, myanmar);
      await seed();
      await show(t);
      final r = app.reminders.firstWhere((r) => r.title.startsWith('Lab'));
      app.data.sources.first.imageRemoved = true;
      now = DateTime.utc(2026, 12, 12, 7, 0);
      await push(t, DetailScreen(reminderId: r.id));
      await snap('${l}_16_detail_overdue');
    });

    testWidgets('$l 17 detail completed other zone', (t) async {
      await boot(t, myanmar);
      await seed();
      final r = app.reminders.firstWhere((r) => r.title.startsWith('Midterm'));
      app.deviceZone = 'Asia/Yangon';
      await show(t);
      await push(t, DetailScreen(reminderId: r.id));
      await snap('${l}_17_detail_completed');
    });

    testWidgets('$l 18 detail time zone', (t) async {
      await boot(t, myanmar);
      await seed();
      app.deviceZone = 'Asia/Yangon';
      await show(t);
      final r = app.reminders.firstWhere((r) => r.title.startsWith('Report'));
      await push(t, DetailScreen(reminderId: r.id));
      await snap('${l}_18_detail_time_zone');
    });

    testWidgets('$l 19 manual entry', (t) async {
      await boot(t, myanmar);
      await show(t);
      await push(t, const EditScreen());
      await snap('${l}_19_manual_entry');
    });

    testWidgets('$l 20 settings', (t) async {
      await boot(t, myanmar, granted: false, tall: true);
      await seed();
      await show(t);
      await tab(t, 2);
      await snap('${l}_20_settings');
    });

    testWidgets('$l 21 settings delete confirm', (t) async {
      await boot(t, myanmar);
      await seed();
      app.data.sources.first.imagePath = '/tmp/none.png';
      await show(t);
      await tab(t, 2);
      await t.scrollUntilVisible(find.byIcon(Icons.delete_sweep_outlined), 300,
          scrollable: find.byType(Scrollable).last);
      await t.tap(find.byIcon(Icons.delete_sweep_outlined));
      await t.pumpAndSettle();
      await snap('${l}_21_settings_delete_confirm');
    });
  }
}
