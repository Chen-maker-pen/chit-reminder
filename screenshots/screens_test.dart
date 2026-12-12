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
import 'package:chit_reminder/screens/ask_screen.dart';
import 'package:chit_reminder/screens/buddy_screen.dart';
import 'package:chit_reminder/screens/import_screen.dart';
import 'package:chit_reminder/screens/recap_screen.dart';
import 'package:chit_reminder/screens/detail_screen.dart';
import 'package:chit_reminder/screens/edit_screen.dart';
import 'package:chit_reminder/screens/preview_screen.dart';
import 'package:chit_reminder/screens/review_screen.dart';
import 'package:chit_reminder/services/buddy_service.dart';
import 'package:chit_reminder/services/notification_service.dart';
import 'package:chit_reminder/services/share_codec.dart';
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
    await _loadFont('ZenHei', ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc']);
    await _loadFont('NotoEmoji', ['/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf']);
  });

  // Saturday 12 Dec 2026, 10:00 in Kuala Lumpur.
  var now = DateTime.utc(2026, 12, 12, 2, 0);
  late AppState app;
  late FakeNotifier notifier;

  Future<void> boot(WidgetTester tester, String lang,
      {bool granted = true, Duration ocrDelay = Duration.zero, bool tall = false, BuddyService? buddy}) async {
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
      buddy: buddy,
    );
    await app.load();
    app.prefs.language = switch (lang) {
      'my' => AppLanguage.myanmar,
      'zh' => AppLanguage.chinese,
      _ => AppLanguage.english,
    };
  }

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(ChitApp(state: app, fontFallback: const ['NotoSansMyanmar', 'ZenHei', 'NotoEmoji']));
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
  /// Titles follow the language, as a real user's chats would.
  late Map<String, String> ids;
  Future<void> seed(String lang) async {
    final zh = lang == 'zh';
    String t(String other, String chinese) => zh ? chinese : other;
    final src = app.newSource(SourceKind.screenshot,
        text: sampleChats.firstWhere((s) => s.id == (zh ? 'chinese' : 'two')).text)
      ..sentOn = DateTime(2026, 12, 12)
      ..sentOnConfirmed = true;
    final items = await app.saveNew([
      app.newReminder(title: t('Library book ပြန်အပ်ရန်', '还图书馆的书'))
        ..due = const LocalDateTime(2026, 12, 11, 17, 0)
        ..alertMode = AlertMode.hour1,
      app.newReminder(title: t('Lab တက်ရန်', '上实验课'), sourceId: src.id)
        ..due = const LocalDateTime(2026, 12, 12, 14, 0)
        ..note = t('ID card ယူခဲ့ပါ', '记得带学生证')
        ..location = 'Block B2'
        ..alertMode = AlertMode.min15,
      app.newReminder(title: t('အမေ့ဆီ ဖုန်းဆက်ရန်', '给妈妈打电话'))
        ..due = const LocalDateTime(2026, 12, 12, 20, 0)
        ..alertMode = AlertMode.atTime,
      app.newReminder(title: t('Report တင်ရန်', '提交报告'), sourceId: src.id)
        ..due = const LocalDateTime(2026, 12, 18, 17, 0)
        ..prep = true
        ..alertMode = AlertMode.day1,
      app.newReminder(title: t('Assignment 2 တင်ရန်', '提交作业2'))
        ..due = const LocalDateTime(2026, 12, 20, 23, 59)
        ..note = t('PDF နဲ့ပဲ တင်ပါ', '只能交PDF')
        ..prep = true
        ..alertMode = AlertMode.hour1,
      app.newReminder(title: t('Shift change', '换班'))
        ..due = const LocalDateTime(2026, 12, 13, 14, 0)
        ..location = 'Block B2'
        ..repeat = Repeat.weekly
        ..alertMode = AlertMode.hour1,
      app.newReminder(title: t('ကျောင်းလခ ပေးရန်', '交学费')),
      app.newReminder(title: t('Midterm slides ပို့ရန်', '发期中幻灯片'))..due = const LocalDateTime(2026, 12, 10, 9, 0),
    ], source: src);
    ids = {
      'lab': items[1].id,
      'report': items[3].id,
      'shift': items[5].id,
      'midterm': items[7].id,
    };
    // A good week behind us, for the streak and the recap.
    for (final (d, h) in [(6, 9), (6, 15), (7, 11), (8, 10), (8, 19), (8, 21), (9, 13), (10, 9), (10, 16), (11, 18)]) {
      app.data.completions.add(Completion(DateTime.utc(2026, 12, d, h), title: 'x'));
    }
    await app.markDone(items.last.id);
  }

  for (final l in ['en', 'my', 'zh']) {
    final zh = l == 'zh';

    testWidgets('$l 01 today first use', (t) async {
      await boot(t, l);
      await show(t);
      await snap('${l}_01_today_empty');
    });

    testWidgets('$l 02 today items', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      await snap('${l}_02_today_items');
    });

    testWidgets('$l 03 today notifications off', (t) async {
      await boot(t, l, granted: false);
      await seed(l);
      await show(t);
      await snap('${l}_03_today_notifications_off');
    });

    testWidgets('$l 04 add', (t) async {
      await boot(t, l);
      await show(t);
      await push(t, const AddScreen());
      await t.tap(find.byIcon(Icons.content_paste).first);
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), zh ? '报告周五下午5点前提交，别忘了。' : 'Report တင်ဖို့ မမေ့နဲ့။ Friday 5 PM နောက်ဆုံး');
      await t.pumpAndSettle();
      await snap('${l}_04_add_pasted');
    });

    testWidgets('$l 05 preview', (t) async {
      await boot(t, l);
      await show(t);
      await push(t, PreviewScreen(sample: sampleChats.firstWhere((s) => s.id == (zh ? 'chinese' : 'two'))));
      await snap('${l}_05_preview');
    });

    testWidgets('$l 06 preview reading', (t) async {
      await boot(t, l, ocrDelay: const Duration(seconds: 5));
      await show(t);
      await push(t, PreviewScreen(sample: sampleChats.firstWhere((s) => s.id == (zh ? 'chinese' : 'two'))));
      await t.tap(find.byIcon(Icons.document_scanner_outlined));
      await t.pump(const Duration(milliseconds: 300));
      await snap('${l}_06_preview_reading');
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
    });

    for (final id in ['blurry', 'failed']) {
      testWidgets('$l 07 preview $id', (t) async {
        await boot(t, l);
        await show(t);
        await push(t, PreviewScreen(sample: sampleChats.firstWhere((s) => s.id == id)));
        await t.tap(find.byIcon(Icons.document_scanner_outlined));
        await t.pumpAndSettle();
        await snap('${l}_07_preview_$id');
      });
    }

    testWidgets('$l 08 review two tasks', (t) async {
      await boot(t, l, tall: true);
      await show(t);
      final s = sampleChats.firstWhere((s) => s.id == (zh ? 'chinese' : 'two'));
      await push(t, ReviewScreen(kind: SourceKind.screenshot, text: s.text, sample: s));
      await t.tap(find.byIcon(Icons.image_outlined)); // keep layout stable
      await t.pumpAndSettle();
      await snap('${l}_08_review_two_tasks');
    });

    testWidgets('$l 09 review unclear date', (t) async {
      await boot(t, l, tall: true);
      await show(t);
      final s = sampleChats.firstWhere((s) => s.id == 'unclear');
      await push(t, ReviewScreen(kind: SourceKind.screenshot, text: s.text, sample: s));
      await snap('${l}_09_review_unclear_date');
    });

    testWidgets('$l 10 review duplicate', (t) async {
      await boot(t, l, tall: true);
      await seed(l);
      await show(t);
      await push(t, ReviewScreen(kind: SourceKind.pastedText, text: zh ? '作业2 12月20日晚上11点59分前提交' : 'Assignment 2 ကို ၂၀.၁၂.၂၀၂၆ ည ၁၁:၅၉ နောက်ဆုံးတင်ရမယ်'));
      await snap('${l}_10_review_duplicate');
    });

    testWidgets('$l 11 saved notifications off', (t) async {
      await boot(t, l, granted: false);
      await show(t);
      final s = sampleChats.firstWhere((s) => s.id == 'clear');
      await push(t, ReviewScreen(kind: SourceKind.screenshot, text: s.text, sample: s));
      await t.tap(find.byKey(const Key('review-save')));
      await t.pumpAndSettle();
      await snap('${l}_11_saved_notifications_off');
    });

    testWidgets('$l 12 upcoming', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      await tab(t, 1);
      await snap('${l}_12_upcoming');
    });

    testWidgets('$l 13 upcoming search none', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      await tab(t, 1);
      await t.enterText(find.byType(TextField).first, 'exam');
      await t.pumpAndSettle();
      await snap('${l}_13_upcoming_search_none');
    });

    testWidgets('$l 14 upcoming empty', (t) async {
      await boot(t, l);
      await show(t);
      await tab(t, 1);
      await snap('${l}_14_upcoming_empty');
    });

    testWidgets('$l 15 detail', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      final lab = app.byId(ids['lab']!)!;
      await push(t, DetailScreen(reminderId: lab.id));
      await snap('${l}_15_detail_upcoming');
    });

    testWidgets('$l 16 detail overdue', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      final r = app.byId(ids['lab']!)!;
      app.data.sources.first.imageRemoved = true;
      now = DateTime.utc(2026, 12, 12, 7, 0);
      await push(t, DetailScreen(reminderId: r.id));
      await snap('${l}_16_detail_overdue');
    });

    testWidgets('$l 17 detail completed other zone', (t) async {
      await boot(t, l);
      await seed(l);
      final r = app.byId(ids['midterm']!)!;
      app.deviceZone = 'Asia/Yangon';
      await show(t);
      await push(t, DetailScreen(reminderId: r.id));
      await snap('${l}_17_detail_completed');
    });

    testWidgets('$l 18 detail time zone', (t) async {
      await boot(t, l);
      await seed(l);
      app.deviceZone = 'Asia/Yangon';
      await show(t);
      final r = app.byId(ids['report']!)!;
      await push(t, DetailScreen(reminderId: r.id));
      await snap('${l}_18_detail_time_zone');
    });

    testWidgets('$l 19 manual entry', (t) async {
      await boot(t, l);
      await show(t);
      await push(t, const EditScreen());
      await snap('${l}_19_manual_entry');
    });

    testWidgets('$l 20 settings', (t) async {
      await boot(t, l, granted: false, tall: true);
      await seed(l);
      await show(t);
      await tab(t, 2);
      await snap('${l}_20_settings');
    });

    testWidgets('$l 21 settings delete confirm', (t) async {
      await boot(t, l);
      await seed(l);
      app.data.sources.first.imagePath = '/tmp/none.png';
      await show(t);
      await tab(t, 2);
      await t.scrollUntilVisible(find.byIcon(Icons.delete_sweep_outlined), 300,
          scrollable: find.byType(Scrollable).last);
      await t.tap(find.byIcon(Icons.delete_sweep_outlined));
      await t.pumpAndSettle();
      await snap('${l}_21_settings_delete_confirm');
    });
    testWidgets('$l 22 ask chit', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      final (q1, q2) = switch (l) {
        'my' => ('ဒီနေ့ ဘာတွေရှိလဲ', 'ဘာယူသွားရမလဲ'),
        'zh' => ('今天有什么？', '我要带什么？'),
        _ => ("What's on today?", 'What do I need to bring?'),
      };
      await push(t, AskScreen(initialQuestion: q1));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, q2);
      await t.tap(find.byIcon(Icons.send));
      await t.pumpAndSettle();
      await snap('${l}_22_ask_chit');
    });

    testWidgets('$l 23 ask chit start', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      await push(t, const AskScreen());
      await snap('${l}_23_ask_chit_start');
    });

    testWidgets('$l 24 weekly recap', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      await push(t, const RecapScreen());
      await snap('${l}_24_weekly_recap');
    });

    testWidgets('$l 25 import shared', (t) async {
      await boot(t, l);
      await show(t);
      await push(
          t,
          ImportScreen(
              shared: SharedReminder(
            title: zh ? '小组讨论' : 'Group study ဆွေးနွေးရန်',
            note: zh ? '带上第三章笔记' : 'Chapter 3 notes ယူခဲ့ပါ',
            location: 'Library L2',
            due: const LocalDateTime(2026, 12, 15, 16, 0),
            timeZone: 'Asia/Kuala_Lumpur',
          )));
      await snap('${l}_25_import_shared');
    });

    testWidgets('$l 26 detail repeating', (t) async {
      await boot(t, l);
      await seed(l);
      await show(t);
      await push(t, DetailScreen(reminderId: ids['shift']!));
      await snap('${l}_26_detail_repeating');
    });

    testWidgets('$l 27 today tall', (t) async {
      await boot(t, l, tall: true);
      await seed(l);
      await show(t);
      await snap('${l}_27_today_full');
    });
    Future<DemoBuddyService> buddies() async {
      final cloud = DemoBuddyCloud();
      Future<DemoBuddyService> person(String uid, String name, BuddyProgress p) async {
        final b = DemoBuddyService(cloud: cloud, uid: uid, clock: () => now);
        await b.signInWithGoogle();
        await b.setName(name);
        await b.publish(p);
        return b;
      }

      final me = DemoBuddyService(cloud: cloud, uid: 'me', clock: () => now);
      await me.signInWithGoogle();
      await me.setName(switch (l) { 'my' => 'သူဇာ', 'zh' => '小雨', _ => 'Thuzar' });
      final g = await me.createGroup(switch (l) { 'my' => 'Physics lab အဖွဲ့', 'zh' => '物理实验小组', _ => 'Physics lab crew' });
      final names = switch (l) {
        'my' => ['ကောင်းမြတ်', 'နှင်းဝေ', 'ဇော်ဇော်'],
        'zh' => ['王磊', '李娜', '陈杰'],
        _ => ['Kaung Myat', 'Hnin Wai', 'Zaw Zaw'],
      };
      final a = await person('u1', names[0], const BuddyProgress(doneToday: 3, leftToday: 0, streak: 9, weekTotal: 14));
      final b = await person('u2', names[1], const BuddyProgress(doneToday: 1, leftToday: 2, streak: 3, weekTotal: 6));
      final c = await person('u3', names[2], const BuddyProgress(doneToday: 0, leftToday: 2, streak: 0, weekTotal: 2));
      for (final x in [a, b, c]) {
        await x.joinGroup(g.code);
      }
      await me.publish(const BuddyProgress(doneToday: 1, leftToday: 2, streak: 7, weekTotal: 11));
      await a.sendCheer(g, 'me');
      await b.sendReminder(
          g,
          'me',
          SharedReminder(
            title: zh ? '小组报告排练' : (l == 'my' ? 'Group presentation လေ့ကျင့်ရန်' : 'Group presentation practice'),
            due: const LocalDateTime(2026, 12, 14, 16, 0),
            timeZone: 'Asia/Kuala_Lumpur',
          ));
      return me;
    }

    testWidgets('$l 28 buddy welcome', (t) async {
      await boot(t, l, buddy: DemoBuddyService(clock: () => now));
      await show(t);
      await push(t, const BuddyScreen());
      await snap('${l}_28_buddy_welcome');
    });

    testWidgets('$l 29 buddy group', (t) async {
      final me = await t.runAsync(buddies);
      await boot(t, l, buddy: me, tall: true);
      await seed(l);
      await show(t);
      await push(t, const BuddyScreen());
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pumpAndSettle();
      await snap('${l}_29_buddy_group');
    });

    testWidgets('$l 30 buddy start', (t) async {
      final me = DemoBuddyService(clock: () => now);
      await me.signInWithGoogle();
      await me.setName(switch (l) { 'my' => 'သူဇာ', 'zh' => '小雨', _ => 'Thuzar' });
      await boot(t, l, buddy: me);
      await show(t);
      await push(t, const BuddyScreen());
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pumpAndSettle();
      await snap('${l}_30_buddy_start');
    });

    testWidgets('$l 31 send to buddy', (t) async {
      final me = await t.runAsync(buddies);
      await boot(t, l, buddy: me);
      await seed(l);
      await show(t);
      await push(t, DetailScreen(reminderId: ids['report']!));
      await t.tap(find.byIcon(Icons.group_outlined));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pumpAndSettle();
      await snap('${l}_31_send_to_buddy');
    });
  }
}
