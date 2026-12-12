import 'dart:io';

import 'package:add_2_calendar/add_2_calendar.dart' as cal;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/reminder_time.dart';
import '../services/buddy_service.dart';
import '../services/share_codec.dart';
import 'buddy_screen.dart';
import '../widgets/common.dart';
import 'edit_screen.dart';

/// Screen 6: deadline, alert, note and the original message.
class DetailScreen extends StatelessWidget {
  const DetailScreen({super.key, required this.reminderId});
  final String reminderId;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final r = app.byId(reminderId);
    if (r == null) {
      return Scaffold(appBar: AppBar(), body: EmptyState(icon: Icons.search_off, title: s('noResults', {'q': ''})));
    }
    final scheme = Theme.of(context).colorScheme;
    final bucket = app.bucket(r);
    final source = app.sourceOf(r);
    final messenger = ScaffoldMessenger.of(context);

    final (statusKey, statusColor) = switch (bucket) {
      Bucket.overdue => ('status_overdue', scheme.error),
      Bucket.today => ('status_today', scheme.primary),
      Bucket.upcoming => ('status_upcoming', scheme.primary),
      Bucket.noDate => ('status_noDate', scheme.outline),
      Bucket.completed => ('status_completed', scheme.outline),
    };

    // Deadline in the zone it was saved in, and in the phone's zone if different.
    final due = r.due;
    final dueInstant = ReminderTime.dueInstant(r);
    final zoneDiffers = r.timeZone != app.deviceZone &&
        due != null &&
        due.hasTime &&
        ReminderTime.offsetLabel(r.timeZone, dueInstant!) != ReminderTime.offsetLabel(app.deviceZone, dueInstant);

