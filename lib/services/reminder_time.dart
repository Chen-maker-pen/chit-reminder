import 'package:timezone/timezone.dart' as tz;

import '../models/models.dart';

/// Time rules: deadlines live in the zone they were saved in; alerts and
/// buckets are worked out from absolute instants.
class ReminderTime {
  const ReminderTime._();

  static tz.Location _loc(String id) {
    try {
      return tz.getLocation(id);
    } catch (_) {
      return tz.UTC;
    }
  }

  static tz.TZDateTime at(LocalDateTime l, String zone) =>
      tz.TZDateTime(_loc(zone), l.year, l.month, l.day, l.hour ?? 0, l.minute ?? 0);

  /// The deadline as an instant. Date-only deadlines end at 23:59 that day.
  static DateTime? dueInstant(Reminder r) {
    final d = r.due;
    if (d == null) return null;
    if (d.hasTime) return at(d, r.timeZone).toUtc();
    return tz.TZDateTime(_loc(r.timeZone), d.year, d.month, d.day, 23, 59).toUtc();
  }

  /// The planned alert from the alert setting, ignoring snooze.
  static DateTime? plannedAlert(Reminder r) {
    if (r.alertMode == AlertMode.none) return null;
    if (r.alertMode == AlertMode.custom) {
      final c = r.customAlert;
      return c == null || !c.hasTime ? null : at(c, r.timeZone).toUtc();
    }
    final d = r.due;
    final lead = r.alertMode.leadTime;
    if (d == null || !d.hasTime || lead == null) return null;
    return at(d, r.timeZone).toUtc().subtract(lead);
  }

  /// The next alert to deliver: a snooze wins over the planned alert.
  static DateTime? nextAlert(Reminder r) {
    if (r.isDone) return null;
    return r.snoozedUntil?.toUtc() ?? plannedAlert(r);
  }

  /// The same instant as wall clock in another zone.
  static tz.TZDateTime inZone(DateTime instant, String zone) =>
      tz.TZDateTime.from(instant, _loc(zone));

  static String offsetLabel(String zone, DateTime instant) {
    final t = inZone(instant, zone);
    final off = t.timeZoneOffset;
    final sign = off.isNegative ? '-' : '+';
    final h = off.inHours.abs();
    final m = off.inMinutes.abs() % 60;
    return 'GMT$sign$h${m == 0 ? '' : ':${m.toString().padLeft(2, '0')}'}';
  }
}

enum Bucket { overdue, today, upcoming, noDate, completed }

/// Which list a reminder belongs to, as seen from [now] on a phone in
/// [deviceZone].
Bucket bucketOf(Reminder r, DateTime now, String deviceZone) {
  if (r.isDone) return Bucket.completed;
  final d = r.due;
  if (d == null) return Bucket.noDate;
  final due = ReminderTime.dueInstant(r)!;
  if (due.isBefore(now)) return Bucket.overdue;
  final today = ReminderTime.inZone(now, deviceZone);
  // A timed deadline is "today" by the phone's calendar; a date-only one by
  // its own date.
  final dueDay = d.hasTime ? ReminderTime.inZone(due, deviceZone) : d.naive;
  if (dueDay.year == today.year && dueDay.month == today.month && dueDay.day == today.day) {
    return Bucket.today;
  }
  return Bucket.upcoming;
}

/// Friendly zone names for the Review and Detail screens: (en, my, zh).
const zoneNames = <String, (String, String, String)>{
  'Asia/Kuala_Lumpur': ('Malaysia time', 'မလေးရှားစံတော်ချိန်', '马来西亚时间'),
  'Asia/Kuching': ('Malaysia time', 'မလေးရှားစံတော်ချိန်', '马来西亚时间'),
  'Asia/Yangon': ('Myanmar time', 'မြန်မာစံတော်ချိန်', '缅甸时间'),
  'Asia/Rangoon': ('Myanmar time', 'မြန်မာစံတော်ချိန်', '缅甸时间'),
  'Asia/Singapore': ('Singapore time', 'စင်ကာပူစံတော်ချိန်', '新加坡时间'),
  'Asia/Bangkok': ('Thailand time', 'ထိုင်းစံတော်ချိန်', '泰国时间'),
  'Asia/Tokyo': ('Japan time', 'ဂျပန်စံတော်ချိန်', '日本时间'),
  'Asia/Seoul': ('Korea time', 'ကိုရီးယားစံတော်ချိန်', '韩国时间'),
  'Asia/Shanghai': ('China time', 'တရုတ်စံတော်ချိန်', '中国时间'),
  'Asia/Taipei': ('Taiwan time', 'ထိုင်ဝမ်စံတော်ချိန်', '台湾时间'),
  'Asia/Hong_Kong': ('Hong Kong time', 'ဟောင်ကောင်စံတော်ချိန်', '香港时间'),
  'Asia/Kolkata': ('India time', 'အိန္ဒိယစံတော်ချိန်', '印度时间'),
  'Asia/Dubai': ('UAE time', 'UAE စံတော်ချိန်', '阿联酋时间'),
  'Europe/London': ('UK time', 'UK စံတော်ချိန်', '英国时间'),
  'UTC': ('UTC', 'UTC', 'UTC'),
};

/// [lang] is 'en', 'my' or 'zh'.
String zoneName(String zone, {required String lang}) {
  final n = zoneNames[zone];
  if (n != null) return lang == 'my' ? n.$2 : lang == 'zh' ? n.$3 : n.$1;
  final city = zone.split('/').last.replaceAll('_', ' ');
  return lang == 'my' ? '$city စံတော်ချိန်' : lang == 'zh' ? '$city 时间' : '$city time';
}
