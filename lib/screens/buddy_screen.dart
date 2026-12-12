import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/strings.dart';
import '../parsing/date_time_parser.dart' show normalizeDigits;
import '../services/buddy_service.dart';
import '../services/share_codec.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

/// Study buddy: sign in, make or join a small group, see each other's
/// progress, cheer, and receive reminders from buddies.
class BuddyScreen extends StatefulWidget {
  const BuddyScreen({super.key});

  @override
  State<BuddyScreen> createState() => _BuddyScreenState();
}

Future<void> _run(BuildContext context, Future<void> Function() f) async {
  final messenger = ScaffoldMessenger.of(context);
  final s = S.of(context);
  try {
    await f();
  } on BuddyException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(s(e.key))));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(s('buddyErrNetwork'))));
  }
}

Color _avatarColor(String uid) {
  const colors = [ChitColors.teal, ChitColors.coral, Color(0xFF6C5CE7), Color(0xFF2E86DE), Color(0xFFE17055), Color(0xFF00A884)];
  return colors[uid.codeUnits.fold(0, (a, b) => a + b) % colors.length];
}

Widget _avatar(String uid, String name, {double size = 40}) => CircleAvatar(
      radius: size / 2,
      backgroundColor: _avatarColor(uid),
      child: Text(
        name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.42),
      ),
    );