    Future<void> snooze(Duration by) async {
      await app.snooze(r.id, by);
      final at = ReminderTime.nextAlert(app.byId(r.id)!);
      if (at != null) {
        messenger.showSnackBar(SnackBar(
          content: Text(s('snoozedTo', {'when': s.dateTime(ReminderTime.inZone(at, app.deviceZone))})),
        ));
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s('detailTitle')),
        actions: [
          IconButton(
            tooltip: s('share'),
            icon: const Icon(Icons.ios_share),
            onPressed: () => SharePlus.instance.share(ShareParams(
              text: ShareCodec.message(SharedReminder.of(r), when: s.localDue(r.due), footer: s('shareFooter')),
              subject: r.title,
            )),
          ),
          IconButton(
            tooltip: s('edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => EditScreen(reminderId: r.id))),
          ),
          IconButton(
            tooltip: s('delete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await _confirm(context, s('deleteConfirm'), s('deleteConfirmBody'), s('delete'));
              if (ok) {
                nav.pop();
                await app.delete(r.id);
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Chip(
            label: Text(s(statusKey)),
            labelStyle: TextStyle(color: statusColor),
            side: BorderSide(color: statusColor),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(height: 8),
          Text(r.title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    decoration: r.isDone ? TextDecoration.lineThrough : null,
                  )),
          const SizedBox(height: 16),
          _Row(
            icon: Icons.event,
            label: s('deadline'),
            children: [
              Text(dueLabel(context, r),
                  style: TextStyle(
                    fontSize: 16,
                    color: bucket == Bucket.overdue ? scheme.error : null,
                    fontWeight: FontWeight.w600,
                  )),
              if (due != null && due.hasTime)
                Text(
                  zoneDiffers
                      ? s('savedIn', {
                          'zone': zoneName(r.timeZone, lang: s.code),
                          'when': s.localDue(due),
                        })
                      : s('tzLabel', {
                          'name': zoneName(r.timeZone, lang: s.code),
                          'offset': ReminderTime.offsetLabel(r.timeZone, dueInstant!),
                        }),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              if (zoneDiffers)
                Text(
                  s('yourTime', {
                    'zone': zoneName(app.deviceZone, lang: s.code),
                    'when': s.dateTime(ReminderTime.inZone(dueInstant, app.deviceZone)),
                  }),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          _Row(
            icon: Icons.notifications_outlined,
            label: s('alertTime'),
            children: [
              Text(s.alertMode(r.alertMode)),
              AlertStatusLine(reminder: r),
              if (r.snoozedUntil != null && !r.isDone && r.snoozedUntil!.isAfter(app.now()))
                Text(
                  s('snoozedUntil', {'when': s.dateTime(ReminderTime.inZone(r.snoozedUntil!, app.deviceZone))}),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
          if (r.repeat != Repeat.none)
            _Row(icon: Icons.repeat, label: s('repeat'), children: [Text(s('repeat_${r.repeat.name}'))]),
          if (app.prepTime(r) != null)
            _Row(icon: Icons.lightbulb_outline, label: s('prepToggle'), children: [
              Text(s.dateTime(ReminderTime.inZone(app.prepTime(r)!, app.deviceZone))),
            ]),
          if (!app.notificationsAllowed && !r.isDone) const NotificationsOffBanner(),
          if (r.location != null) _Row(icon: Icons.place_outlined, label: s('location'), children: [Text(r.location!)]),
          if (r.note.isNotEmpty) _Row(icon: Icons.notes, label: s('note'), children: [Text(r.note)]),
          const SizedBox(height: 8),

          // ---- Action buttons
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (!r.isDone)
              FilledButton.icon(
                onPressed: () => completeWithCheer(context, r.id),
                icon: const Icon(Icons.check),
                label: Text(s('markDone')),
              )
            else
              FilledButton.tonalIcon(
                onPressed: () => app.reopen(r.id),
                icon: const Icon(Icons.undo),
                label: Text(s('reopen')),
              ),
            if (!r.isDone)
              MenuAnchor(
                builder: (context, controller, _) => OutlinedButton.icon(
                  onPressed: () => controller.isOpen ? controller.close() : controller.open(),
                  icon: const Icon(Icons.snooze),
                  label: Text(s('snooze')),
                ),
                menuChildren: [
                  MenuItemButton(onPressed: () => snooze(const Duration(minutes: 10)), child: Text(s('snooze10'))),
                  MenuItemButton(onPressed: () => snooze(const Duration(hours: 1)), child: Text(s('snooze1h'))),
                  MenuItemButton(
                    onPressed: () {
                      final n = ReminderTime.inZone(app.now().toUtc(), app.deviceZone);
                      final t = ReminderTime.at(
                          LocalDateTime(n.year, n.month, n.day + 1, 9, 0), app.deviceZone);
                      snooze(t.difference(app.now()));
                    },
                    child: Text(s('snoozeTomorrow')),
                  ),
                ],
              ),
            if (due != null)
              OutlinedButton.icon(
                onPressed: () {
                  final start = due.hasTime ? ReminderTime.at(due, r.timeZone).toLocal() : due.dateOnly;
                  cal.Add2Calendar.addEvent2Cal(cal.Event(
                    title: r.title,
                    description: r.note,
                    location: r.location,
                    startDate: start,
                    endDate: due.hasTime ? start.add(const Duration(hours: 1)) : start.add(const Duration(days: 1)),
                    allDay: !due.hasTime,
                    timeZone: r.timeZone,
                  ));
                },
                icon: const Icon(Icons.calendar_month_outlined),
                label: Text(s('addToCalendar')),
              ),
            if (!r.isDone && app.buddy.availability != BuddyAvailability.notConfigured)
              OutlinedButton.icon(
                onPressed: () => sendToBuddy(context, SharedReminder.of(r)),
                icon: const Icon(Icons.group_outlined),
                label: Text(s('buddySendTo')),
              ),
          ]),

          // ---- Original message
          const SizedBox(height: 24),
          Text(s('original'), style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          _SourceView(reminder: r, source: source),
        ],
      ),
    );
  }
}

Future<bool> _confirm(BuildContext context, String title, String body, String action) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(S.of(ctx)('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.children});
  final IconData icon;
  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 2),
              ...children,
            ]),
          ),
        ]),
      );
}

class _SourceView extends StatelessWidget {
  const _SourceView({required this.reminder, required this.source});
  final Reminder reminder;
  final Source? source;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final src = source;
    if (src == null) {
      return Text(s('manualEntry'), style: Theme.of(context).textTheme.bodyMedium);
    }
    final hasImage = src.imagePath != null && File(src.imagePath!).existsSync();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (src.sentOn != null)
            Text(s('sentOn', {'date': s.date(src.sentOn!)}), style: Theme.of(context).textTheme.bodySmall),
          if (hasImage) ...[
            const SizedBox(height: 8),
            GestureDetector(
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => Dialog(child: InteractiveViewer(child: Image.file(File(src.imagePath!)))),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: Image.file(File(src.imagePath!), fit: BoxFit.contain),
              ),
            ),
          ] else if (src.imageRemoved) ...[
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.hide_image_outlined, color: Theme.of(context).colorScheme.outline),
              const SizedBox(width: 8),
              Text(s('sourceRemoved'), style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            ]),
          ],
          if (src.kind == SourceKind.pastedText)
            Text(s('pastedText'), style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 8),
          SelectableText(src.text),
          if (hasImage)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final ok = await _confirm(context, s('removeOriginalConfirm'), s('removeOriginalBody'), s('delete'));
                  if (ok) await app.removeSourceImage(src.id);
                },
                icon: const Icon(Icons.hide_image_outlined),
                label: Text(s('removeOriginal')),
              ),
            ),
        ]),
      ),
    );
  }
}
