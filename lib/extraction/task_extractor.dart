import '../parsing/date_time_parser.dart';

/// One reminder the app suggests from a chat message. The Review screen edits
/// these before anything is saved or scheduled.
class SuggestedTask {
  SuggestedTask({
    required this.title,
    required this.sentence,
    required this.parse,
    this.note = '',
    this.location,
  });

  String title;
  String note;
  String? location;

  /// The sentence the task came from (shown next to the suggestion).
  final String sentence;
  final DateTimeParse parse;
}

/// Turns message text into suggested tasks. v1 ships a rule-based extractor;
/// a cloud or on-device model can implement this later.
abstract class TaskExtractor {
  List<SuggestedTask> extract(String text, {required DateTime base});

  /// Re-reads only the date/time of one sentence against a new base date.
  DateTimeParse reparse(String sentence, {required DateTime base});
}

class RuleBasedTaskExtractor implements TaskExtractor {
  const RuleBasedTaskExtractor([this.parser = const DateTimeParser()]);

  final DateTimeParser parser;

  static final _noiseLine = RegExp(
    r'^\s*(?:\d{1,2}[:.]\d{2}\s*(?:[ap]\.?m\.?)?|today|yesterday|seen|delivered|'
    r'ဒီနေ့|မနေ့က|typing\.*)\s*$',
    caseSensitive: false,
  );

  static final _taskKeyword = RegExp(
    r'(?<![A-Za-z])(?:due|deadline|submit|hand in|remember|don.?t forget|bring|pay|'
    r'meeting|exam|quiz|class|lab|shift)(?![A-Za-z])|'
    r'မမေ့|တင်ရ|တင်ဖို့|ပေးရ|ရှိတယ်|ရှိမယ်|ရှိပါတယ်|လာခဲ့|သွားရ|ဖြေရ|အလုပ်ဆင်း|'
    r'提交|交|截止|记得|別忘|别忘|带|开会|考试|上课|实验|上班|缴|付',
    caseSensitive: false,
  );

  @override
  DateTimeParse reparse(String sentence, {required DateTime base}) =>
      parser.parse(sentence, base: base);

  @override
  List<SuggestedTask> extract(String text, {required DateTime base}) {
    final sentences = splitSentences(text);
    final tasks = <SuggestedTask>[];
    final leadingNotes = <String>[];

    for (final s in sentences) {
      final parse = parser.parse(s, base: base);
      final isTask = !parse.isEmpty || _taskKeyword.hasMatch(s);
      final attachAsNote = parse.isEmpty && tasks.isNotEmpty && !_isStandaloneTask(s);
      if (isTask && !attachAsNote) {
        final location = _location(s);
        tasks.add(SuggestedTask(
          title: makeTitle(s, parse, location: location),
          sentence: s,
          parse: parse,
          location: location,
        ));
      } else if (tasks.isNotEmpty) {
        final t = tasks.last;
        t.note = t.note.isEmpty ? s : '${t.note}\n$s';
      } else {
        leadingNotes.add(s);
      }
    }

    if (tasks.isEmpty && leadingNotes.isNotEmpty) {
      final all = leadingNotes.join(' ');
      final parse = parser.parse(all, base: base);
      tasks.add(SuggestedTask(title: makeTitle(all, parse), sentence: all, parse: parse));
    } else if (leadingNotes.isNotEmpty) {
      final first = tasks.first;
      final lead = leadingNotes.join('\n');
      first.note = first.note.isEmpty ? lead : '$lead\n${first.note}';
    }
    return tasks;
  }

  /// "Report တင်ဖို့ မမေ့နဲ့" is its own task even without a date.
  bool _isStandaloneTask(String s) =>
      RegExp(r'တင်ရ|တင်ဖို့|submit|deadline|(?<![A-Za-z])due(?![A-Za-z])|提交|截止',
              caseSensitive: false)
          .hasMatch(s);

