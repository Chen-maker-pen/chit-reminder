import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'share_codec.dart';

/// Study buddy: friends in a small group see each other's progress (counts
/// only, never reminder titles), send cheers and send reminders to each
/// other's inbox. The Firebase version lives in firebase_buddy_service.dart;
/// [DemoBuddyService] keeps everything in memory for tests and screenshots.

class BuddyUser {
  const BuddyUser({required this.uid, required this.name});
  final String uid;
  final String name;
}

/// What a buddy can see about you.
class BuddyProgress {
  const BuddyProgress({
    this.doneToday = 0,
    this.leftToday = 0,
    this.streak = 0,
    this.weekTotal = 0,
  });
  final int doneToday;
  final int leftToday;
  final int streak;
  final int weekTotal;

  Map<String, Object?> toJson() =>
      {'doneToday': doneToday, 'leftToday': leftToday, 'streak': streak, 'weekTotal': weekTotal};

  factory BuddyProgress.fromJson(Map<String, Object?> j) => BuddyProgress(
        doneToday: (j['doneToday'] as num?)?.toInt() ?? 0,
        leftToday: (j['leftToday'] as num?)?.toInt() ?? 0,
        streak: (j['streak'] as num?)?.toInt() ?? 0,
        weekTotal: (j['weekTotal'] as num?)?.toInt() ?? 0,
      );

  @override
  bool operator ==(Object other) =>
      other is BuddyProgress &&
      other.doneToday == doneToday &&
      other.leftToday == leftToday &&
      other.streak == streak &&
      other.weekTotal == weekTotal;

  @override
  int get hashCode => Object.hash(doneToday, leftToday, streak, weekTotal);
}

class BuddyProfile {
  const BuddyProfile({required this.uid, required this.name, required this.progress, this.updatedAt});
  final String uid;
  final String name;
  final BuddyProgress progress;
  final DateTime? updatedAt;
}

class BuddyGroup {
  const BuddyGroup({required this.id, required this.name, required this.code, required this.members});
  final String id;
  final String name;
  final String code;
  final List<String> members;
}

enum BuddyMessageKind { cheer, reminder }

class BuddyMessage {
  const BuddyMessage({
    required this.id,
    required this.fromUid,
    required this.fromName,
    required this.kind,
    required this.at,
    this.reminder,
  });
  final String id;
  final String fromUid;
  final String fromName;
  final BuddyMessageKind kind;
  final DateTime at;
  final SharedReminder? reminder;
}

enum BuddyAvailability {
  /// Firebase is not set up in this build (no google-services files).
  notConfigured,
  signedOut,
  signedIn,
}

/// Raised for errors the screen should show in words.
class BuddyException implements Exception {
  const BuddyException(this.key);

  /// A string key: buddyErrCode, buddyErrFull, buddyErrNetwork, buddyErrSignIn, buddyErrPhone.
  final String key;
  @override
  String toString() => 'BuddyException($key)';
}

abstract class BuddyService extends ChangeNotifier {
  BuddyAvailability get availability;
  BuddyUser? get me;

  Future<void> signInWithGoogle();

  /// Sends an SMS code. Returns when the code is sent, or signs in directly
  /// when the phone verifies itself.
  Future<void> startPhoneSignIn(String phoneNumber);
  Future<void> confirmPhoneCode(String code);
  Future<void> signOut();
  Future<void> setName(String name);

  Future<void> publish(BuddyProgress progress);

  Stream<List<BuddyGroup>> groups();
  Stream<List<BuddyProfile>> members(BuddyGroup group);
  Stream<List<BuddyMessage>> inbox();

  Future<BuddyGroup> createGroup(String name);
  Future<BuddyGroup> joinGroup(String code);
  Future<void> leaveGroup(BuddyGroup group);

  Future<void> sendCheer(BuddyGroup group, String toUid);
  Future<void> sendReminder(BuddyGroup group, String toUid, SharedReminder reminder);
  Future<void> dismiss(BuddyMessage message);

  /// Leaves every group and deletes the profile, inbox and sign-in account.
  Future<void> deleteAccount();
}

