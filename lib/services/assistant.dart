import '../models/models.dart';
import '../parsing/date_time_parser.dart';
import 'insights.dart';
import 'reminder_time.dart';

/// An answer from Ask Chit: a text key (looked up in the UI language), its
/// values, and the reminders it is about.
class AssistantReply {
  const AssistantReply(this.key, {this.args = const {}, this.items = const []});
  final String key;
  final Map<String, Object?> args;
  final List<Reminder> items;
}

/// Ask Chit runs behind this interface. v1 answers on the phone with rules,
/// in Myanmar, English and Chinese; an AI service can replace it later.
abstract class Assistant {
  AssistantReply answer(String question, {required List<Reminder> reminders, required List<Completion> log, required DateTime now, required String zone});
}

class LocalAssistant implements Assistant {
  const LocalAssistant([this.parser = const DateTimeParser()]);
  final DateTimeParser parser;

  static RegExp _re(String p) => RegExp(p, caseSensitive: false);
  static final _overdue = _re(r'overdue|late|missed|behind|forgot|ရက်ကျော်|လွတ်သွား|မေ့|过期|逾期|没做|忘了');
  static final _bring = _re(r'(?<![A-Za-z])bring|take with|ယူ(?:ခဲ့|လာ|သွား)|ယူရမ|带');
  static final _progress = _re(r'streak|how many|did i|progress|finished|done|ပြီးခဲ့|ဘယ်နှစ်ခု|完成|做了|进度');
  static final _next = _re(r'next|coming up|what now|နောက်တစ်ခု|နောက်ဆုံးထား|ဘာလုပ်ရမလဲ|下一个|接下来|下一件');
  static final _week = _re(r'week|ဒီအပတ်|တစ်ပတ်|အပတ်|本周|这周|这个星期|一周|这星期');
  static final _noDate = _re(r'no date|undated|someday|ရက်မသတ်မှတ်|没有日期|没日期');

  @override
  AssistantReply answer(String question,
      {required List<Reminder> reminders,
      required List<Completion> log,
      required DateTime now,
      required String zone}) {
    final q = question.trim();
    if (q.isEmpty) return const AssistantReply('askEmpty');
    final open = reminders.where((r) => !r.isDone).toList();
    final t = ReminderTime.inZone(now, zone);
    final today = DateTime(t.year, t.month, t.day);

    if (_overdue.hasMatch(q)) {
      final items = open.where((r) => r.due != null && ReminderTime.dueInstant(r)!.isBefore(now)).toList();
      return items.isEmpty
          ? const AssistantReply('askNoOverdue')
          : AssistantReply('askOverdue', args: {'n': items.length}, items: items);
    }

    // A day in the question: today, tomorrow, Friday, 明天, မနက်ဖြန်…
    final parsed = parser.parse(q, base: now);
    final day = parsed.date;

    if (_bring.hasMatch(q)) {
      final pool = day != null ? dueOn(open, day, zone) : _sorted(open).take(10).toList();
      final items = pool.where((r) => bringItems(r).isNotEmpty).toList();
      final things = {for (final r in items) ...bringItems(r)}.toList();
      return things.isEmpty
          ? const AssistantReply('askNothingToBring')
          : AssistantReply('askBring', args: {'what': things.join(', ')}, items: items);
    }

    if (_progress.hasMatch(q) && day == null) {
      final w = weekRecap(log, reminders, now, zone);
      return AssistantReply('askProgress', args: {'today': doneToday(log, now, zone), 'week': w.total, 'streak': w.streak});
    }

    if (_noDate.hasMatch(q)) {
      final items = open.where((r) => r.due == null).toList();
      return items.isEmpty
          ? const AssistantReply('askNothingNoDate')
          : AssistantReply('askNoDateList', args: {'n': items.length}, items: items);
    }

    if (_next.hasMatch(q) && day == null) {
      final upcoming = _sorted(open).where((r) => r.due != null && !ReminderTime.dueInstant(r)!.isBefore(now)).toList();
      return upcoming.isEmpty
          ? const AssistantReply('askNothingNext')
          : AssistantReply('askNext', args: {'title': upcoming.first.title}, items: [upcoming.first]);
    }

    if (_week.hasMatch(q) && day == null) {
      final end = DateTime(today.year, today.month, today.day + 7);
      final items = _sorted(open).where((r) {
        final d = r.due;
        if (d == null) return false;
        final local = d.hasTime ? ReminderTime.inZone(ReminderTime.dueInstant(r)!, zone) : d.naive;
        return !local.isBefore(today) && local.isBefore(end);
      }).toList();
      return items.isEmpty
          ? const AssistantReply('askWeekFree')
          : AssistantReply('askWeek', args: {'n': items.length}, items: items);
    }

    // Questions about a named task: "When is the report due?", "Lab ဘယ်တော့လဲ", "报告什么时候交".
    final named = _matchTitles(q, reminders);
    if (named.isNotEmpty) {
      final first = named.first;
      if (first.isDone) return AssistantReply('askFoundDone', args: {'title': first.title}, items: named);
      if (first.due == null) return AssistantReply('askFoundNoDate', args: {'title': first.title}, items: named);
      return AssistantReply('askFound', args: {'title': first.title}, items: named);
    }

    if (day != null) {
      final items = dueOn(open, day, zone);
      return items.isEmpty
          ? AssistantReply('askDayFree', args: {'day': day})
          : AssistantReply('askDay', args: {'n': items.length, 'day': day}, items: items);
    }

    return const AssistantReply('askDontKnow');
  }

  List<Reminder> _sorted(List<Reminder> list) => [...list]..sort((a, b) {
      final x = ReminderTime.dueInstant(a);
      final y = ReminderTime.dueInstant(b);
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });

  static final _stop = RegExp(
      r'^(?:the|a|an|is|my|due|when|what|for|to|do|i|have|of|and|on|in|at|ရန်|ဖို့|တက်ရန်|တင်ရန်|提交|的)$',
      caseSensitive: false);

  /// Reminders whose title words appear in the question.
  List<Reminder> _matchTitles(String q, List<Reminder> all) {
    final lower = q.toLowerCase();
    final scored = <(Reminder, int)>[];
    for (final r in all) {
      var score = 0;
      for (final w in r.title.toLowerCase().split(RegExp(r'[\s,.:;!?()·]+'))) {
        if (w.length < 2 || _stop.hasMatch(w)) continue;
        if (lower.contains(w)) {
          score += w.length;
        } else if (RegExp(r'[\u4e00-\u9fff]').hasMatch(w)) {
          // Chinese has no spaces: match two-character pieces (报告 in 报告提交).
          for (var i = 0; i + 2 <= w.length; i++) {
            final bi = w.substring(i, i + 2);
            if (!_stop.hasMatch(bi) && lower.contains(bi)) score += 2;
          }
        }
      }
      if (score > 0) scored.add((r, score + (r.isDone ? 0 : 100)));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final s in scored.take(5)) s.$1];
  }
}
