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
  });

  final String id;
  String title;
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

enum AppLanguage { system, english, myanmar }

enum SourceRetention { keep, deleteWhenDone, textOnly }

class Preferences {
  Preferences({
    this.defaultAlert = AlertMode.min15,
    this.preview = NotificationPreview.showTitle,
    this.language = AppLanguage.system,
    this.retention = SourceRetention.keep,
  });

  AlertMode defaultAlert;
  NotificationPreview preview;
  AppLanguage language;
  SourceRetention retention;

  Map<String, Object?> toJson() => {
        'defaultAlert': defaultAlert.name,
        'preview': preview.name,
        'language': language.name,
        'retention': retention.name,
      };

  factory Preferences.fromJson(Map<String, Object?> j) => Preferences(
        defaultAlert: AlertMode.values.asNameMap()[j['defaultAlert']] ?? AlertMode.min15,
        preview: NotificationPreview.values.asNameMap()[j['preview']] ??
            NotificationPreview.showTitle,
        language: AppLanguage.values.asNameMap()[j['language']] ?? AppLanguage.system,
        retention:
            SourceRetention.values.asNameMap()[j['retention']] ?? SourceRetention.keep,
      );
}
