import 'dart:convert';

import '../models/models.dart';

/// A reminder sent to a friend as a normal chat message. The message reads
/// fine for anyone; Chit spots the `chit:` code at the end and imports the
/// exact title, date and time.
class SharedReminder {
  const SharedReminder({
    required this.title,
    this.note = '',
    this.location,
    this.due,
    this.repeat = Repeat.none,
    this.prep = false,
    this.timeZone,
  });

  final String title;
  final String note;
  final String? location;
  final LocalDateTime? due;
  final Repeat repeat;
  final bool prep;
  final String? timeZone;

  factory SharedReminder.of(Reminder r) => SharedReminder(
        title: r.title,
        note: r.note,
        location: r.location,
        due: r.due,
        repeat: r.repeat,
        prep: r.prep,
        timeZone: r.timeZone,
      );

  Map<String, Object?> toJson() => {
        't': title,
        if (note.isNotEmpty) 'n': note,
        if (location != null) 'l': location,
        if (due != null) 'd': due!.toJson(),
        if (repeat != Repeat.none) 'r': repeat.name,
        if (prep) 'p': 1,
        if (timeZone != null) 'z': timeZone,
      };

  factory SharedReminder.fromJson(Map<String, Object?> j) => SharedReminder(
        title: (j['t'] as String?) ?? '',
        note: (j['n'] as String?) ?? '',
        location: j['l'] as String?,
        due: LocalDateTime.fromJson(j['d']),
        repeat: Repeat.values.asNameMap()[j['r']] ?? Repeat.none,
        prep: j['p'] == 1,
        timeZone: j['z'] as String?,
      );
}

class ShareCodec {
  const ShareCodec._();

  static final _code = RegExp(r'chit:([A-Za-z0-9_-]{8,})');

  static String code(SharedReminder s) =>
      'chit:${base64Url.encode(utf8.encode(jsonEncode(s.toJson()))).replaceAll('=', '')}';

  /// The full message: readable lines plus the import code.
  static String message(SharedReminder s, {required String when, required String footer}) {
    final lines = <String>[
      '📌 ${s.title}',
      if (s.due != null) when,
      if (s.location != null) s.location!,
      if (s.note.isNotEmpty) s.note,
      '',
      footer,
      code(s),
    ];
    return lines.join('\n');
  }

  /// Finds a shared reminder inside any text (a pasted or shared message).
  static SharedReminder? find(String text) {
    final m = _code.firstMatch(text);
    if (m == null) return null;
    try {
      var b = m.group(1)!;
      while (b.length % 4 != 0) {
        b += '=';
      }
      final j = jsonDecode(utf8.decode(base64Url.decode(b)));
      if (j is! Map) return null;
      final s = SharedReminder.fromJson(j.cast<String, Object?>());
      return s.title.trim().isEmpty ? null : s;
    } catch (_) {
      return null;
    }
  }
}