class _BuddyScreenState extends State<BuddyScreen> {
  BuddyService? _buddy;
  Stream<List<BuddyGroup>>? _groups;
  Stream<List<BuddyMessage>>? _inbox;
  String? _streamsFor;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final b = AppScope.of(context).buddy;
    if (!identical(b, _buddy)) {
      _buddy?.removeListener(_onBuddy);
      _buddy = b..addListener(_onBuddy);
      _onBuddy();
    }
  }

  @override
  void dispose() {
    _buddy?.removeListener(_onBuddy);
    super.dispose();
  }

  void _onBuddy() {
    final uid = _buddy?.me?.uid;
    if (uid != _streamsFor) {
      _streamsFor = uid;
      _groups = uid == null ? null : _buddy!.groups();
      _inbox = uid == null ? null : _buddy!.inbox();
      if (uid != null) unawaited(AppScope.read(context).publishProgress());
    }
    if (mounted) setState(() {});
  }

  Future<void> _busyRun(Future<void> Function() f) async {
    setState(() => _busy = true);
    await _run(context, f);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final buddy = _buddy!;
    final signedIn = buddy.availability == BuddyAvailability.signedIn;
    return Scaffold(
      appBar: AppBar(
        title: Text(s('buddyTitle')),
        actions: [
          if (signedIn)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'out') return _busyRun(buddy.signOut);
                final messenger = ScaffoldMessenger.of(context);
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: Text(s('buddyDelete')),
                    content: Text(s('buddyDeleteConfirm')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s('cancel'))),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
                        onPressed: () => Navigator.pop(c, true),
                        child: Text(s('buddyDelete')),
                      ),
                    ],
                  ),
                );
                if (ok != true) return;
                var done = false;
                await _busyRun(() async {
                  await buddy.deleteAccount();
                  done = true;
                });
                if (done) messenger.showSnackBar(SnackBar(content: Text(s('buddyDeleted'))));
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'out', child: Text(s('buddySignOut'))),
                PopupMenuItem(value: 'delete', child: Text(s('buddyDelete'))),
              ],
            ),
        ],
      ),
      body: Stack(children: [
        signedIn ? _signedIn(context, buddy) : _welcome(context, buddy),
        if (_busy) const LinearProgressIndicator(),
      ]),
    );
  }

  // ------------------------------------------------------------ signed out

  Widget _welcome(BuildContext context, BuddyService buddy) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final configured = buddy.availability != BuddyAvailability.notConfigured;
    Widget perk(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(children: [
            Icon(icon, color: ChitColors.sun, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(color: Colors.white))),
          ]),
        );
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(colors: [ChitColors.teal, ChitColors.tealDeep], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            for (final (i, c) in [ChitColors.coral, ChitColors.sun, const Color(0xFF6C5CE7)].indexed)
              Align(
                widthFactor: 0.7,
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.white,
                  child: CircleAvatar(radius: 19, backgroundColor: c, child: Icon([Icons.school, Icons.local_fire_department, Icons.celebration][i], color: Colors.white, size: 20)),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          Text(s('buddyHeroTitle'), style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(s('buddyHeroBody'), style: const TextStyle(color: Color(0xFFD8EFEA), height: 1.4)),
          perk(Icons.local_fire_department, s('buddyStreak', {'n': 5})),
          perk(Icons.celebration_outlined, s('buddyCheer')),
          perk(Icons.send_outlined, s('buddySendTo')),
        ]),
      ),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Icon(Icons.lock_outline, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(child: Text(s('buddyPrivacy'))),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      if (!configured)
        Card(
          color: scheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s('buddyNotSetUp'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(s('buddyNotSetUpBody')),
            ]),
          ),
        )
      else ...[
        FilledButton.icon(
          key: const Key('buddy-google'),
          onPressed: _busy ? null : () => _busyRun(buddy.signInWithGoogle),
          icon: const CircleAvatar(
            radius: 11,
            backgroundColor: Colors.white,
            child: Text('G', style: TextStyle(color: Color(0xFF4285F4), fontWeight: FontWeight.w800, fontSize: 13)),
          ),
          label: Text(s('buddyGoogle')),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('buddy-phone'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          onPressed: _busy ? null : () => _phoneFlow(context, buddy),
          icon: const Icon(Icons.phone_iphone),
          label: Text(s('buddyPhone')),
        ),
      ],
    ]);
  }

  Future<void> _phoneFlow(BuildContext context, BuddyService buddy) async {
    final s = S.of(context);
    final phone = await _ask(context, title: s('buddyPhone'), hint: s('buddyPhoneHint'), action: s('buddySendCode'), keyboard: TextInputType.phone, initial: '+');
    if (phone == null || !context.mounted) return;
    final number = normalizeDigits(phone);
    var sent = false;
    await _busyRun(() async {
      await buddy.startPhoneSignIn(number);
      sent = true;
    });
    if (!sent || !context.mounted || buddy.me != null) return;
    final code = await _ask(context,
        title: s('buddyCodeTitle'), body: s('buddyCodeBody', {'phone': number}), hint: '123456', action: s('buddyConfirm'), keyboard: TextInputType.number);
    if (code == null || !context.mounted) return;
    await _busyRun(() => buddy.confirmPhoneCode(normalizeDigits(code)));
  }

  // ------------------------------------------------------------- signed in

  Widget _signedIn(BuildContext context, BuddyService buddy) {
    final s = S.of(context);
    final me = buddy.me!;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
      Row(children: [
        _avatar(me.uid, me.name, size: 48),
        const SizedBox(width: 12),
        Expanded(
          child: Text(me.name.isEmpty ? s('buddyNameTitle') : me.name,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ),
        IconButton(
          tooltip: s('buddyNameHint'),
          icon: const Icon(Icons.edit_outlined),
          onPressed: () async {
            final name = await _ask(context, title: s('buddyNameTitle'), hint: s('buddyNameHint'), action: s('save'), initial: me.name);
            if (name != null && name.trim().isNotEmpty && context.mounted) await _busyRun(() => buddy.setName(name));
          },
        ),
      ]),
      const SizedBox(height: 4),
      StreamBuilder<List<BuddyMessage>>(
        stream: _inbox,
        builder: (context, snap) {
          final items = snap.data ?? const [];
          if (items.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHeader(s('buddyInbox')),
            for (final m in items) _InboxCard(message: m),
          ]);
        },
      ),
      StreamBuilder<List<BuddyGroup>>(
        stream: _groups,
        builder: (context, snap) {
          if (!snap.hasData) return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
          final groups = snap.data!;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final g in groups) _GroupCard(key: ValueKey(g.id), group: g),
            if (groups.isEmpty) ...[
              const SizedBox(height: 8),
              Text(s('buddyNoGroupTitle'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(s('buddyPrivacy'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 12),
            ] else
              SectionHeader(s('buddyMore')),
            Row(children: [
              Expanded(
                child: _ActionTile(
                  key: const Key('buddy-create'),
                  icon: Icons.group_add_outlined,
                  label: s('buddyCreate'),
                  color: ChitColors.teal,
                  onTap: () async {
                    final name = await _ask(context, title: s('buddyCreate'), hint: s('buddyGroupNameHint'), action: s('buddyCreate'));
                    if (name != null && name.trim().isNotEmpty && context.mounted) {
                      await _busyRun(() => buddy.createGroup(name));
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionTile(
                  key: const Key('buddy-join'),
                  icon: Icons.vpn_key_outlined,
                  label: s('buddyJoin'),
                  color: ChitColors.coral,
                  onTap: () async {
                    final code = await _ask(context, title: s('buddyJoin'), hint: s('buddyJoinHint'), action: s('buddyJoin'), caps: true);
                    if (code != null && context.mounted) await _busyRun(() => buddy.joinGroup(code));
                  },
                ),
              ),
            ]),
          ]);
        },
      ),
    ]);
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({super.key, required this.icon, required this.label, required this.color, required this.onTap});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
            child: Column(children: [
              CircleAvatar(backgroundColor: color.withValues(alpha: 0.14), child: Icon(icon, color: color)),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

class _GroupCard extends StatefulWidget {
  const _GroupCard({super.key, required this.group});
  final BuddyGroup group;

  @override
  State<_GroupCard> createState() => _GroupCardState();
}

class _GroupCardState extends State<_GroupCard> {
  late Stream<List<BuddyProfile>> _members;
  late String _memberKey;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _subscribe();
  }

  @override
  void didUpdateWidget(_GroupCard old) {
    super.didUpdateWidget(old);
    if (widget.group.members.join(',') != _memberKey) _subscribe();
  }

  void _subscribe() {
    _memberKey = widget.group.members.join(',');
    _members = AppScope.read(context).buddy.members(widget.group);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final buddy = AppScope.of(context).buddy;
    final g = widget.group;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(s('buddyCodeLabel', {'code': g.code}),
                    style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600, letterSpacing: 1.2)),
              ]),
            ),
            FilledButton.tonalIcon(
              onPressed: () => SharePlus.instance.share(ShareParams(text: s('buddyInviteText', {'name': g.name, 'code': g.code}))),
              icon: const Icon(Icons.person_add_alt, size: 18),
              label: Text(s('buddyInvite')),
            ),
            PopupMenuButton<String>(
              onSelected: (_) async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    content: Text(s('buddyLeaveConfirm', {'name': g.name})),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s('cancel'))),
                      TextButton(onPressed: () => Navigator.pop(c, true), child: Text(s('buddyLeave'))),
                    ],
                  ),
                );
                if (ok == true && context.mounted) await _run(context, () => buddy.leaveGroup(g));
              },
              itemBuilder: (_) => [PopupMenuItem(value: 'leave', child: Text(s('buddyLeave')))],
            ),
          ]),
          const Divider(height: 20),
          StreamBuilder<List<BuddyProfile>>(
            stream: _members,
            builder: (context, snap) {
              final people = [...?snap.data]
                ..sort((a, b) => b.progress.doneToday.compareTo(a.progress.doneToday));
              final others = people.where((p) => p.uid != buddy.me?.uid);
              return Column(children: [
                for (final p in people) _MemberRow(group: g, profile: p, isMe: p.uid == buddy.me?.uid),
                if (snap.hasData && others.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 8, 8, 4),
                    child: Text(s('buddyNoBuddies'), style: TextStyle(color: scheme.onSurfaceVariant)),
                  ),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.group, required this.profile, required this.isMe});
  final BuddyGroup group;
  final BuddyProfile profile;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final p = profile.progress;
    final total = p.doneToday + p.leftToday;
    final name = isMe ? '${profile.name} (${s('buddyYou')})' : profile.name;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        _avatar(profile.uid, profile.name),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
              if (p.streak > 0) ...[
                const SizedBox(width: 6),
                const Icon(Icons.local_fire_department, size: 16, color: ChitColors.coral),
                Text(s.myanmar ? S.toMyanmarDigits('${p.streak}') : '${p.streak}', style: const TextStyle(color: ChitColors.coral, fontWeight: FontWeight.w700, fontSize: 13)),
              ],
            ]),
            const SizedBox(height: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : p.doneToday / total,
                minHeight: 6,
                backgroundColor: scheme.surfaceContainerHighest,
                color: p.leftToday == 0 && p.doneToday > 0 ? ChitColors.coral : ChitColors.teal,
              ),
            ),
            const SizedBox(height: 4),
            Text('${s('buddyDoneLeft', {'done': p.doneToday, 'left': p.leftToday})} · ${s('buddyWeek', {'n': p.weekTotal})}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ]),
        ),
        const SizedBox(width: 4),
        if (!isMe)
          IconButton(
            tooltip: s('buddyCheer'),
            style: IconButton.styleFrom(backgroundColor: ChitColors.sun.withValues(alpha: 0.25)),
            icon: const Text('👏', style: TextStyle(fontSize: 20)),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              await _run(context, () async {
                await AppScope.read(context).buddy.sendCheer(group, profile.uid);
                messenger.showSnackBar(SnackBar(content: Text(s('buddyCheerSent', {'name': profile.name}))));
              });
            },
          )
        else
          const SizedBox(width: 48),
      ]),
    );
  }
}

