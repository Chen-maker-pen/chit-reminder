import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/reminder_time.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'add_screen.dart';
import 'ask_screen.dart';
import 'detail_screen.dart';
import 'recap_screen.dart';

/// Screen 1: a friendly morning-brief header, gentle check-ins for missed
/// items, then what is due today.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final overdue = app.inBucket(Bucket.overdue);
    final today = app.inBucket(Bucket.today);
    final upcomingCount = app.inBucket(Bucket.upcoming).length + app.inBucket(Bucket.noDate).length;
    final now = ReminderTime.inZone(app.now().toUtc(), app.deviceZone);
    final doneToday = app.inBucket(Bucket.completed).where((r) {
      final c = r.completedAt;
      if (c == null) return false;
      final l = ReminderTime.inZone(c, app.deviceZone);
      return l.year == now.year && l.month == now.month && l.day == now.day;
    }).toList();

    void open(String id) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: id)));

    final firstUse = app.reminders.isEmpty;

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-today',
        onPressed: () => AddScreen.open(context),
        icon: const Icon(Icons.add),
        label: Text(s('add')),
      ),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: _Hero(todayCount: today.length, overdueCount: overdue.length, doneCount: doneToday.length)),
        SliverList.list(children: [
          if (!app.notificationsAllowed) const NotificationsOffBanner(),
          if (firstUse)
            EmptyState(
              icon: Icons.mark_chat_read_outlined,
              title: s('firstUseTitle'),
              body: s('firstUseBody'),
              action: FilledButton.icon(
                onPressed: () => AddScreen.open(context),
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(s('addFirst')),
              ),
            )
          else ...[
            if (overdue.isNotEmpty) ...[
              SectionHeader('${s('overdue')} (${overdue.length})', color: Theme.of(context).colorScheme.error),
              for (final r in overdue) CheckInCard(reminder: r, onOpen: () => open(r.id)),
            ],
            if (today.isNotEmpty) ...[
              SectionHeader(s('today')),
              for (final r in today) ReminderTile(reminder: r, showDate: false, onOpen: () => open(r.id)),
            ],
            if (overdue.isEmpty && today.isEmpty)
              EmptyState(
                icon: Icons.wb_sunny_outlined,
                title: s('nothingToday'),
                body: s('nothingTodayBody', {'n': upcomingCount}),
              ),
            if (doneToday.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: ExpansionTile(
                  shape: const Border(),
                  title: Text(s('doneToday', {'n': doneToday.length})),
                  children: [for (final r in doneToday) ReminderTile(reminder: r, onOpen: () => open(r.id))],
                ),
              ),
          ],
          const SizedBox(height: 96),
        ]),
      ]),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.todayCount, required this.overdueCount, required this.doneCount});
  final int todayCount;
  final int overdueCount;
  final int doneCount;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final now = ReminderTime.inZone(app.now().toUtc(), app.deviceZone);
    final greet = now.hour < 12
        ? s('greetMorning')
        : now.hour < 17
            ? s('greetAfternoon')
            : s('greetEvening');
    final total = todayCount + doneCount;
    final streakDays = app.streakDays;
    final bring = app.todayBrief.bring;
    final headline = todayCount == 0
        ? s('heroNone')
        : todayCount == 1
            ? s('heroOne')
            : s('heroSome', {'n': todayCount});
    final top = MediaQuery.paddingOf(context).top;

    const onHero = Colors.white;
    final soft = Colors.white.withValues(alpha: 0.82);

    Widget pill(IconData icon, String text, {VoidCallback? onTap, Color? iconColor}) => Material(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: iconColor ?? onHero),
                const SizedBox(width: 6),
                Flexible(child: Text(text, style: const TextStyle(color: onHero, fontSize: 13, fontWeight: FontWeight.w600))),
              ]),
            ),
          ),
        );

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [ChitColors.teal, ChitColors.tealDeep],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(20, top + 18, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$greet 👋', style: TextStyle(color: soft, fontSize: 15)),
              const SizedBox(height: 2),
              Text(s.date(now, withYear: false), style: TextStyle(color: soft, fontSize: 13)),
              const SizedBox(height: 10),
              Text(headline,
                  style: const TextStyle(color: onHero, fontSize: 26, fontWeight: FontWeight.w800, height: 1.15)),
              if (overdueCount > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(s('heroOverdue', {'n': overdueCount}),
                      style: const TextStyle(color: Color(0xFFFFD2C4), fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
          const SizedBox(width: 12),
          _ProgressRing(done: doneCount, total: total),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          pill(Icons.local_fire_department,
              streakDays > 0 ? s('streakDays', {'n': streakDays}) : s('streakStart'),
              iconColor: ChitColors.sun),
          pill(Icons.insights_outlined, s('yourWeek'),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RecapScreen()))),
          if (bring.isNotEmpty) pill(Icons.backpack_outlined, s('bringToday', {'what': bring.take(2).join(', ')})),
        ]),
        const SizedBox(height: 14),
        Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AskScreen())),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                const Icon(Icons.auto_awesome, color: ChitColors.coral),
                const SizedBox(width: 10),
                Expanded(child: Text(s('askBar'), style: const TextStyle(color: Color(0xFF5B6966), fontSize: 15))),
                const Icon(Icons.mic_none, color: ChitColors.teal),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.done, required this.total});
  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final value = total == 0 ? 0.0 : done / total;
    return SizedBox(
      width: 74,
      height: 74,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: 74,
          height: 74,
          child: CircularProgressIndicator(
            value: value,
            strokeWidth: 7,
            strokeCap: StrokeCap.round,
            color: ChitColors.sun,
            backgroundColor: Colors.white.withValues(alpha: 0.2),
          ),
        ),
        Text(
          s.myanmar ? S.toMyanmarDigits('$done/$total') : '$done/$total',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ]),
    );
  }
}

