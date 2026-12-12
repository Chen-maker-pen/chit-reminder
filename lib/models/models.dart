// Data model for v1 (requirements section 5).

enum ReminderStatus { open, done }

/// When to alert, relative to the due time.
enum AlertMode { none, atTime, min15, hour1, day1, custom }

extension AlertModeX on AlertMode {
  Duration? get leadTime => switch (this) {
        AlertMode.atTime => Duration.zero,
        AlertMode.min15 => const Duration(minutes: 15),
        AlertMode.hour1 => const Duration(hours: 1),
        AlertMode.day1 => const Duration(days: 1),
        _ => null,
      };
}

enum SourceKind { screenshot, pastedText, manual }

/// Repeating reminders (weekly class, work shift, monthly bill).
enum Repeat { none, daily, weekdays, weekly, monthly }

extension RepeatX on Repeat {
  /// The next wall-clock date after [d] for this rule.
  DateTime next(DateTime d) => switch (this) {
        Repeat.none => d,
        Repeat.daily => DateTime(d.year, d.month, d.day + 1),
        Repeat.weekdays => DateTime(d.year, d.month, d.day + (d.weekday >= 5 ? 8 - d.weekday : 1)),
        Repeat.weekly => DateTime(d.year, d.month, d.day + 7),
        Repeat.monthly => _addMonth(d),
      };

  static DateTime _addMonth(DateTime d) {
    final lastDay = DateTime(d.year, d.month + 2, 0).day;
    return DateTime(d.year, d.month + 1, d.day > lastDay ? lastDay : d.day);
  }
}

/// A wall-clock date and optional time, kept without a UTC offset. The
/// reminder's [Reminder.timeZone] says where that wall clock is.
class LocalDateTime {
  const LocalDateTime(this.year, this.month, this.day, [this.hour, this.minute]);

  factory LocalDateTime.fromDate(DateTime d, {int? hour, int? minute}) =>
      LocalDateTime(d.year, d.month, d.day, hour, minute);

  final int year;
  final int month;
  final int day;
  final int? hour;
  final int? minute;

  bool get hasTime => hour != null;
  DateTime get dateOnly => DateTime(year, month, day);

  /// The same wall clock as a plain DateTime (no zone attached).
  DateTime get naive => DateTime(year, month, day, hour ?? 0, minute ?? 0);

  LocalDateTime withTime(int? h, int? m) => LocalDateTime(year, month, day, h, m);
  LocalDateTime withDate(DateTime d) =>
      LocalDateTime(d.year, d.month, d.day, hour, minute);

  String toJson() {
    String two(int v) => v.toString().padLeft(2, '0');
    final date = '$year-${two(month)}-${two(day)}';
    return hour == null ? date : '${date}T${two(hour!)}:${two(minute ?? 0)}';
  }

  static LocalDateTime? fromJson(Object? v) {
    if (v is! String) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:T(\d{2}):(\d{2}))?$').firstMatch(v);
    if (m == null) return null;
    return LocalDateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      m.group(4) == null ? null : int.parse(m.group(4)!),
      m.group(5) == null ? null : int.parse(m.group(5)!),
    );
  }

  @override
  bool operator ==(Object other) => other is LocalDateTime && other.toJson() == toJson();
  @override
  int get hashCode => toJson().hashCode;
}

class Reminder {
  Reminder({
    required this.id,
    required this.title,
    this.note = '',
    this.location,
    this.due,
    this.alertMode = AlertMode.none,
    this.customAlert,
    required this.timeZone,
    this.status = ReminderStatus.open,
    this.sourceId,
    required this.createdAt,
    this.completedAt,
    this.snoozedUntil,
    required this.notificationId,
    this.repeat = Repeat.none,
    this.prep = false,
  });

  final String id;
  String title;

  /// Repeats after each completion; null-safe default is no repeat.
  Repeat repeat;

  /// Also remind early to prepare (big deadlines such as a report or exam).
  bool prep;
  String note;
  String? location;

  /// Due date and optional time, in [timeZone]. Null = "No date" task.
  LocalDateTime? due;
  AlertMode alertMode;

  /// Used when [alertMode] is custom (wall clock in [timeZone]).
  LocalDateTime? customAlert;

  /// IANA zone id the reminder was saved in, e.g. Asia/Kuala_Lumpur.
  String timeZone;
  ReminderStatus status;
  String? sourceId;
  final DateTime createdAt;
  DateTime? completedAt;

  /// Snooze moves only the alert; [due] stays the same. UTC instant.
  DateTime? snoozedUntil;
  final int notificationId;

  bool get isDone => status == ReminderStatus.done;

  Reminder copy() => Reminder.fromJson(toJson());

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'note': note,
        'location': location,
        'due': due?.toJson(),
        'alertMode': alertMode.name,
        'customAlert': customAlert?.toJson(),
        'timeZone': timeZone,
        'status': status.name,
        'sourceId': sourceId,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'completedAt': completedAt?.toUtc().toIso8601String(),
        'snoozedUntil': snoozedUntil?.toUtc().toIso8601String(),
        'notificationId': notificationId,
        'repeat': repeat.name,
        'prep': prep,
      };

  factory Reminder.fromJson(Map<String, Object?> j) => Reminder(
        id: j['id'] as String,
        title: j['title'] as String,
        note: (j['note'] as String?) ?? '',
        location: j['location'] as String?,
        due: LocalDateTime.fromJson(j['due']),
        alertMode: AlertMode.values.asNameMap()[j['alertMode']] ?? AlertMode.none,
        customAlert: LocalDateTime.fromJson(j['customAlert']),
        timeZone: j['timeZone'] as String,
        status: ReminderStatus.values.asNameMap()[j['status']] ?? ReminderStatus.open,
        sourceId: j['sourceId'] as String?,
        createdAt: DateTime.parse(j['createdAt'] as String),
        completedAt: j['completedAt'] == null ? null : DateTime.parse(j['completedAt'] as String),
        snoozedUntil: j['snoozedUntil'] == null ? null : DateTime.parse(j['snoozedUntil'] as String),
        notificationId: j['notificationId'] as int,
        repeat: Repeat.values.asNameMap()[j['repeat']] ?? Repeat.none,
        prep: (j['prep'] as bool?) ?? false,
      );
}

