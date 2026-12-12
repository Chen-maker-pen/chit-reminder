import 'dart:ui' show ImageFilter;

import 'package:app_settings/app_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/reminder_time.dart';
import '../theme.dart';

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope).notifier!;
}

Future<void> openNotificationSettings() =>
    AppSettings.openAppSettings(type: AppSettingsType.notification);

Future<void> openAppSettingsPage() => AppSettings.openAppSettings();

/// Shown on Today and after Save when notifications are not allowed.
class NotificationsOffBanner extends StatelessWidget {
  const NotificationsOffBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.notifications_off_outlined, color: scheme.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(s('notifOffTitle'),
                    style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onErrorContainer)),
              ),
            ]),
            const SizedBox(height: 6),
            Text(s('notifOffBody'), style: TextStyle(color: scheme.onErrorContainer)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton.tonal(
                onPressed: () async {
                  final ok = await app.requestNotificationPermission();
                  if (!ok) await openNotificationSettings();
                },
                child: Text(s('turnOn')),
              ),
              TextButton(onPressed: openNotificationSettings, child: Text(s('openSettings'))),
            ]),
          ],
        ),
      ),
    );
  }
}

/// "Alert set · Fri 4:45 PM" / "Saved · Notifications off" etc.
class AlertStatusLine extends StatelessWidget {
  const AlertStatusLine({super.key, required this.reminder, this.dense = false});
  final Reminder reminder;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final info = app.alertInfo(reminder);
    final scheme = Theme.of(context).colorScheme;
    final (icon, color) = switch (info.state) {
      AlertState.scheduled => (Icons.notifications_active_outlined, scheme.primary),
      AlertState.notificationsOff => (Icons.notifications_off_outlined, scheme.error),
      AlertState.needsTime => (Icons.schedule, scheme.tertiary),
      AlertState.passed => (Icons.notifications_none, scheme.outline),
      AlertState.noAlert => (Icons.notifications_none, scheme.outline),
      AlertState.done => (Icons.check_circle_outline, scheme.outline),
    };
    final when = info.at == null
        ? ''
        : s.dateTime(ReminderTime.inZone(info.at!, app.deviceZone));
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: dense ? 14 : 18, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: Text(
          s('st_${info.state.name}', {'when': when}),
          style: TextStyle(color: color, fontSize: dense ? 12 : 14),
        ),
      ),
    ]);
  }
}

String zoneNameFor(String zone, S s) => zoneName(zone, lang: s.code);

/// Deadline as the phone sees it.
String dueLabel(BuildContext context, Reminder r) {
  final s = S.of(context);
  final app = AppScope.of(context);
  final d = r.due;
  if (d == null) return s('noDate');
  if (!d.hasTime) return s.date(d.dateOnly);
  final local = ReminderTime.inZone(ReminderTime.dueInstant(r)!, app.deviceZone);
  return s.dateTime(local);
}

/// Marks done, then cheers (with Undo).
Future<void> completeWithCheer(BuildContext context, String id) async {
  final s = S.of(context);
  final app = AppScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final cheer = await app.markDone(id);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Row(children: [
      const Icon(Icons.celebration_outlined, color: ChitColors.sun),
      const SizedBox(width: 10),
      Expanded(child: Text(cheer == null ? s('markedDone') : s(cheer, {'n': app.doneTodayCount}))),
    ]),
    action: SnackBarAction(label: s('undo'), onPressed: app.undoLastDone),
  ));
}

class ReminderTile extends StatelessWidget {
  const ReminderTile({super.key, required this.reminder, required this.onOpen, this.showDate = true});
  final Reminder reminder;
  final VoidCallback onOpen;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final r = reminder;
    final overdue = app.bucket(r) == Bucket.overdue;
    final scheme = Theme.of(context).colorScheme;
    final accent = r.isDone ? scheme.outline : overdue ? scheme.error : scheme.primary;
    final timeText = r.due?.hasTime == true && !showDate ? s.time(r.due!.hour!, r.due!.minute ?? 0) : null;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(width: 5, color: accent),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Center(
                child: IconButton(
                  tooltip: r.isDone ? s('reopen') : s('markDone'),
                  icon: Icon(r.isDone ? Icons.check_circle : Icons.radio_button_unchecked,
                      color: r.isDone ? scheme.primary : scheme.outline, size: 28),
                  onPressed: () async {
                    if (r.isDone) {
                      await app.reopen(r.id);
                    } else {
                      await completeWithCheer(context, r.id);
                    }
                  },
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 12, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    r.title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      decoration: r.isDone ? TextDecoration.lineThrough : null,
                      color: r.isDone ? scheme.outline : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (showDate || timeText != null)
                      _Meta(Icons.schedule, timeText ?? dueLabel(context, r), color: overdue ? scheme.error : null),
                    if (r.repeat != Repeat.none) _Meta(Icons.repeat, s('repeat_${r.repeat.name}')),
                    if (r.location != null) _Meta(Icons.place_outlined, r.location!),
                    if (r.sourceId != null) const _Meta(Icons.chat_bubble_outline, ''),
                  ]),
                  if (!r.isDone) ...[
                    const SizedBox(height: 4),
                    AlertStatusLine(reminder: r, dense: true),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text, {this.color});
  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: c),
      if (text.isNotEmpty) ...[
        const SizedBox(width: 4),
        Flexible(child: Text(text, style: TextStyle(fontSize: 13, color: c))),
      ],
    ]);
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(text,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: color ?? Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w600,
                )),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 56, color: t.colorScheme.primary.withValues(alpha: 0.6)),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: t.textTheme.titleMedium),
          if (body != null) ...[
            const SizedBox(height: 8),
            Text(body!, textAlign: TextAlign.center, style: t.textTheme.bodyMedium),
          ],
          if (action != null) ...[const SizedBox(height: 20), action!],
        ]),
      ),
    );
  }
}

/// A chat-bubble mock used for the prototype's sample "screenshots".
class ChatMock extends StatelessWidget {
  const ChatMock({super.key, required this.sender, required this.messages, this.blurred = false});
  final String sender;
  final List<String> messages;
  final bool blurred;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      color: const Color(0xFFE5DDD5),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(6)),
              child: const Text('Today', style: TextStyle(fontSize: 11)),
            ),
          ),
          const SizedBox(height: 8),
          if (messages.isEmpty)
            Container(height: 120, color: Colors.black26)
          else
            for (final m in messages)
              Container(
                margin: const EdgeInsets.only(bottom: 6, right: 40),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(sender,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.teal)),
                  const SizedBox(height: 2),
                  Text(m, style: const TextStyle(color: Colors.black87)),
                  const Align(
                    alignment: Alignment.bottomRight,
                    child: Text('9:41 PM', style: TextStyle(fontSize: 10, color: Colors.black45)),
                  ),
                ]),
              ),
        ],
      ),
    );
    if (!blurred) return content;
    return ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 1.6, sigmaY: 1.6), child: content);
  }
}
