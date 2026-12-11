import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../services/reminder_time.dart';
import '../widgets/common.dart';
import 'add_screen.dart';
import 'detail_screen.dart';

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
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s('today')),
          Text(s.date(now), style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-today',
        onPressed: () => AddScreen.open(context),
        icon: const Icon(Icons.add),
        label: Text(s('add')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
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
              for (final r in overdue) ReminderTile(reminder: r, onOpen: () => open(r.id)),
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
              ExpansionTile(
                title: Text(s('doneToday', {'n': doneToday.length})),
                children: [for (final r in doneToday) ReminderTile(reminder: r, onOpen: () => open(r.id))],
              ),
          ],
        ],
      ),
    );
  }
}
