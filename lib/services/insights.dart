import '../models/models.dart';
import 'reminder_time.dart';

/// What the morning brief says about one day.
class BriefSummary {
  const BriefSummary({required this.total, required this.overdue, required this.titles, required this.bring});
  final int total;
  final int overdue;
  final List<String> titles;

  /// Things to bring, pulled from notes ("ID card ယူခဲ့ပါ", "bring laptop", "带学生证").
  final List<String> bring;
}

final _bringRe = RegExp(
  r'(?:(?<![A-Za-z])bring\s+(?:your\s+|the\s+|a\s+)?([^.,;\n]+))|([^\s။,]+(?:\s+[^\s။,]+)?)\s*ယူ(?:ခဲ့|လာ)|带\s*([^，。,.\s]+)',
  caseSensitive: false,
);

/// Short "bring" items found in a reminder's note or title.
List<String> bringItems(Reminder r) {
  final out = <String>[];
  for (final m in _bringRe.allMatches('${r.note}\n${r.title}')) {
    final v = (m.group(1) ?? m.group(2) ?? m.group(3))?.trim();
    if (v != null && v.isNotEmpty && v.length <= 40) out.add(v);
  }
  return out;
}

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

/// The reminders due on the local calendar [day] (phone zone).
List<Reminder> dueOn(Iterable<Reminder> all, DateTime day, String zone) => [
      for (final r in all)
        if (!r.isDone && r.due != null)
          if (_sameDay(
              r.due!.hasTime ? ReminderTime.inZone(ReminderTime.dueInstant(r)!, zone) : r.due!.naive, day))
            r,
    ]..sort((a, b) => ReminderTime.dueInstant(a)!.compareTo(ReminderTime.dueInstant(b)!));

/// Brief for [day], as it will look at [at] (the moment the brief is sent).
BriefSummary briefFor(Iterable<Reminder> all, DateTime day, DateTime at, String zone) {
  final today = dueOn(all, day, zone);
  final overdue = all.where((r) => !r.isDone && r.due != null && ReminderTime.dueInstant(r)!.isBefore(at)).length;
  return BriefSummary(
    total: today.length,
    overdue: overdue,
    titles: [for (final r in today) r.title],
    bring: [for (final r in today) ...bringItems(r)],
  );
}

/// Days in a row (ending today, or yesterday if nothing is done yet today)
/// with at least one thing finished.
int streak(List<Completion> log, DateTime now, String zone) {
  final days = <DateTime>{
    for (final c in log)
      () {
        final l = ReminderTime.inZone(c.at, zone);
        return DateTime(l.year, l.month, l.day);
      }(),
  };
  final t = ReminderTime.inZone(now, zone);
  var day = DateTime(t.year, t.month, t.day);
  if (!days.contains(day)) day = DateTime(day.year, day.month, day.day - 1);
  var n = 0;
  while (days.contains(day)) {
    n++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return n;
}

int doneToday(List<Completion> log, DateTime now, String zone) {
  final t = ReminderTime.inZone(now, zone);
  return log.where((c) => _sameDay(ReminderTime.inZone(c.at, zone), t)).length;
}

class WeekRecap {
  const WeekRecap({
    required this.days,
    required this.counts,
    required this.total,
    required this.onTime,
    required this.bestDay,
    required this.streak,
    required this.stillOpen,
  });

  /// The last seven days, oldest first, and how much was finished on each.
  final List<DateTime> days;
  final List<int> counts;
  final int total;
  final int onTime;
  final DateTime? bestDay;
  final int streak;
  final int stillOpen;

  int get onTimePercent => total == 0 ? 0 : (onTime * 100 / total).round();
}

WeekRecap weekRecap(List<Completion> log, Iterable<Reminder> all, DateTime now, String zone) {
  final t = ReminderTime.inZone(now, zone);
  final days = [for (var i = 6; i >= 0; i--) DateTime(t.year, t.month, t.day - i)];
  final counts = List.filled(7, 0);
  var onTime = 0;
  for (final c in log) {
    final l = ReminderTime.inZone(c.at, zone);
    for (var i = 0; i < 7; i++) {
      if (_sameDay(l, days[i])) {
        counts[i]++;
        if (c.onTime) onTime++;
      }
    }
  }
  final total = counts.fold(0, (a, b) => a + b);
  var best = -1;
  for (var i = 0; i < 7; i++) {
    if (counts[i] > 0 && (best < 0 || counts[i] >= counts[best])) best = i;
  }
  return WeekRecap(
    days: days,
    counts: counts,
    total: total,
    onTime: onTime,
    bestDay: best < 0 ? null : days[best],
    streak: streak(log, now, zone),
    stillOpen: all.where((r) => !r.isDone).length,
  );
}

/// Which cheer to show after marking something done.
String cheerKey({required int doneTodayCount, required int leftToday}) {
  if (leftToday == 0 && doneTodayCount > 1) return 'cheerAllDone';
  if (doneTodayCount == 1) return 'cheerFirst';
  if (doneTodayCount % 5 == 0) return 'cheerFive';
  return 'cheerCount';
}

/// "Big" deadlines get a prep reminder by default.
final _bigWork = RegExp(
  r'(?<![A-Za-z])(?:assignment|report|project|essay|thesis|presentation|exam|midterm|final|test|quiz)(?![A-Za-z])|'
  r'စာမေးပွဲ|တင်ရန်|ပရောဂျက်|报告|作业|论文|考试|项目|演讲',
  caseSensitive: false,
);

bool looksBig(String title) => _bigWork.hasMatch(title);
