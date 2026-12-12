import 'dart:convert';
import 'dart:io';

import '../models/models.dart';

/// Everything the app keeps on the phone: reminders, sources and preferences.
class StoreData {
  StoreData({List<Reminder>? reminders, List<Source>? sources, Preferences? prefs, List<Completion>? completions})
      : reminders = reminders ?? [],
        sources = sources ?? [],
        prefs = prefs ?? Preferences(),
        completions = completions ?? [];

  final List<Reminder> reminders;
  final List<Source> sources;
  Preferences prefs;

  /// Every time something was marked done (kept for streaks and recaps).
  final List<Completion> completions;

  Map<String, Object?> toJson() => {
        'version': 1,
        'reminders': [for (final r in reminders) r.toJson()],
        'sources': [for (final s in sources) s.toJson()],
        'preferences': prefs.toJson(),
        'completions': [for (final c in completions) c.toJson()],
      };

  factory StoreData.fromJson(Map<String, Object?> j) => StoreData(
        reminders: [
          for (final r in (j['reminders'] as List? ?? const []))
            Reminder.fromJson((r as Map).cast<String, Object?>()),
        ],
        sources: [
          for (final s in (j['sources'] as List? ?? const []))
            Source.fromJson((s as Map).cast<String, Object?>()),
        ],
        prefs: j['preferences'] is Map
            ? Preferences.fromJson((j['preferences'] as Map).cast<String, Object?>())
            : Preferences(),
        completions: [
          for (final c in (j['completions'] as List? ?? const []))
            Completion.fromJson((c as Map).cast<String, Object?>()),
        ],
      );
}

abstract class ReminderStore {
  Future<StoreData> load();
  Future<void> save(StoreData data);

  /// Folder for copies of screenshots; null where images are not stored.
  Directory? get imageDir;
}

/// One JSON file in the app's documents folder, written atomically so a
/// crash or reboot mid-write never loses the saved reminders.
class FileReminderStore implements ReminderStore {
  FileReminderStore(this.dir);

  final Directory dir;
  File get _file => File('${dir.path}/chit_data.json');

  @override
  Directory get imageDir => Directory('${dir.path}/sources');

  @override
  Future<StoreData> load() async {
    try {
      if (!await _file.exists()) return StoreData();
      final raw = await _file.readAsString();
      return StoreData.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } on FormatException {
      // Keep the broken file for support and start clean rather than crash.
      await _file.copy('${_file.path}.broken');
      return StoreData();
    }
  }

  @override
  Future<void> save(StoreData data) async {
    await dir.create(recursive: true);
    final tmp = File('${_file.path}.tmp');
    await tmp.writeAsString(jsonEncode(data.toJson()), flush: true);
    await tmp.rename(_file.path);
  }
}

class MemoryReminderStore implements ReminderStore {
  MemoryReminderStore([StoreData? initial]) : _json = initial?.toJson();
  Map<String, Object?>? _json;

  @override
  Directory? get imageDir => null;

  @override
  Future<StoreData> load() async => _json == null
      ? StoreData()
      : StoreData.fromJson(jsonDecode(jsonEncode(_json)) as Map<String, Object?>);

  @override
  Future<void> save(StoreData data) async => _json = data.toJson();
}
