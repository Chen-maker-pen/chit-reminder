import 'package:home_widget/home_widget.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import 'reminder_time.dart';

/// Keeps the home-screen widget showing what is left today.
class WidgetService {
  static const appGroup = 'group.app.chit.reminder';
  static const androidName = 'ChitWidgetProvider';
  static const iosName = 'ChitWidget';

  static Future<void> init() async {
    try {
      await HomeWidget.setAppGroupId(appGroup);
    } catch (_) {}
  }

  static Future<void> update(AppState app) async {
    final s = S.forLang(app.prefs.language);
    final brief = app.todayBrief;
    final now = ReminderTime.inZone(app.now().toUtc(), app.deviceZone);
    final items = <String>[];
    for (final r in app.reminders.where((r) => !r.isDone)) {
      final b = app.bucket(r);
      if (b.name != 'today' && b.name != 'overdue') continue;
      final d = r.due!;
      final when = d.hasTime ? s.time(d.hour!, d.minute ?? 0) : '';
      items.add('${b.name == 'overdue' ? '⚠ ' : '• '}${when.isEmpty ? '' : '$when  '}${r.title}');
    }
    final summary = brief.total == 0 && brief.overdue == 0
        ? s('heroNone')
        : [
            if (brief.total > 0) s(brief.total == 1 ? 'heroOne' : 'heroSome', {'n': brief.total}),
            if (brief.overdue > 0) s('heroOverdue', {'n': brief.overdue}),
          ].join(' · ');
    try {
      await HomeWidget.saveWidgetData<String>('widget_title', '${s('today')} · ${s.date(now, withYear: false)}');
      await HomeWidget.saveWidgetData<String>('widget_summary', summary);
      await HomeWidget.saveWidgetData<String>('widget_items', items.take(5).join('\n'));
      await HomeWidget.updateWidget(androidName: androidName, iOSName: iosName);
    } catch (_) {
      // No widget support (tests, desktop) — nothing to update.
    }
  }
}