class _InboxCard extends StatelessWidget {
  const _InboxCard({required this.message});
  final BuddyMessage message;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final m = message;
    final r = m.reminder;
    final isReminder = m.kind == BuddyMessageKind.reminder && r != null;
    return Card(
      color: isReminder ? null : ChitColors.mint,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(children: [
          _avatar(m.fromUid, m.fromName, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s(isReminder ? 'buddySentYou' : 'buddyCheerFrom', {'name': m.fromName}),
                  style: TextStyle(fontWeight: isReminder ? FontWeight.w400 : FontWeight.w600, color: ChitColors.tealDeep)),
              if (isReminder) ...[
                const SizedBox(height: 2),
                Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                if (r.due != null) Text(s.localDue(r.due), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ]),
          ),
          if (isReminder)
            FilledButton(
              onPressed: () async {
                final nav = Navigator.of(context);
                final saved = await app.importShared(r);
                await app.buddy.dismiss(m);
                nav.push(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: saved.id)));
              },
              child: Text(s('save')),
            ),
          IconButton(icon: const Icon(Icons.close), tooltip: s('cancel'), onPressed: () => _run(context, () => app.buddy.dismiss(m))),
        ]),
      ),
    );
  }
}

/// A small text prompt used for phone, code, name and group dialogs.
Future<String?> _ask(BuildContext context,
    {required String title,
    String? body,
    required String hint,
    required String action,
    String initial = '',
    TextInputType? keyboard,
    bool caps = false}) {
  final s = S.of(context);
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (body != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(body)),
        TextField(
          controller: c,
          autofocus: true,
          keyboardType: keyboard,
          textCapitalization: caps ? TextCapitalization.characters : TextCapitalization.sentences,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: Text(action)),
      ],
    ),
  );
}