/// Invite codes: 6 characters without look-alikes (no 0/O, 1/I/L).
String newInviteCode([Random? random]) {
  const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = random ?? Random.secure();
  return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
}

String normalizeCode(String input) => input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

const maxGroupSize = 12;

/// Used when Firebase is not configured: the screen explains instead.
class DisabledBuddyService extends BuddyService {
  @override
  BuddyAvailability get availability => BuddyAvailability.notConfigured;
  @override
  BuddyUser? get me => null;
  Never _no() => throw const BuddyException('buddyErrNetwork');
  @override
  Future<void> signInWithGoogle() async => _no();
  @override
  Future<void> startPhoneSignIn(String phoneNumber) async => _no();
  @override
  Future<void> confirmPhoneCode(String code) async => _no();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> setName(String name) async {}
  @override
  Future<void> publish(BuddyProgress progress) async {}
  @override
  Stream<List<BuddyGroup>> groups() => Stream.value(const []);
  @override
  Stream<List<BuddyProfile>> members(BuddyGroup group) => Stream.value(const []);
  @override
  Stream<List<BuddyMessage>> inbox() => Stream.value(const []);
  @override
  Future<BuddyGroup> createGroup(String name) async => _no();
  @override
  Future<BuddyGroup> joinGroup(String code) async => _no();
  @override
  Future<void> leaveGroup(BuddyGroup group) async {}
  @override
  Future<void> sendCheer(BuddyGroup group, String toUid) async {}
  @override
  Future<void> sendReminder(BuddyGroup group, String toUid, SharedReminder reminder) async {}
  @override
  Future<void> dismiss(BuddyMessage message) async {}
  @override
  Future<void> deleteAccount() async {}
}

/// In-memory study buddy with the same rules as the Firestore version.
/// Several instances can share one [DemoBuddyCloud] to act as friends.
class DemoBuddyCloud {
  final profiles = <String, BuddyProfile>{};
  final groups = <String, BuddyGroup>{};
  final inboxes = <String, List<BuddyMessage>>{};
  final _changes = StreamController<void>.broadcast();
  int _ids = 0;
  String nextId() => 'id${++_ids}';
  void changed() => _changes.add(null);
  Stream<T> watch<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }
}

class DemoBuddyService extends BuddyService {
  DemoBuddyService({DemoBuddyCloud? cloud, this.clock = DateTime.now, this.uid = 'me'})
      : cloud = cloud ?? DemoBuddyCloud();
  final DemoBuddyCloud cloud;
  final DateTime Function() clock;
  final String uid;
  BuddyUser? _me;
  String? _pendingPhone;

  @override
  BuddyAvailability get availability => _me == null ? BuddyAvailability.signedOut : BuddyAvailability.signedIn;
  @override
  BuddyUser? get me => _me;

  BuddyUser _need() => _me ?? (throw const BuddyException('buddyErrSignIn'));

  void _signIn(String name) {
    _me = BuddyUser(uid: uid, name: cloud.profiles[uid]?.name ?? name);
    cloud.profiles.putIfAbsent(uid, () => BuddyProfile(uid: uid, name: name, progress: const BuddyProgress()));
    cloud.changed();
    notifyListeners();
  }

  @override
  Future<void> signInWithGoogle() async => _signIn('Me');

  @override
  Future<void> startPhoneSignIn(String phoneNumber) async {
    if (!RegExp(r'^\+\d{7,15}$').hasMatch(phoneNumber.replaceAll(RegExp(r'[\s-]'), ''))) {
      throw const BuddyException('buddyErrPhone');
    }
    _pendingPhone = phoneNumber;
  }

  @override
  Future<void> confirmPhoneCode(String code) async {
    if (_pendingPhone == null || code.trim().length != 6) throw const BuddyException('buddyErrCode');
    _signIn(_pendingPhone!);
  }

  @override
  Future<void> signOut() async {
    _me = null;
    notifyListeners();
  }