  static List<String> splitSentences(String text) {
    final out = <String>[];
    for (final rawLine in text.split(RegExp(r'[\r\n]+'))) {
      final line = rawLine.trim();
      if (line.isEmpty || _noiseLine.hasMatch(line)) continue;
      // Split on ။ ! ? and on a full stop followed by a space or the end,
      // but not inside 20.12.2026 or 5.30pm.
      final parts = line.split(RegExp(r'(?<=[။!?。！？；])\s*|(?<![ap]\.m|[AP]\.M)\.(?=\s|$)\s*|၊\s*(?=\S)'));
      for (final p in parts) {
        final t = p.trim().replaceAll(RegExp(r'^[-•*]\s*'), '');
        if (t.isNotEmpty && RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t)) {
          out.add(t.replaceAll(RegExp(r'[။.]+$'), '').trim());
        }
      }
    }
    return out.where((s) => s.isNotEmpty).toList();
  }

  static final _locationRe = RegExp(
    r'(?:(?<![A-Za-z])(?:at|in|@)\s+)?((?:Room|Rm|Hall|Block|Level|Library|Building|Lecture Hall|LT)\s*[A-Za-z0-9-]*\d[A-Za-z0-9-]*|Library)',
    caseSensitive: false,
  );

  String? _location(String s) {
    final m = _locationRe.firstMatch(normalizeDigits(s));
    return m?.group(1)?.trim();
  }

  static const _classNouns = {
    'lab', 'class', 'lecture', 'tutorial', 'seminar', 'workshop', 'meeting',
    'အတန်း', 'အစည်းအဝေး', 'သင်တန်း',
  };
  static const _examNouns = {'exam', 'quiz', 'test', 'စာမေးပွဲ'};

  /// Builds a short title such as "Lab တက်ရန်" or "Report တင်ရန်".
  String makeTitle(String sentence, DateTimeParse parse, {String? location}) {
    // Blank out the date/time phrases.
    final chars = sentence.split('');
    for (final sp in parse.spans) {
      for (var i = sp.start; i < sp.end && i < chars.length; i++) {
        chars[i] = ' ';
      }
    }
    var rest = chars.join();
    if (location != null) rest = rest.replaceFirst(location, ' ');

    final english = !RegExp(r'[က-႟]').hasMatch(rest.replaceAll(RegExp(r'[၀-၉]'), ''));
    String clean(String s) => s
        .replaceAll(
            RegExp(
                r'နောက်ဆုံး|မမေ့ပါနဲ့|မမေ့နဲ့|ရပါမယ်|ရမယ်|ရှိပါတယ်|ရှိတယ်|ရှိမယ်|ဖို့|ကို|မှာ|နော်|ပါ(?=\s|$)|'
                r'အထိ|မတိုင်ခင်|ကြေညာချက်|(?<![A-Za-z])(?:by|at|on|before|until|due|deadline|the|please|pls|is|are|will|be|we|have|has|a|an|in|from|o.?clock|don.?t forget to|remember to|this|next)(?![A-Za-z])',
                caseSensitive: false),
            ' ')
        .replaceAll(RegExp(r'(?:之前|以前|前(?=提交|交)|记得|别忘了|別忘了|一定要|请|要|的时候)'), ' ')
        .replaceAll(RegExp(r'[,:;!?။၊()\[\]"，。！？；：]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

    if (!english) {
      String nounBefore(RegExp verb) {
        final idx = rest.indexOf(verb);
        return clean(idx < 0 ? rest : rest.substring(0, idx));
      }

      final submit = RegExp(r'တင်(?:ရ|ဖို့|ပေး|မယ်|ရန်)');
      if (submit.hasMatch(rest)) {
        final n = nounBefore(submit);
        if (n.isNotEmpty) return '${cap(n)} တင်ရန်';
      }
      final bring = RegExp(r'ယူ(?:ခဲ့|လာ)');
      if (bring.hasMatch(rest)) {
        final n = nounBefore(bring);
        if (n.isNotEmpty) return '${cap(n)} ယူလာရန်';
      }
      final pay = RegExp(r'ပေး(?:ရ|ဖို့|ရန်)');
      if (pay.hasMatch(rest) && rest.contains(RegExp(r'fee|ကြေး|ငွေ|bill', caseSensitive: false))) {
        final n = nounBefore(pay);
        if (n.isNotEmpty) return '${cap(n)} ပေးရန်';
      }
      if (RegExp(r'ရှိ(?:တယ်|မယ်|ပါတယ်)').hasMatch(rest)) {
        final n = clean(rest);
        final lower = n.toLowerCase();
        if (_examNouns.any(lower.contains)) return '${cap(n)} ဖြေရန်';
        if (_classNouns.any(lower.contains)) return '${cap(n)} တက်ရန်';
        if (n.isNotEmpty) return cap(n);
      }
    }

    final t = clean(rest);
    if (t.isEmpty) return sentence.length > 60 ? '${sentence.substring(0, 60)}…' : sentence;
    return cap(t.length > 60 ? '${t.substring(0, 60)}…' : t);
  }
}
