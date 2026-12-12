// Rule-based Myanmar / English date-time parser.
//
// It reads one chat sentence and finds the date and time it talks about,
// relative to a "base date" (the day the message was sent). It never guesses
// silently where the requirements say to ask: it reports AM/PM ambiguity,
// day/month ambiguity (03/04), past dates, and several dates or times in one
// sentence so the Review screen can ask the user.

/// Myanmar digits ၀–၉ become ASCII 0–9. Both are one UTF-16 code unit, so
/// offsets in the normalized string match offsets in the original.
String normalizeDigits(String input) {
  final buf = StringBuffer();
  for (final unit in input.codeUnits) {
    if (unit >= 0x1040 && unit <= 0x1049) {
      buf.writeCharCode(0x30 + unit - 0x1040);
    } else {
      buf.writeCharCode(unit);
    }
  }
  return buf.toString();
}

enum DayPeriod { am, pm }

/// A number written as digits or Chinese numerals (五, 十二, 二十五, 两).
const _cnNum = r'(\d{1,2}|[零一二两三四五六七八九十]{1,3})';

int? cnToInt(String s) {
  final d = int.tryParse(s);
  if (d != null) return d;
  const digits = {'零': 0, '一': 1, '二': 2, '两': 2, '三': 3, '四': 4, '五': 5, '六': 6, '七': 7, '八': 8, '九': 9};
  if (!s.contains('十')) return s.length == 1 ? digits[s] : null;
  final parts = s.split('十');
  final tens = parts[0].isEmpty ? 1 : digits[parts[0]];
  final ones = parts.length < 2 || parts[1].isEmpty ? 0 : digits[parts[1]];
  if (tens == null || ones == null) return null;
  return tens * 10 + ones;
}

class TextSpan {
  const TextSpan(this.start, this.end);
  final int start;
  final int end;
  bool overlaps(TextSpan o) => start < o.end && o.start < end;
}

class DateTimeParse {
  DateTimeParse({
    this.date,
    this.hour,
    this.minute,
    this.needsAmPm = false,
    this.dateOptions = const [],
    this.relativeToBase = false,
    this.multipleDates = false,
    this.multipleTimes = false,
    this.isPast = false,
    this.datePhrase,
    this.timePhrase,
    this.spans = const [],
  });

  /// Date only (time part is midnight). Null when no date was found, or when
  /// the date is ambiguous (see [dateOptions]).
  final DateTime? date;

  /// 0–23. When [needsAmPm] is true this is the best guess and the UI must
  /// ask the user to confirm morning or evening.
  final int? hour;
  final int? minute;
  final bool needsAmPm;

  /// Two or more readings of a numeric date such as 03/04.
  final List<DateTime> dateOptions;

  /// True when the date depends on the base date (tomorrow, Friday, today,
  /// a bare time). The UI confirms the message-sent date for these.
  final bool relativeToBase;
  final bool multipleDates;
  final bool multipleTimes;

  /// The resolved date/time is before the base moment.
  final bool isPast;
  final String? datePhrase;
  final String? timePhrase;
  final List<TextSpan> spans;

  bool get hasDate => date != null || dateOptions.isNotEmpty;
  bool get hasTime => hour != null;
  bool get isEmpty => !hasDate && !hasTime;
}

class _Match {
  _Match(this.span, this.phrase);
  final TextSpan span;
  final String phrase;
}

class _DateMatch extends _Match {
  _DateMatch(super.span, super.phrase,
      {this.date, this.options = const [], this.relative = false});
  final DateTime? date;
  final List<DateTime> options;
  final bool relative;
}

class _TimeMatch extends _Match {
  _TimeMatch(super.span, super.phrase,
      {required this.hour,
      required this.minute,
      this.period,
      this.is24h = false});
  int hour; // as written (1–12 or 0–23)
  final int minute;
  DayPeriod? period;
  bool is24h;
}

const _englishMonths = {
  'jan': 1, 'january': 1, 'feb': 2, 'february': 2, 'mar': 3, 'march': 3,
  'apr': 4, 'april': 4, 'may': 5, 'jun': 6, 'june': 6, 'jul': 7, 'july': 7,
  'aug': 8, 'august': 8, 'sep': 9, 'sept': 9, 'september': 9, 'oct': 10,
  'october': 10, 'nov': 11, 'november': 11, 'dec': 12, 'december': 12,
};

