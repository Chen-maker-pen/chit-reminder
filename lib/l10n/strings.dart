import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart' hide DayPeriod;

import '../models/models.dart';
import '../parsing/date_time_parser.dart';
import '../services/insights.dart';
import '../services/notification_service.dart';
import 'en.dart';
import 'my.dart';
import 'zh.dart';

/// UI text in English, Myanmar and Simplified Chinese.
/// `S.of(context)('key')` returns the text for the current language.
class S {
  S(this.code);

  /// 'en', 'my' or 'zh'.
  final String code;

  bool get myanmar => code == 'my';
  bool get chinese => code == 'zh';

  static S of(BuildContext context) => S(_codeOf(Localizations.localeOf(context).languageCode));

  static String _codeOf(String lang) => switch (lang) {
        'my' => 'my',
        'zh' => 'zh',
        _ => 'en',
      };

  static String codeFor(AppLanguage lang) => switch (lang) {
        AppLanguage.myanmar => 'my',
        AppLanguage.english => 'en',
        AppLanguage.chinese => 'zh',
        AppLanguage.system => _codeOf(PlatformDispatcher.instance.locale.languageCode),
      };

  static S forLang(AppLanguage lang) => S(codeFor(lang));

  static const _maps = {'en': en, 'my': my, 'zh': zh};

  String call(String key, [Map<String, Object?> args = const {}]) {
    var t = _maps[code]?[key] ?? en[key] ?? key;
    if (myanmar) t = toMyanmarDigits(t);
    // Numbers become Myanmar digits; user text (titles) is left as typed.
    args.forEach((k, v) => t = t.replaceAll('{$k}', myanmar && v is num ? toMyanmarDigits('$v') : '$v'));
    return t;
  }

  String get locale => code;

  // ------------------------------------------------------------ formatting

  static String toMyanmarDigits(String s) => s.replaceAllMapped(
      RegExp(r'\d'), (m) => String.fromCharCode(0x1040 + int.parse(m.group(0)!)));

  /// Fri, 11 Dec 2026 / သောကြာ၊ ၁၁ ဒီဇင်ဘာ ၂၀၂၆
  String date(DateTime d, {bool withYear = true}) {
    if (myanmar) {
      final s = '${_mmWeekdays[d.weekday - 1]}၊ ${d.day} ${_mmMonths[d.month - 1]}${withYear ? ' ${d.year}' : ''}';
      return toMyanmarDigits(s);
    }
    if (chinese) {
      return '${withYear ? '${d.year}年' : ''}${d.month}月${d.day}日 ${_zhWeekdays[d.weekday - 1]}';
    }
    // Hand-formatted so it also works in the background isolate, where
    // intl's locale data is not loaded.
    return '${_enWeekdays[d.weekday - 1]}, ${d.day} ${_enMonths[d.month - 1]}${withYear ? ' ${d.year}' : ''}';
  }

  String time(int hour, int minute) {
    final mm = minute.toString().padLeft(2, '0');
    if (myanmar) {
      final period = hour < 12
          ? 'မနက်'
          : hour < 16
              ? 'နေ့လည်'
              : hour < 19
                  ? 'ညနေ'
                  : 'ည';
      final h = hour % 12 == 0 ? 12 : hour % 12;
      return toMyanmarDigits('$period $h:$mm');
    }
    final h = hour % 12 == 0 ? 12 : hour % 12;
    if (chinese) {
      final period = hour < 5
          ? '凌晨'
          : hour < 12
              ? '上午'
              : hour < 13
                  ? '中午'
                  : hour < 18
                      ? '下午'
                      : '晚上';
      return '$period$h:$mm';
    }
    return '$h:$mm ${hour < 12 ? 'AM' : 'PM'}';
  }

  String dateTime(DateTime d) => '${date(d)} · ${time(d.hour, d.minute)}';

  String localDue(LocalDateTime? due) {
    if (due == null) return call('noDate');
    final day = date(due.dateOnly);
    return due.hasTime ? '$day · ${time(due.hour!, due.minute ?? 0)}' : day;
  }

  String period(DayPeriod p) => call(p == DayPeriod.am ? 'am' : 'pm');

  String alertMode(AlertMode m) => call('alert_${m.name}');

  /// Short weekday name, for charts.
  String weekday(DateTime d) => switch (code) {
        'my' => _mmWeekdays[d.weekday - 1],
        'zh' => _zhWeekdays[d.weekday - 1],
        _ => _enWeekdays[d.weekday - 1],
      };

