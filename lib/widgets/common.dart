import 'dart:ui' show ImageFilter;

import 'package:app_settings/app_settings.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/reminder_time.dart';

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
    return ListTile(
      onTap: onOpen,
      leading: Checkbox(
        value: r.isDone,
        onChanged: (v) async {
          final messenger = ScaffoldMessenger.of(context);
          if (v == true) {
            await app.markDone(r.id);
            messenger.showSnackBar(SnackBar(
              content: Text(s('markedDone')),
              action: SnackBarAction(label: s('undo'), onPressed: () => app.reopen(r.id)),
            ));
          } else {
            await app.reopen(r.id);
            messenger.showSnackBar(SnackBar(content: Text(s('reopened'))));
          }
        },
      ),
      title: Text(
        r.title,
        style: r.isDone
            ? TextStyle(decoration: TextDecoration.lineThrough, color: scheme.outline)
            : null,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showDate || r.due?.hasTime == true)
            Text(
              showDate ? dueLabel(context, r) : s.time(r.due!.hour!, r.due!.minute ?? 0),
              style: TextStyle(color: overdue ? scheme.error : null),
            ),
          if (!r.isDone) AlertStatusLine(reminder: r, dense: true),
        ],
      ),
      trailing: r.sourceId != null ? Icon(Icons.chat_bubble_outline, size: 18, color: scheme.outline) : null,
    );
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