/// From Reminder Detail: pick a buddy and send them this reminder.
Future<void> sendToBuddy(BuildContext context, SharedReminder reminder) async {
  final s = S.of(context);
  final app = AppScope.read(context);
  final buddy = app.buddy;
  if (buddy.availability != BuddyAvailability.signedIn) {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuddyScreen()));
    return;
  }
  final groups = await buddy.groups().first;
  final people = <(BuddyGroup, BuddyProfile)>[];
  for (final g in groups) {
    var list = const <BuddyProfile>[];
    try {
      await for (final l in buddy.members(g).timeout(const Duration(seconds: 4))) {
        list = l;
        if (l.length >= g.members.length) break;
      }
    } on TimeoutException {
      // Use whoever has loaded.
    }
    for (final p in list) {
      if (p.uid != buddy.me?.uid && !people.any((x) => x.$2.uid == p.uid)) people.add((g, p));
    }
  }
  if (!context.mounted) return;
  final picked = await showModalBottomSheet<(BuddyGroup, BuddyProfile)>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(s('buddySendTo'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
        if (people.isEmpty)
          Padding(padding: const EdgeInsets.all(20), child: Text(s('buddyNoBuddies')))
        else
          for (final x in people)
            ListTile(
              leading: _avatar(x.$2.uid, x.$2.name),
              title: Text(x.$2.name),
              subtitle: Text(x.$1.name),
              trailing: const Icon(Icons.send_outlined),
              onTap: () => Navigator.pop(c, x),
            ),
        const SizedBox(height: 12),
      ]),
    ),
  );
  if (picked == null || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  await _run(context, () async {
    await buddy.sendReminder(picked.$1, picked.$2.uid, reminder);
    messenger.showSnackBar(SnackBar(content: Text(s('buddySentTo', {'name': picked.$2.name}))));
  });
}