  static const _enWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _enMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _zhWeekdays = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  static const _mmWeekdays = ['တနင်္လာ', 'အင်္ဂါ', 'ဗုဒ္ဓဟူး', 'ကြာသပတေး', 'သောကြာ', 'စနေ', 'တနင်္ဂနွေ'];
  static const _mmMonths = [
    'ဇန်နဝါရီ', 'ဖေဖော်ဝါရီ', 'မတ်', 'ဧပြီ', 'မေ', 'ဇွန်', 'ဇူလိုင်', 'ဩဂုတ်',
    'စက်တင်ဘာ', 'အောက်တိုဘာ', 'နိုဝင်ဘာ', 'ဒီဇင်ဘာ',
  ];

  /// Short weekday + time, for compact lines ("Fri 5:00 PM").
  String shortWhen(LocalDateTime? due) {
    if (due == null) return call('noDate');
    final d = due.dateOnly;
    final day = myanmar
        ? _mmWeekdays[d.weekday - 1]
        : chinese
            ? _zhWeekdays[d.weekday - 1]
            : _enWeekdays[d.weekday - 1];
    return due.hasTime ? '$day ${time(due.hour!, due.minute ?? 0)}' : day;
  }

  NotifAction get _snooze10 => NotifAction(actionSnooze, call('snooze10'));
  NotifAction get _snooze60 => NotifAction(actionSnooze60, call('snooze1hFull'));
  NotifAction get _done => NotifAction(actionDone, call('done'));

  /// The alert itself, honouring the "show title" privacy preference.
  static NotificationContent notificationContent(Reminder r, Preferences p) {
    final s = S.forLang(p.language);
    final showTitle = p.preview == NotificationPreview.showTitle;
    String body;
    if (!showTitle) {
      body = s('notifGenericBody');
    } else if (r.due != null) {
      body = s('notifDue', {'when': s.localDue(r.due)});
      if (r.location != null) body = '$body · ${r.location}';
    } else {
      body = r.note.isEmpty ? s('notifTapToOpen') : r.note.split('\n').first;
    }
    return NotificationContent(
      title: showTitle ? r.title : s('notifGenericTitle'),
      body: body,
      actions: [s._snooze10, s._done],
    );
  }

  /// "Heads-up" a day or two before a big deadline.
  static NotificationContent prepContent(Reminder r, Preferences p) {
    final s = S.forLang(p.language);
    final showTitle = p.preview == NotificationPreview.showTitle;
    return NotificationContent(
      title: showTitle ? s('prepTitle', {'title': r.title}) : s('notifGenericTitle'),
      body: s('prepBody', {'when': s.shortWhen(r.due)}),
      actions: [s._done],
      category: NotificationKind.prep,
    );
  }

  /// "Still on for this?" when the deadline arrives and it is not done.
  static NotificationContent checkInContent(Reminder r, Preferences p) {
    final s = S.forLang(p.language);
    final showTitle = p.preview == NotificationPreview.showTitle;
    return NotificationContent(
      title: s('checkInTitle'),
      body: showTitle ? s('checkInBody', {'title': r.title}) : s('notifGenericBody'),
      actions: [s._snooze60, s._done],
      category: NotificationKind.checkIn,
    );
  }

  static NotificationContent briefContent(BriefSummary b, Preferences p) {
    final s = S.forLang(p.language);
    final showTitle = p.preview == NotificationPreview.showTitle;
    String body;
    if (b.total == 0 && b.overdue == 0) {
      body = s('briefNothing');
    } else {
      final parts = <String>[
        if (b.total > 0) s(b.total == 1 ? 'briefOne' : 'briefMany', {'n': b.total}),
        if (b.overdue > 0) s('briefOverdue', {'n': b.overdue}),
      ];
      body = parts.join(' · ');
      if (showTitle && b.titles.isNotEmpty) body = '$body\n${b.titles.take(3).join(', ')}';
      if (showTitle && b.bring.isNotEmpty) body = '$body\n${s('briefBring', {'what': b.bring.take(2).join(', ')})}';
    }
    return NotificationContent(
      title: s('briefTitle'),
      body: body,
      category: NotificationKind.brief,
    );
  }

  static NotificationContent recapContent(Preferences p) {
    final s = S.forLang(p.language);
    return NotificationContent(title: s('recapNotifTitle'), body: s('recapNotifBody'), category: NotificationKind.brief);
  }

  static Iterable<String> get englishKeys => en.keys;
  static Iterable<String> get myanmarKeys => my.keys;
  static Iterable<String> get chineseKeys => zh.keys;
}
