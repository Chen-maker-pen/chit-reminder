import '../extraction/task_extractor.dart';
import '../parsing/date_time_parser.dart';
import '../services/insights.dart';
import '../services/reminder_time.dart';
import 'models.dart';

/// An editable reminder on the Review / Edit screens. Nothing is saved or
/// scheduled until the user taps Save.
class ReminderDraft {
  ReminderDraft({
    this.selected = true,
    this.title = '',
    this.note = '',
    this.location,
    this.date,
    this.hour,
    this.minute,
    this.alertMode = AlertMode.min15,
    this.customAlert,
    this.sentence,
    this.datePhrase,
    this.timePhrase,
    this.relative = false,
    this.needsAmPm = false,
    this.dateOptions = const [],
    this.multipleTimes = false,
    this.repeat = Repeat.none,
    bool? prep,
  }) : prep = prep ?? looksBig(title);

  factory ReminderDraft.fromSuggestion(SuggestedTask t, AlertMode defaultAlert) {
    final d = ReminderDraft(
      title: t.title,
      note: t.note,
      location: t.location,
      sentence: t.sentence,
      alertMode: defaultAlert,
      prep: looksBig(t.title),
    );
    d.applyParse(t.parse);
    return d;
  }

  factory ReminderDraft.fromReminder(Reminder r) => ReminderDraft(
        title: r.title,
        note: r.note,
        location: r.location,
        date: r.due?.dateOnly,
        hour: r.due?.hour,
        minute: r.due?.minute,
        alertMode: r.alertMode,
        customAlert: r.customAlert,
        repeat: r.repeat,
        prep: r.prep,
      )..existing = r;

  bool selected;
  String title;
  String note;
  String? location;
  DateTime? date;
  int? hour;
  int? minute;
  AlertMode alertMode;
  LocalDateTime? customAlert;
  Repeat repeat;

  /// Early "get started" nudge; on by default for big work (report, exam…).
  bool prep;

  /// The sentence this came from, and the words that gave the date/time.
  String? sentence;
  String? datePhrase;
  String? timePhrase;

  /// Date was worked out from the message-sent day (tomorrow, Friday…).
  bool relative;

  /// 9 o'clock with no morning/evening word: the user must pick.
  bool needsAmPm;
  DayPeriod? chosenPeriod;

  /// 03/04 style: the user must pick one.
  List<DateTime> dateOptions;
  bool multipleTimes;

  /// The user changed the date or time by hand; a new base date no longer
  /// moves it.
  bool dateTouched = false;

  /// Set when editing a saved reminder.
  Reminder? existing;

  /// A saved reminder with the same title and time.
  Reminder? duplicate;
  bool updateDuplicate = false;

  void applyParse(DateTimeParse p) {
    date = p.date;
    hour = p.hour;
    minute = p.minute;
    needsAmPm = p.needsAmPm;
    chosenPeriod = null;
    dateOptions = p.dateOptions;
    relative = p.relativeToBase;
    multipleTimes = p.multipleTimes || p.multipleDates;
    datePhrase = p.datePhrase;
    timePhrase = p.timePhrase;
  }

  void choosePeriod(DayPeriod p) {
    chosenPeriod = p;
    if (hour == null) return;
    final h12 = hour! % 12 == 0 ? 12 : hour! % 12;
    hour = p == DayPeriod.am ? (h12 == 12 ? 0 : h12) : (h12 == 12 ? 12 : h12 + 12);
  }

  void chooseDate(DateTime d) {
    date = DateTime(d.year, d.month, d.day);
    dateOptions = const [];
    dateTouched = true;
  }

  void chooseTime(int h, int m) {
    hour = h;
    minute = m;
    needsAmPm = false;
    dateTouched = true;
  }

  void clearTime() {
    hour = null;
    minute = null;
    needsAmPm = false;
  }

  void clearDate() {
    date = null;
    dateOptions = const [];
    clearTime();
  }

  bool get needsDateChoice => date == null && dateOptions.isNotEmpty;
  bool get needsPeriodChoice => needsAmPm && chosenPeriod == null && hour != null;

  LocalDateTime? get due => date == null
      ? null
      : LocalDateTime.fromDate(date!, hour: hour, minute: hour == null ? null : (minute ?? 0));

  /// Deadline already passed (checked against [now] in [zone]).
  bool isPast(DateTime now, String zone) {
    final d = due;
    if (d == null) return false;
    final probe = Reminder(
      id: '',
      title: '',
      due: d,
      timeZone: zone,
      createdAt: now,
      notificationId: 0,
    );
    return ReminderTime.dueInstant(probe)!.isBefore(now);
  }

  /// A past deadline blocks saving, except when editing a saved reminder
  /// without moving its deadline (e.g. fixing the note of an overdue task).
  bool blocksAsPast(DateTime now, String zone) =>
      isPast(now, zone) && !(existing != null && existing!.due == due);

  bool canSave(DateTime now, String zone) =>
      title.trim().isNotEmpty && !needsDateChoice && !needsPeriodChoice && !blocksAsPast(now, zone);

  /// Copies the edited fields onto [r].
  Reminder applyTo(Reminder r) {
    r
      ..title = title.trim()
      ..note = note.trim()
      ..location = (location?.trim().isEmpty ?? true) ? null : location!.trim()
      ..due = due
      ..alertMode = alertMode
      ..customAlert = alertMode == AlertMode.custom ? customAlert : null
      ..repeat = due == null ? Repeat.none : repeat
      ..prep = prep;
    return r;
  }
}