const _myanmarMonths = {
  'ဇန်နဝါရီ': 1, 'ဖေဖော်ဝါရီ': 2, 'မတ်': 3, 'ဧပြီ': 4, 'မေ': 5, 'ဇွန်': 6,
  'ဇူလိုင်': 7, 'ဩဂုတ်': 8, 'သြဂုတ်': 8, 'ဪဂုတ်': 8, 'စက်တင်ဘာ': 9,
  'အောက်တိုဘာ': 10, 'နိုဝင်ဘာ': 11, 'ဒီဇင်ဘာ': 12,
};

const _englishWeekdays = {
  'monday': 1, 'mon': 1, 'tuesday': 2, 'tue': 2, 'tues': 2,
  'wednesday': 3, 'wed': 3, 'thursday': 4, 'thu': 4, 'thur': 4, 'thurs': 4,
  'friday': 5, 'fri': 5, 'saturday': 6, 'sat': 6, 'sunday': 7, 'sun': 7,
};

const _myanmarWeekdays = {
  'တနင်္လာ': 1, 'တနင်လာ': 1, 'အင်္ဂါ': 2, 'အင်ဂါ': 2, 'ဗုဒ္ဓဟူး': 3,
  'ဗုဒ်ဓဟူး': 3, 'ကြာသပတေး': 4, 'သောကြာ': 5, 'စနေ': 6, 'တနင်္ဂနွေ': 7,
  'တနင်ဂနွေ': 7,
};

String _alt(Iterable<String> words) {
  final list = words.toList()..sort((a, b) => b.length.compareTo(a.length));
  return list.map(RegExp.escape).join('|');
}

class DateTimeParser {
  const DateTimeParser();

