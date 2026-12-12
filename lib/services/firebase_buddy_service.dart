import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'buddy_service.dart';
import 'share_codec.dart';

/// Study buddy on Firebase Auth (Google or phone) and Cloud Firestore.
///
/// Data (see firestore.rules for who may read and write what):
///   profiles/{uid}            name, progress counts, groups: [groupId]
///   groups/{groupId}          name, code, owner, members: [uid]
///   codes/{code}              groupId  (lets a friend join by code)
///   inbox/{uid}/items/{id}    from, fromName, groupId, kind, reminder, at
class FirebaseBuddyService extends BuddyService {
  FirebaseBuddyService._();

  /// Returns the Firebase service, or a disabled one when this build has no
  /// Firebase config (google-services.json / GoogleService-Info.plist).
  static Future<BuddyService> create() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (_) {
      return DisabledBuddyService();
    }
    final s = FirebaseBuddyService._();
    s._auth.authStateChanges().listen((u) {
      s._user = u;
      s.notifyListeners();
    });
    s._user = s._auth.currentUser;
    return s;
  }

  final _auth = FirebaseAuth.instance;
  final _db = FirebaseFirestore.instance;
  User? _user;
  String? _verificationId;
  bool _googleReady = false;
  BuddyProgress? _lastPublished;

  CollectionReference<Map<String, dynamic>> get _profiles => _db.collection('profiles');
  CollectionReference<Map<String, dynamic>> get _groups => _db.collection('groups');
  CollectionReference<Map<String, dynamic>> get _codes => _db.collection('codes');
  CollectionReference<Map<String, dynamic>> _inbox(String uid) => _db.collection('inbox').doc(uid).collection('items');

  @override
  BuddyAvailability get availability => _user == null ? BuddyAvailability.signedOut : BuddyAvailability.signedIn;

  @override
  BuddyUser? get me {
    final u = _user;
    if (u == null) return null;
    final name = (u.displayName?.trim().isNotEmpty ?? false) ? u.displayName!.trim() : (u.phoneNumber ?? '');
    return BuddyUser(uid: u.uid, name: name);
  }

  User _need() => _user ?? (throw const BuddyException('buddyErrSignIn'));

  Future<T> _guard<T>(Future<T> Function() f, {String denied = 'buddyErrNetwork'}) async {
    try {
      return await f();
    } on BuddyException {
      rethrow;
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') throw BuddyException(denied);
      if (e.code == 'invalid-verification-code' || e.code == 'invalid-verification-id') {
        throw const BuddyException('buddyErrCode');
      }
      if (e.code == 'invalid-phone-number') throw const BuddyException('buddyErrPhone');
      throw const BuddyException('buddyErrNetwork');
    } on GoogleSignInException {
      throw const BuddyException('buddyErrSignIn');
    }
  }

  Future<void> _ensureProfile() async {
    final u = _need();
    final ref = _profiles.doc(u.uid);
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'name': me!.name,
        'progress': const BuddyProgress().toJson(),
        'groups': <String>[],
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  @override
  Future<void> signInWithGoogle() => _guard(() async {
        final g = GoogleSignIn.instance;
        if (!_googleReady) {
          await g.initialize();
          _googleReady = true;
        }
        final account = await g.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) throw const BuddyException('buddyErrSignIn');
        await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
        _user = _auth.currentUser;
        await _ensureProfile();
        notifyListeners();
      });

  @override
  Future<void> startPhoneSignIn(String phoneNumber) => _guard(() async {
        final number = phoneNumber.replaceAll(RegExp(r'[\s-]'), '');
        if (!RegExp(r'^\+\d{7,15}$').hasMatch(number)) throw const BuddyException('buddyErrPhone');
        final done = Completer<void>();
        await _auth.verifyPhoneNumber(
          phoneNumber: number,
          verificationCompleted: (credential) async {
            // Android can read the SMS by itself.
            try {
              await _auth.signInWithCredential(credential);
              _user = _auth.currentUser;
              await _ensureProfile();
              notifyListeners();
            } finally {
              if (!done.isCompleted) done.complete();
            }
          },
          verificationFailed: (e) {
            if (!done.isCompleted) {
              done.completeError(BuddyException(e.code == 'invalid-phone-number' ? 'buddyErrPhone' : 'buddyErrNetwork'));
            }
          },
          codeSent: (id, _) {
            _verificationId = id;
            if (!done.isCompleted) done.complete();
          },
          codeAutoRetrievalTimeout: (id) => _verificationId = id,
        );
        await done.future;
      });

  @override
  Future<void> confirmPhoneCode(String code) => _guard(() async {
        final id = _verificationId;
        if (id == null) throw const BuddyException('buddyErrCode');
        await _auth.signInWithCredential(PhoneAuthProvider.credential(verificationId: id, smsCode: code.trim()));
        _user = _auth.currentUser;
        await _ensureProfile();
        notifyListeners();
      });

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    try {
      if (_googleReady) await GoogleSignIn.instance.signOut();
    } catch (_) {}
    _lastPublished = null;
  }

  @override
  Future<void> setName(String name) => _guard(() async {
        final u = _need();
        await u.updateDisplayName(name.trim());
        await u.reload();
        _user = _auth.currentUser;
        await _profiles.doc(u.uid).set({'name': name.trim()}, SetOptions(merge: true));
        notifyListeners();
      });

  @override
  Future<void> publish(BuddyProgress progress) async {
    final u = _user;
    if (u == null || progress == _lastPublished) return;
    try {
      await _profiles.doc(u.uid).set(
          {'progress': progress.toJson(), 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
      _lastPublished = progress;
    } catch (_) {
      // Offline: Firestore queues the write; nothing to tell the user.
    }
  }

  BuddyGroup _group(DocumentSnapshot<Map<String, dynamic>> d) {
    final j = d.data() ?? const {};
    return BuddyGroup(
      id: d.id,
      name: (j['name'] as String?) ?? '',
      code: (j['code'] as String?) ?? '',
      members: [...((j['members'] as List?) ?? const []).whereType<String>()],
    );
  }

  @override
  Stream<List<BuddyGroup>> groups() {
    final u = _user;
    if (u == null) return Stream.value(const []);
    return _groups.where('members', arrayContains: u.uid).snapshots().map((q) => q.docs.map(_group).toList());
  }

  @override
  Stream<List<BuddyProfile>> members(BuddyGroup group) {
    // One listener per member; merged into one list in group order.
    final controller = StreamController<List<BuddyProfile>>();
    final latest = <String, BuddyProfile>{};
    final subs = <StreamSubscription>[];
    void emit() => controller.add([for (final id in group.members) ?latest[id]]);
    controller.onListen = () {
      for (final id in group.members) {
        subs.add(_profiles.doc(id).snapshots().listen((d) {
          final j = d.data();
          if (j == null) return;
          latest[id] = BuddyProfile(
            uid: id,
            name: (j['name'] as String?) ?? '',
            progress: BuddyProgress.fromJson(((j['progress'] as Map?) ?? const {}).cast<String, Object?>()),
            updatedAt: (j['updatedAt'] as Timestamp?)?.toDate(),
          );
          emit();
        }, onError: (_) {}));
      }
      emit();
    };
    controller.onCancel = () async {
      for (final s in subs) {
        await s.cancel();
      }
    };
    return controller.stream;
  }

  @override
  Stream<List<BuddyMessage>> inbox() {
    final u = _user;
    if (u == null) return Stream.value(const []);
    return _inbox(u.uid).orderBy('at', descending: true).limit(50).snapshots().map((q) => [
          for (final d in q.docs)
            BuddyMessage(
              id: d.id,
              fromUid: (d.data()['from'] as String?) ?? '',
              fromName: (d.data()['fromName'] as String?) ?? '',
              kind: d.data()['kind'] == 'reminder' ? BuddyMessageKind.reminder : BuddyMessageKind.cheer,
              at: (d.data()['at'] as Timestamp?)?.toDate() ?? DateTime.now(),
              reminder: d.data()['reminder'] is Map
                  ? SharedReminder.fromJson((d.data()['reminder'] as Map).cast<String, Object?>())
                  : null,
            ),
        ]);
  }

  @override
  Future<BuddyGroup> createGroup(String name) => _guard(() async {
        final u = _need();
        await _ensureProfile();
        for (var attempt = 0; attempt < 4; attempt++) {
          final code = newInviteCode();
          final ref = _groups.doc();
          final batch = _db.batch()
            ..set(ref, {
              'name': name.trim(),
              'code': code,
              'owner': u.uid,
              'members': [u.uid],
              'createdAt': FieldValue.serverTimestamp(),
            })
            ..set(_codes.doc(code), {'groupId': ref.id, 'owner': u.uid})
            ..update(_profiles.doc(u.uid), {
              'groups': FieldValue.arrayUnion([ref.id])
            });
          try {
            await batch.commit();
            return BuddyGroup(id: ref.id, name: name.trim(), code: code, members: [u.uid]);
          } on FirebaseException catch (e) {
            // A taken code is refused by the rules; try another one.
            if (e.code != 'permission-denied') rethrow;
          }
        }
        throw const BuddyException('buddyErrNetwork');
      });

  @override
  Future<BuddyGroup> joinGroup(String code) => _guard(() async {
        final u = _need();
        await _ensureProfile();
        final c = normalizeCode(code);
        if (c.length != 6) throw const BuddyException('buddyErrCode');
        final codeDoc = await _codes.doc(c).get();
        final groupId = codeDoc.data()?['groupId'] as String?;
        if (groupId == null) throw const BuddyException('buddyErrCode');
        // The rules allow adding only yourself, and only below the size limit.
        await (_db.batch()
              ..update(_groups.doc(groupId), {
                'members': FieldValue.arrayUnion([u.uid])
              })
              ..update(_profiles.doc(u.uid), {
                'groups': FieldValue.arrayUnion([groupId])
              }))
            .commit();
        return _group(await _groups.doc(groupId).get());
      }, denied: 'buddyErrFull');

  @override
  Future<void> leaveGroup(BuddyGroup group) => _guard(() async {
        final u = _need();
        await (_db.batch()
              ..update(_groups.doc(group.id), {
                'members': FieldValue.arrayRemove([u.uid])
              })
              ..update(_profiles.doc(u.uid), {
                'groups': FieldValue.arrayRemove([group.id])
              }))
            .commit();
      });

  Future<void> _send(BuddyGroup group, String toUid, String kind, SharedReminder? r) => _guard(() async {
        final u = _need();
        await _inbox(toUid).add({
          'from': u.uid,
          'fromName': me!.name,
          'groupId': group.id,
          'kind': kind,
          'reminder': ?r?.toJson(),
          'at': FieldValue.serverTimestamp(),
        });
      });

  @override
  Future<void> sendCheer(BuddyGroup group, String toUid) => _send(group, toUid, 'cheer', null);

  @override
  Future<void> sendReminder(BuddyGroup group, String toUid, SharedReminder reminder) =>
      _send(group, toUid, 'reminder', reminder);

  @override
  Future<void> deleteAccount() => _guard(() async {
        final u = _need();
        final groups = await _groups.where('members', arrayContains: u.uid).get();
        for (final g in groups.docs) {
          await g.reference.update({
            'members': FieldValue.arrayRemove([u.uid])
          });
        }
        final inbox = await _inbox(u.uid).get();
        for (final d in inbox.docs) {
          await d.reference.delete();
        }
        await _profiles.doc(u.uid).delete();
        try {
          await u.delete();
        } on FirebaseAuthException catch (e) {
          // Firebase asks for a fresh sign-in before deleting an old session.
          if (e.code != 'requires-recent-login') rethrow;
          await signOut();
          throw const BuddyException('buddyErrRecentLogin');
        }
        await signOut();
      });

  @override
  Future<void> dismiss(BuddyMessage message) => _guard(() async {
        await _inbox(_need().uid).doc(message.id).delete();
      });
}