/// "Still on for this?" for an overdue reminder: done, reschedule or drop.
class CheckInCard extends StatelessWidget {
  const CheckInCard({super.key, required this.reminder, required this.onOpen});
  final Reminder reminder;
  final VoidCallback onOpen;

  Future<void> _reschedule(BuildContext context) async {
    final app = AppScope.read(context);
    final now = app.now();
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(now.year, now.month, now.day + 1),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !context.mounted) return;
    final d = reminder.due;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: d?.hour ?? 9, minute: d?.minute ?? 0),
    );
    if (time == null) return;
    await app.update(reminder.copy()..due = LocalDateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final r = reminder;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      color: Color.alphaBlend(scheme.error.withValues(alpha: 0.06), Theme.of(context).cardTheme.color ?? scheme.surface),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.help_outline, size: 18, color: scheme.error),
              const SizedBox(width: 6),
              Text(s('checkInCard'), style: TextStyle(color: scheme.error, fontWeight: FontWeight.w600, fontSize: 13)),
            ]),
            const SizedBox(height: 6),
            Text(r.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            Text(dueLabel(context, r), style: TextStyle(color: scheme.error, fontSize: 13)),
            const SizedBox(height: 6),
            Wrap(spacing: 4, children: [
              TextButton.icon(
                onPressed: () => completeWithCheer(context, r.id),
                icon: const Icon(Icons.check, size: 18),
                label: Text(s('done')),
              ),
              TextButton.icon(
                onPressed: () => _reschedule(context),
                icon: const Icon(Icons.event_repeat, size: 18),
                label: Text(s('reschedule')),
              ),
              TextButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final copy = r.toJson();
                  await app.delete(r.id);
                  messenger.showSnackBar(SnackBar(
                    content: Text(s('dropped')),
                    action: SnackBarAction(
                      label: s('undo'),
                      onPressed: () => app.saveNew([Reminder.fromJson(copy)]),
                    ),
                  ));
                },
                icon: Icon(Icons.close, size: 18, color: scheme.outline),
                label: Text(s('drop'), style: TextStyle(color: scheme.outline)),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}