  /// [base] is the day (and, for "is it in the past", the moment) the message
  /// was sent. For 03/04 both readings are offered, day-first first.
  DateTimeParse parse(String text, {required DateTime base}) {
    final norm = normalizeDigits(text);
    final baseDay = DateTime(base.year, base.month, base.day);
    final dates = <_DateMatch>[];
    final times = <_TimeMatch>[];
    final taken = <TextSpan>[];

    bool free(TextSpan s) => !taken.any((t) => t.overlaps(s));
    void take(TextSpan s) => taken.add(s);

    // ---- Relative day words (match before periods: မနက်ဖြန် contains မနက်).
    final relWords = <String, int>{
      'day after tomorrow': 2, 'tomorrow': 1, 'tmr': 1, 'tmrw': 1,
      'today': 0, 'tonight': 0, 'this evening': 0, 'this morning': 0,
      'this afternoon': 0,
      'သဘက်ခါ': 2, 'သန်ဘက်ခါ': 2, 'မနက်ဖြန်': 1, 'မနက်ဖန်': 1,
      'နက်ဖြန်': 1, 'ဒီနေ့': 0, 'ယနေ့': 0, 'ဒီည': 0, 'ဒီညနေ': 0,
      'ဒီမနက်': 0, 'ဒီနေ့ည': 0,
      '大后天': 3, '後天': 2, '后天': 2, '明天': 1, '明日': 1, '今天': 0, '今日': 0, '今晚': 0,
    };
    final relRe = RegExp('(?<![A-Za-z])(${_alt(relWords.keys)})(?![A-Za-z])',
        caseSensitive: false);
    for (final m in relRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      final word = m.group(1)!.toLowerCase();
      final offset = relWords[word] ?? relWords[m.group(1)!]!;
      dates.add(_DateMatch(span, m.group(0)!,
          date: baseDay.add(Duration(days: offset)), relative: true));
      take(span);
    }

    // ---- Numeric dates: 20/12/2026, 03/04, 20-12, 20.12.2026
    final numRe = RegExp(
        r'(?<![\d:])(\d{1,4})([/\-.])(\d{1,2})(?:\2(\d{2,4}))?(?![\d:])');
    for (final m in numRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      final sep = m.group(2)!;
      final a = int.parse(m.group(1)!);
      final b = int.parse(m.group(3)!);
      final yStr = m.group(4);
      // "5.30" is more likely a time; only treat dots as a date with a year.
      if (sep == '.' && yStr == null) continue;
      if (m.group(1)!.length == 4) {
        // yyyy-mm-dd
        if (yStr == null) continue;
        final d = _validDate(a, b, int.parse(yStr));
        if (d == null) continue;
        dates.add(_DateMatch(span, m.group(0)!, date: d));
        take(span);
        continue;
      }
      int? year = yStr == null ? null : int.parse(yStr);
      if (year != null && year < 100) year += 2000;
      final options = <DateTime>[];
      final dayFirst = _resolveYear(a, b, year, baseDay);
      final monthFirst = _resolveYear(b, a, year, baseDay);
      if (dayFirst != null) options.add(dayFirst);
      if (monthFirst != null && a != b) options.add(monthFirst);
      if (options.isEmpty) continue;
      dates.add(_DateMatch(span, m.group(0)!,
          date: options.length == 1 ? options.first : null,
          options: options.length > 1 ? options : const [],
          relative: year == null));
      take(span);
    }

    // ---- English month names: 5 Dec, Dec 5th, December 5, 2026
    final monAlt = _alt(_englishMonths.keys);
    final dmRe = RegExp(
        r'(?<![\d])(\d{1,2})(?:st|nd|rd|th)?\s+(' +
            monAlt +
            r')\.?(?![A-Za-z])(?:,?\s+(\d{4}))?',
        caseSensitive: false);
    final mdRe = RegExp(
        r'(?<![A-Za-z])(' +
            monAlt +
            r')\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?![\d:])(?:,?\s+(\d{4}))?',
        caseSensitive: false);
    for (final re in [dmRe, mdRe]) {
      for (final m in re.allMatches(norm)) {
        final span = TextSpan(m.start, m.end);
        if (!free(span)) continue;
        final dayFirst = re == dmRe;
        final day = int.parse(m.group(dayFirst ? 1 : 2)!);
        final month = _englishMonths[m.group(dayFirst ? 2 : 1)!.toLowerCase()]!;
        final year = m.group(3) == null ? null : int.parse(m.group(3)!);
        final d = _resolveYear(day, month, year, baseDay);
        if (d == null) continue;
        dates.add(_DateMatch(span, m.group(0)!, date: d, relative: year == null));
        take(span);
      }
    }

    // ---- Chinese dates: 12月20日, 20号
    final cnMdRe = RegExp('$_cnNum月$_cnNum[日号號]?');
    for (final m in cnMdRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      final month = cnToInt(m.group(1)!);
      final day = cnToInt(m.group(2)!);
      if (month == null || day == null) continue;
      final d = _resolveYear(day, month, null, baseDay);
      if (d == null) continue;
      dates.add(_DateMatch(span, m.group(0)!, date: d, relative: true));
      take(span);
    }
    final cnDayRe = RegExp('(?<![月\\d])$_cnNum[号號]');
    for (final m in cnDayRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      final day = cnToInt(m.group(1)!);
      if (day == null) continue;
      var d = _validDate(baseDay.year, baseDay.month, day);
      if (d != null && d.isBefore(baseDay)) d = _validDate(baseDay.year, baseDay.month + 1, day);
      if (d == null) continue;
      dates.add(_DateMatch(span, m.group(0)!, date: d, relative: true));
      take(span);
    }

    // ---- Chinese weekdays: 周五, 星期五, 礼拜天, 下周一
    final cnWdRe = RegExp('(下周|下星期|下礼拜|下個星期|下个星期|这周|這週|本周|这个星期)?(?:周|週|星期|礼拜|禮拜)([一二三四五六日天1-7])');
    for (final m in cnWdRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      const map = {'一': 1, '二': 2, '三': 3, '四': 4, '五': 5, '六': 6, '日': 7, '天': 7};
      final wd = map[m.group(2)!] ?? int.parse(m.group(2)!);
      var delta = (wd - baseDay.weekday) % 7;
      if ((m.group(1) ?? '').startsWith('下')) delta = 8 - baseDay.weekday + wd - 1;
      dates.add(_DateMatch(span, m.group(0)!, date: baseDay.add(Duration(days: delta)), relative: true));
      take(span);
    }

    // ---- Myanmar month names: ဒီဇင်ဘာ ၁၅ ရက်, ၁၅ ဒီဇင်ဘာ
    final mmMonAlt = _alt(_myanmarMonths.keys);
    final mmMdRe = RegExp('($mmMonAlt)\\s*(?:လ)?\\s*(\\d{1,2})\\s*(?:ရက်)?(?:နေ့)?');
    final mmDmRe = RegExp('(\\d{1,2})\\s*(?:ရက်)?\\s*($mmMonAlt)\\s*(?:လ)?');
    for (final re in [mmMdRe, mmDmRe]) {
      for (final m in re.allMatches(norm)) {
        final span = TextSpan(m.start, m.end);
        if (!free(span)) continue;
        final monthFirst = re == mmMdRe;
        final month = _myanmarMonths[m.group(monthFirst ? 1 : 2)!]!;
        final day = int.parse(m.group(monthFirst ? 2 : 1)!);
        final d = _resolveYear(day, month, null, baseDay);
        if (d == null) continue;
        dates.add(_DateMatch(span, m.group(0)!, date: d, relative: true));
        take(span);
      }
    }

    // ---- Day of month only: ၁၅ ရက်နေ့ / 15th
    final domRe = RegExp(r'(?<![\d:])(\d{1,2})\s*ရက်(?:နေ့)?(?!\s*(?:အတွင်း|ကြာ|လောက်))');
    for (final m in domRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      final day = int.parse(m.group(1)!);
      var d = _validDate(baseDay.year, baseDay.month, day);
      if (d != null && d.isBefore(baseDay)) {
        d = _validDate(baseDay.year, baseDay.month + 1, day);
      }
      if (d == null) continue;
      dates.add(_DateMatch(span, m.group(0)!, date: d, relative: true));
      take(span);
    }

    // ---- Weekdays (optionally "next"/"this", "နောက်အပတ်")
    final wdAlt = _alt([..._englishWeekdays.keys, ..._myanmarWeekdays.keys]);
    final wdRe = RegExp(
        '(?:(next|this|coming|နောက်အပတ်|နောက်တစ်ပတ်|လာမယ့်|ဒီအပတ်)\\s*)?'
        '(?<![A-Za-z])($wdAlt)(?![A-Za-z])(?:\\s*နေ့)?',
        caseSensitive: false);
    for (final m in wdRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      final word = m.group(2)!;
      final wd = _englishWeekdays[word.toLowerCase()] ?? _myanmarWeekdays[word];
      if (wd == null) continue;
      // Avoid "sat" / "sun" / "wed" inside ordinary English words.
      if (word.length <= 3 && !RegExp(r'^[A-Z]').hasMatch(word) &&
          (word.toLowerCase() == 'sat' || word.toLowerCase() == 'sun')) {
        continue;
      }
      var delta = (wd - baseDay.weekday) % 7;
      final mod = m.group(1)?.toLowerCase();
      if (mod == 'next' || mod == 'နောက်အပတ်' || mod == 'နောက်တစ်ပတ်') {
        // "next Friday": the Friday of next week.
        final daysToNextMonday = 8 - baseDay.weekday;
        delta = daysToNextMonday + wd - 1;
      }
      dates.add(_DateMatch(span, m.group(0)!,
          date: baseDay.add(Duration(days: delta)), relative: true));
      take(span);
    }

    // ---- Times
    final ampm = r'(a\.?m\.?|p\.?m\.?)';
    final timeRes = <RegExp>[
      // 5:30 PM, 17:00, 9.30am
      RegExp(r'(?<![\d/\-])(\d{1,2})[:](\d{2})(?!\d)\s*' + ampm + r'?(?![A-Za-z])',
          caseSensitive: false),
      RegExp(r'(?<![\d/\-.])(\d{1,2})[.](\d{2})\s*' + ampm + r'(?![A-Za-z])',
          caseSensitive: false),
      // 5 PM, 5pm
      RegExp(r'(?<![\d:/\-.])(\d{1,2})\s*' + ampm + r'(?![A-Za-z])',
          caseSensitive: false),
      // ၉ နာရီခွဲ, ၉ နာရီ ၁၅ မိနစ်, ၉ နာရီ
      RegExp(r'(?<![\d:])(\d{1,2})\s*နာရီ\s*(?:(ခွဲ)|(\d{1,2})\s*မိနစ်)?'),
      // at 9, 9 o'clock
      RegExp(r"(?:(?<![A-Za-z])at\s+(\d{1,2})(?![\d:/\-.])|(\d{1,2})\s*o'?clock)",
          caseSensitive: false),
      // tonight 8, ည ၈ (a period word followed by a bare hour)
      RegExp(
          r'(?:(?<![A-Za-z])(?:tonight|morning|evening|night)|ညနေ|ည|မနက်)\s*(\d{1,2})(?![\d:/\-.]|\s*(?:ရက်|[ap]\.?m))',
          caseSensitive: false),
      // 下午5点, 晚上八点半, 9点30分
      RegExp('$_cnNum\\s*[点點时時](?:\\s*(半|$_cnNum)\\s*分?)?'),
    ];
    for (var i = 0; i < timeRes.length; i++) {
      for (final m in timeRes[i].allMatches(norm)) {
        final span = TextSpan(m.start, m.end);
        if (i != 5 && !free(span)) continue;
        int hour;
        var minute = 0;
        DayPeriod? period;
        if (i <= 1) {
          hour = int.parse(m.group(1)!);
          minute = int.parse(m.group(2)!);
          period = _period(m.group(3));
        } else if (i == 2) {
          hour = int.parse(m.group(1)!);
          period = _period(m.group(2));
        } else if (i == 3) {
          hour = int.parse(m.group(1)!);
          if (m.group(2) != null) minute = 30;
          if (m.group(3) != null) minute = int.parse(m.group(3)!);
        } else if (i == 4) {
          hour = int.parse((m.group(1) ?? m.group(2))!);
        } else if (i == 6) {
          final h = cnToInt(m.group(1)!);
          if (h == null) continue;
          hour = h;
          if (m.group(2) == '半') {
            minute = 30;
          } else if (m.group(3) != null) {
            minute = cnToInt(m.group(3)!) ?? 0;
          }
        } else {
          // Only the number is the time; the period word is read below.
          hour = int.parse(m.group(1)!);
          final numStart = m.start + m.group(0)!.lastIndexOf(m.group(1)!);
          final numSpan = TextSpan(numStart, numStart + m.group(1)!.length);
          if (hour < 1 || hour > 12 || !free(numSpan)) continue;
          times.add(_TimeMatch(numSpan, m.group(1)!, hour: hour, minute: 0));
          take(numSpan);
          continue;
        }
        if (hour > 23 || minute > 59) continue;
        if (period != null && (hour == 0 || hour > 12)) continue;
        times.add(_TimeMatch(span, m.group(0)!,
            hour: hour,
            minute: minute,
            period: period,
            is24h: period == null && (hour == 0 || hour > 12 ||
                (i == 0 && m.group(1)!.length == 2 && m.group(1)!.startsWith('0')))));
        take(span);
      }
    }
    // Noon / midnight words.
    for (final m in RegExp(r'(?<![A-Za-z])(noon|midday|midnight)(?![A-Za-z])|မွန်းတည့်',
            caseSensitive: false)
        .allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      if (!free(span)) continue;
      final isMidnight = m.group(0)!.toLowerCase() == 'midnight';
      // "midnight" is read as the last minute of that day (23:59).
      times.add(_TimeMatch(span, m.group(0)!,
          hour: isMidnight ? 23 : 12, minute: isMidnight ? 59 : 0, is24h: true));
      take(span);
    }

    // ---- Day periods (morning / night) found anywhere in the sentence.
    DayPeriod? sentencePeriod;
    bool nightWord = false;
    final periodRe = RegExp(
        '(?<![A-Za-z])(morning|afternoon|evening|night|tonight)(?![A-Za-z])'
        '|(နံနက်|မနက်|နေ့လည်|နေ့ခင်း|မွန်းလွဲ|ညနေ|ညဘက်|ည)'
        '|(上午|早上|早晨|凌晨|中午|下午|傍晚|晚上|今晚)',
        caseSensitive: false);
    final periodSpans = <TextSpan>[];
    for (final m in periodRe.allMatches(norm)) {
      final span = TextSpan(m.start, m.end);
      // "ဒီည"/"tonight" may already be a relative-day match; still use period.
      final w = m.group(0)!.toLowerCase();
      // Skip "မနက်" that is part of "မနက်ဖြန်".
      if (w == 'မနက်' && norm.startsWith('ဖြန်', m.end)) continue;
      if (w == 'မနက်' && norm.startsWith('ဖန်', m.end)) continue;
      final p = switch (w) {
        'morning' || 'နံနက်' || 'မနက်' || '上午' || '早上' || '早晨' || '凌晨' => DayPeriod.am,
        _ => DayPeriod.pm,
      };
      if (w == 'night' || w == 'tonight' || w == 'ည' || w == 'ညဘက်' || w == '晚上' || w == '今晚') {
        nightWord = true;
      }
      sentencePeriod ??= p;
      if (free(span)) periodSpans.add(span);
    }

    for (final t in times) {
      if (t.period == null && !t.is24h && sentencePeriod != null) {
        t.period = sentencePeriod;
      }
    }

    // ---- Combine
    final distinctDates = <DateTime>{
      for (final d in dates)
        if (d.date != null) d.date!,
    };
    final distinctTimes = <String>{
      for (final t in times) '${t.hour}:${t.minute}:${t.period}',
    };
    final firstDate = dates.isEmpty ? null : (dates..sort((a, b) => a.span.start - b.span.start)).first;
    final firstTime = times.isEmpty ? null : (times..sort((a, b) => a.span.start - b.span.start)).first;

    int? hour;
    int? minute;
    var needsAmPm = false;
    if (firstTime != null) {
      minute = firstTime.minute;
      final h = firstTime.hour;
      if (firstTime.is24h) {
        hour = h;
      } else if (firstTime.period == DayPeriod.am) {
        hour = h == 12 ? 0 : h;
      } else if (firstTime.period == DayPeriod.pm) {
        if (h == 12 && nightWord) {
          // ည ၁၂ နာရီ: midnight at the end of that day.
          hour = 23;
          minute = 59;
        } else {
          hour = h == 12 ? 12 : h + 12;
        }
      } else {
        needsAmPm = true;
        // Best guess for a 12-hour clock with no period.
        hour = (h >= 7 && h <= 11) ? h : (h == 12 ? 12 : h + 12);
      }
    }

    DateTime? date = firstDate?.date;
    var relative = firstDate?.relative ?? false;
    final options = firstDate?.options ?? const <DateTime>[];
    if (date == null && options.isEmpty && hour != null) {
      // A bare time ("5 PM") means the day the message was sent.
      date = baseDay;
      relative = true;
    }

    var isPast = false;
    if (date != null) {
      final moment = DateTime(date.year, date.month, date.day, hour ?? 23, minute ?? 59);
      isPast = moment.isBefore(base);
    } else if (options.isNotEmpty) {
      isPast = options.every((o) => o.isBefore(baseDay));
    }

    return DateTimeParse(
      date: date,
      hour: hour,
      minute: minute,
      needsAmPm: needsAmPm,
      dateOptions: options,
      relativeToBase: relative,
      multipleDates: distinctDates.length + (dates.any((d) => d.options.isNotEmpty) ? 1 : 0) > 1,
      multipleTimes: distinctTimes.length > 1,
      isPast: isPast,
      datePhrase: firstDate == null ? null : text.substring(firstDate.span.start, firstDate.span.end).trim(),
      timePhrase: firstTime == null ? null : text.substring(firstTime.span.start, firstTime.span.end).trim(),
      spans: [...taken, ...periodSpans],
    );
  }

  DayPeriod? _period(String? s) {
    if (s == null) return null;
    return s.toLowerCase().startsWith('a') ? DayPeriod.am : DayPeriod.pm;
  }

  DateTime? _validDate(int y, int m, int d) {
    if (m < 1 || m > 12 + 1 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    // DateTime normalizes month 13 to next January, which we want; reject
    // overflowed days such as 31 April.
    final mm = ((m - 1) % 12) + 1;
    if (dt.month != mm || dt.day != d) return null;
    return dt;
  }

  /// With no year, pick the first occurrence on or after the base day.
  DateTime? _resolveYear(int day, int month, int? year, DateTime baseDay) {
    if (month < 1 || month > 12) return null;
    if (year != null) return _validDate(year, month, day);
    final thisYear = _validDate(baseDay.year, month, day);
    if (thisYear == null) return null;
    if (thisYear.isBefore(baseDay)) {
      return _validDate(baseDay.year + 1, month, day);
    }
    return thisYear;
  }
}
