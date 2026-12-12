import 'package:chit_reminder/app_state.dart';
import 'package:chit_reminder/data/reminder_store.dart';
import 'package:chit_reminder/extraction/text_recognizer.dart';
import 'package:chit_reminder/models/models.dart';
import 'package:chit_reminder/services/buddy_service.dart';
import 'package:chit_reminder/services/notification_service.dart';
import 'package:chit_reminder/services/share_codec.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

void main() {
  tzdata.initializeTimeZones();
  final now = DateTime.utc(2026, 12, 12, 2, 0);
  late DemoBuddyCloud cloud;
  late DemoBuddyService aye, bo;

  setUp(() async {
    cloud = DemoBuddyCloud();
    aye = DemoBuddyService(cloud: cloud, uid: 'aye', clock: () => now);
    bo = DemoBuddyService(cloud: cloud, uid: 'bo', clock: () => now);
    await aye.signInWithGoogle();
    await aye.setName('Aye');
    await bo.startPhoneSignIn('+95 9 1234 5678');
    await bo.confirmPhoneCode('123456');
    await bo.setName('Bo');
  });

  test('invite codes are 6 characters without look-alikes', () {
    for (var i = 0; i < 200; i++) {
      expect(newInviteCode(), matches(RegExp(r'^[A-HJKMNP-Z2-9]{6}$')));
    }
    expect(normalizeCode(' abc-12z '), 'ABC12Z');
  });

  test('phone sign-in checks the number and the code', () async {
    final x = DemoBuddyService(cloud: cloud, uid: 'x');
    expect(() => x.startPhoneSignIn('09 1234'), throwsA(isA<BuddyException>()));
    await x.startPhoneSignIn('+959123456789');
    expect(() => x.confirmPhoneCode('12'), throwsA(isA<BuddyException>()));
    await x.confirmPhoneCode('654321');
    expect(x.availability, BuddyAvailability.signedIn);
  });

  test('create, join by code, see each other, leave', () async {
    final g = await aye.createGroup('Physics lab');
    expect(() => bo.joinGroup('ZZZZZZ'), throwsA(isA<BuddyException>()));
    await bo.joinGroup(g.code.toLowerCase());
    expect((await bo.groups().first).single.name, 'Physics lab');
    await bo.publish(const BuddyProgress(doneToday: 2, leftToday: 1, streak: 4, weekTotal: 9));
    final members = await aye.members((await aye.groups().first).single).first;
    expect(members.map((m) => m.name), ['Aye', 'Bo']);
    expect(members.last.progress.streak, 4);

    await bo.leaveGroup(g);
    expect(await bo.groups().first, isEmpty);
    expect((await aye.groups().first).single.members, ['aye']);
  });

  test('a full group refuses new members', () async {
    final g = await aye.createGroup('Big');
    for (var i = 0; i < maxGroupSize - 1; i++) {
      final f = DemoBuddyService(cloud: cloud, uid: 'f$i');
      await f.signInWithGoogle();
      await f.joinGroup(g.code);
    }
    expect(() => bo.joinGroup(g.code), throwsA(isA<BuddyException>().having((e) => e.key, 'key', 'buddyErrFull')));
  });

  test('cheers and reminders reach a buddy, and only a buddy', () async {
    final g = await aye.createGroup('Lab');
    await bo.joinGroup(g.code);
    final joined = (await aye.groups().first).single;
    await aye.sendCheer(joined, 'bo');
    await aye.sendReminder(joined, 'bo', const SharedReminder(title: 'Lab report', due: LocalDateTime(2026, 12, 18, 17, 0)));
    final inbox = await bo.inbox().first;
    expect(inbox, hasLength(2));
    expect(inbox.map((m) => m.kind), containsAll([BuddyMessageKind.cheer, BuddyMessageKind.reminder]));
    expect(inbox.every((m) => m.fromName == 'Aye'), isTrue);

    // Someone outside the group cannot send.
    expect(() => aye.sendCheer(joined, 'stranger'), throwsA(isA<BuddyException>()));

    await bo.dismiss(inbox.first);
    expect(await bo.inbox().first, hasLength(1));
  });

  test('the app shares counts only, and a received reminder saves with its alert', () async {
    final notifier = FakeNotifier()..granted = true;
    final app = AppState(
      store: MemoryReminderStore(),
      notifier: notifier,
      recognizer: SampleTextRecognizer(delay: Duration.zero),
      deviceZone: 'Asia/Kuala_Lumpur',
      clock: () => now,
      buddy: bo,
    );
    await app.load();
    final r = (await app.saveNew([
      app.newReminder(title: 'Secret title')..due = const LocalDateTime(2026, 12, 12, 20, 0),
      app.newReminder(title: 'Other')..due = const LocalDateTime(2026, 12, 12, 21, 0),
    ]));
    await app.markDone(r.first.id);
    await Future<void>.delayed(Duration.zero);
    final mine = cloud.profiles['bo']!;
    expect(mine.progress, const BuddyProgress(doneToday: 1, leftToday: 1, streak: 1, weekTotal: 1));
    expect(mine.name, 'Bo');

    final saved = await app.importShared(const SharedReminder(title: 'Lab report', due: LocalDateTime(2026, 12, 18, 17, 0)));
    expect(saved.title, 'Lab report');
    expect(notifier.pending.containsKey(saved.notificationId), isTrue);
  });

  test('deleting the account leaves groups and removes profile and inbox', () async {
    final g = await aye.createGroup('Lab');
    await bo.joinGroup(g.code);
    await aye.sendCheer((await aye.groups().first).single, 'bo');
    await bo.deleteAccount();
    expect(bo.availability, BuddyAvailability.signedOut);
    expect(cloud.profiles.containsKey('bo'), isFalse);
    expect(cloud.inboxes.containsKey('bo'), isFalse);
    expect((await aye.groups().first).single.members, ['aye']);
  });
}
