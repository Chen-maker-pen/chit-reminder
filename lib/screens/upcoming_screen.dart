import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/reminder_time.dart';
import '../widgets/common.dart';
import 'add_screen.dart';
import 'detail_screen.dart';

enum _Tab { upcoming, noDate, completed }

/// Screen 5: later dates, undated tasks and completed ones, with search.
class UpcomingScreen extends StatefulWidget {
  const UpcomingScreen({super.key});

  @override
  State<UpcomingScreen> createState() => _UpcomingScreenState();
}

class _UpcomingScreenState extends State<UpcomingScreen> {
  _Tab _tab = _Tab.upcoming;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(String id) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: id)));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final q = _search.text.trim();

    Widget body;
    if (q.isNotEmpty) {
      final results = app.search(q);
      body = results.isEmpty
          ? EmptyState(icon: Icons.search_off, title: s('noResults', {'q': q}))
          : ListView(children: [for (final r in results) ReminderTile(reminder: r, onOpen: () => _open(r.id))]);
    } else {
      final items = switch (_tab) {
        _Tab.upcoming => app.inBucket(Bucket.upcoming),
        _Tab.noDate => app.inBucket(Bucket.noDate),
        _Tab.completed => app.inBucket(Bucket.completed),
      };
      if (items.isEmpty) {
        body = switch (_tab) {
          _Tab.upcoming => EmptyState(
              icon: Icons.event_available_outlined, title: s('noUpcoming'), body: s('noUpcomingBody')),
          _Tab.noDate => EmptyState(icon: Icons.inbox_outlined, title: s('noNoDate')),
          _Tab.completed => EmptyState(icon: Icons.task_alt, title: s('noCompleted')),
        };
      } else if (_tab == _Tab.upcoming) {
        // Group by day as the phone sees it.
        final groups = <DateTime, List<Reminder>>{};
        for (final r in items) {
          final d = r.due!;
          final day = d.hasTime
              ? ReminderTime.inZone(ReminderTime.dueInstant(r)!, app.deviceZone)
              : d.dateOnly;
          groups.putIfAbsent(DateTime(day.year, day.month, day.day), () => []).add(r);
        }
        final now = ReminderTime.inZone(app.now().toUtc(), app.deviceZone);
        final tomorrow = DateTime(now.year, now.month, now.day + 1);
        body = ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          for (final e in groups.entries) ...[
            SectionHeader(e.key == tomorrow ? '${s('tomorrow')} · ${s.date(e.key)}' : s.date(e.key)),
            for (final r in e.value) ReminderTile(reminder: r, showDate: false, onOpen: () => _open(r.id)),
          ],
        ]);
      } else {
        body = ListView(padding: const EdgeInsets.only(bottom: 96), children: [
          for (final r in items) ReminderTile(reminder: r, onOpen: () => _open(r.id)),
        ]);
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(s('upcoming'))),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-upcoming',
        onPressed: () => AddScreen.open(context),
        icon: const Icon(Icons.add),
        label: Text(s('add')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SearchBar(
            controller: _search,
            hintText: s('search'),
            leading: const Icon(Icons.search),
            trailing: [
              if (q.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_search.clear),
                ),
            ],
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (q.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedButton<_Tab>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: _Tab.upcoming, label: Text(s('upcoming'))),
                ButtonSegment(value: _Tab.noDate, label: Text(s('noDate'))),
                ButtonSegment(value: _Tab.completed, label: Text(s('completed'))),
              ],
              selected: {_tab},
              onSelectionChanged: (v) => setState(() => _tab = v.first),
            ),
          ),
        if (!app.notificationsAllowed && q.isEmpty) const NotificationsOffBanner(),
        Expanded(child: body),
      ]),
    );
  }
}