  @override
  Future<void> setName(String name) async {
    final me = _need();
    final p = cloud.profiles[me.uid]!;
    cloud.profiles[me.uid] = BuddyProfile(uid: me.uid, name: name.trim(), progress: p.progress, updatedAt: clock());
    _me = BuddyUser(uid: me.uid, name: name.trim());
    cloud.changed();
    notifyListeners();
  }

  @override
  Future<void> publish(BuddyProgress progress) async {
    final me = _me;
    if (me == null) return;
    cloud.profiles[me.uid] = BuddyProfile(uid: me.uid, name: me.name, progress: progress, updatedAt: clock());
    cloud.changed();
  }

  @override
  Stream<List<BuddyGroup>> groups() =>
      cloud.watch(() => cloud.groups.values.where((g) => g.members.contains(_me?.uid)).toList());

  @override
  Stream<List<BuddyProfile>> members(BuddyGroup group) => cloud.watch(() => [
        for (final id in cloud.groups[group.id]?.members ?? const <String>[])
          if (cloud.profiles[id] != null) cloud.profiles[id]!,
      ]);

  @override
  Stream<List<BuddyMessage>> inbox() =>
      cloud.watch(() => [...?cloud.inboxes[_me?.uid]]..sort((a, b) => b.at.compareTo(a.at)));

  @override
  Future<BuddyGroup> createGroup(String name) async {
    final me = _need();
    final g = BuddyGroup(id: cloud.nextId(), name: name.trim(), code: newInviteCode(), members: [me.uid]);
    cloud.groups[g.id] = g;
    cloud.changed();
    return g;
  }

  @override
  Future<BuddyGroup> joinGroup(String code) async {
    final me = _need();
    final c = normalizeCode(code);
    final g = cloud.groups.values.where((g) => g.code == c).firstOrNull;
    if (g == null) throw const BuddyException('buddyErrCode');
    if (g.members.contains(me.uid)) return g;
    if (g.members.length >= maxGroupSize) throw const BuddyException('buddyErrFull');
    final joined = BuddyGroup(id: g.id, name: g.name, code: g.code, members: [...g.members, me.uid]);
    cloud.groups[g.id] = joined;
    cloud.changed();
    return joined;
  }

  @override
  Future<void> leaveGroup(BuddyGroup group) async {
    final me = _need();
    final g = cloud.groups[group.id];
    if (g == null) return;
    final rest = g.members.where((m) => m != me.uid).toList();
    if (rest.isEmpty) {
      cloud.groups.remove(g.id);
    } else {
      cloud.groups[g.id] = BuddyGroup(id: g.id, name: g.name, code: g.code, members: rest);
    }
    cloud.changed();
  }

  void _send(BuddyGroup group, String toUid, BuddyMessageKind kind, SharedReminder? r) {
    final me = _need();
    final g = cloud.groups[group.id];
    if (g == null || !g.members.contains(me.uid) || !g.members.contains(toUid)) {
      throw const BuddyException('buddyErrNetwork');
    }
    (cloud.inboxes[toUid] ??= []).add(BuddyMessage(
        id: cloud.nextId(), fromUid: me.uid, fromName: me.name, kind: kind, at: clock(), reminder: r));
    cloud.changed();
  }

  @override
  Future<void> sendCheer(BuddyGroup group, String toUid) async => _send(group, toUid, BuddyMessageKind.cheer, null);

  @override
  Future<void> sendReminder(BuddyGroup group, String toUid, SharedReminder reminder) async =>
      _send(group, toUid, BuddyMessageKind.reminder, reminder);

  @override
  Future<void> dismiss(BuddyMessage message) async {
    cloud.inboxes[_me?.uid]?.removeWhere((m) => m.id == message.id);
    cloud.changed();
  }

  @override
  Future<void> deleteAccount() async {
    final me = _need();
    for (final g in cloud.groups.values.where((g) => g.members.contains(me.uid)).toList()) {
      await leaveGroup(g);
    }
    cloud.profiles.remove(me.uid);
    cloud.inboxes.remove(me.uid);
    _me = null;
    cloud.changed();
    notifyListeners();
  }
}