/// One finished task, for streaks and the weekly recap.
class Completion {
  const Completion(this.at, {this.onTime = true, this.title = ''});
  final DateTime at;
  final bool onTime;
  final String title;

  Map<String, Object?> toJson() => {'at': at.toUtc().toIso8601String(), 'onTime': onTime, 'title': title};
  factory Completion.fromJson(Map<String, Object?> j) => Completion(
        DateTime.parse(j['at'] as String),
        onTime: (j['onTime'] as bool?) ?? true,
        title: (j['title'] as String?) ?? '',
      );
}

/// Where reminders came from. One screenshot can feed many reminders.
class Source {
  Source({
    required this.id,
    required this.kind,
    this.text = '',
    this.imagePath,
    this.sentOn,
    this.sentOnConfirmed = false,
    required this.createdAt,
    this.imageRemoved = false,
  });

  final String id;
  final SourceKind kind;

  /// Pasted text, or the text read from the screenshot.
  String text;

  /// Copy of the screenshot inside the app's own storage.
  String? imagePath;

  /// The day the original message was sent, as the user confirmed it.
  DateTime? sentOn;
  bool sentOnConfirmed;
  final DateTime createdAt;
  bool imageRemoved;

  Map<String, Object?> toJson() => {
        'id': id,
        'kind': kind.name,
        'text': text,
        'imagePath': imagePath,
        'sentOn': sentOn?.toIso8601String(),
        'sentOnConfirmed': sentOnConfirmed,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'imageRemoved': imageRemoved,
      };

  factory Source.fromJson(Map<String, Object?> j) => Source(
        id: j['id'] as String,
        kind: SourceKind.values.asNameMap()[j['kind']] ?? SourceKind.manual,
        text: (j['text'] as String?) ?? '',
        imagePath: j['imagePath'] as String?,
        sentOn: j['sentOn'] == null ? null : DateTime.parse(j['sentOn'] as String),
        sentOnConfirmed: (j['sentOnConfirmed'] as bool?) ?? false,
        createdAt: DateTime.parse(j['createdAt'] as String),
        imageRemoved: (j['imageRemoved'] as bool?) ?? false,
      );
}

enum NotificationPreview { showTitle, generic }

enum AppLanguage { system, english, myanmar, chinese }

enum SourceRetention { keep, deleteWhenDone, textOnly }

class Preferences {
  Preferences({
    this.defaultAlert = AlertMode.min15,
    this.preview = NotificationPreview.showTitle,
    this.language = AppLanguage.system,
    this.retention = SourceRetention.keep,
    this.dailyBrief = true,
    this.briefHour = 7,
    this.briefMinute = 30,
    this.prepReminders = true,
    this.checkIns = true,
    this.celebrate = true,
    this.weeklyRecap = true,
    this.cloudOcr,
  });

  AlertMode defaultAlert;
  NotificationPreview preview;
  AppLanguage language;
  SourceRetention retention;

  /// Morning message with today's deadlines, things to bring and overdue.
  bool dailyBrief;
  int briefHour;
  int briefMinute;

  /// Early "maybe start tonight?" nudge for big deadlines.
  bool prepReminders;

  /// "Still on for this?" at the deadline when it is not done yet.
  bool checkIns;

  /// Encouragement when finishing things.
  bool celebrate;

  /// Sunday-evening "your week" notification.
  bool weeklyRecap;

  /// Cloud text reading for Myanmar screenshots: null until the user is asked.
  bool? cloudOcr;

  Map<String, Object?> toJson() => {
        'defaultAlert': defaultAlert.name,
        'preview': preview.name,
        'language': language.name,
        'retention': retention.name,
        'dailyBrief': dailyBrief,
        'briefHour': briefHour,
        'briefMinute': briefMinute,
        'prepReminders': prepReminders,
        'checkIns': checkIns,
        'celebrate': celebrate,
        'weeklyRecap': weeklyRecap,
        'cloudOcr': ?cloudOcr,
      };

  factory Preferences.fromJson(Map<String, Object?> j) => Preferences(
        defaultAlert: AlertMode.values.asNameMap()[j['defaultAlert']] ?? AlertMode.min15,
        preview: NotificationPreview.values.asNameMap()[j['preview']] ??
            NotificationPreview.showTitle,
        language: AppLanguage.values.asNameMap()[j['language']] ?? AppLanguage.system,
        retention:
            SourceRetention.values.asNameMap()[j['retention']] ?? SourceRetention.keep,
        dailyBrief: (j['dailyBrief'] as bool?) ?? true,
        briefHour: (j['briefHour'] as int?) ?? 7,
        briefMinute: (j['briefMinute'] as int?) ?? 30,
        prepReminders: (j['prepReminders'] as bool?) ?? true,
        checkIns: (j['checkIns'] as bool?) ?? true,
        celebrate: (j['celebrate'] as bool?) ?? true,
        weeklyRecap: (j['weeklyRecap'] as bool?) ?? true,
        cloudOcr: j['cloudOcr'] as bool?,
      );
}
