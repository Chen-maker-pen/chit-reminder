import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/share_codec.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

/// A reminder a friend shared: preview it, then save it as our own.
class ImportScreen extends StatelessWidget {
  const ImportScreen({super.key, required this.shared});
  final SharedReminder shared;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s('importTitle'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          color: ChitColors.mint,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.people_alt_outlined, color: ChitColors.tealDeep),
              const SizedBox(width: 12),
              Expanded(child: Text(s('importBody'), style: const TextStyle(color: Color(0xFF0E2B28)))),
            ]),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(shared.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              _line(Icons.event, s.localDue(shared.due)),
              if (shared.repeat != Repeat.none) _line(Icons.repeat, s('repeat_${shared.repeat.name}')),
              if (shared.location != null) _line(Icons.place_outlined, shared.location!),
              if (shared.note.isNotEmpty) _line(Icons.notes, shared.note),
              if (shared.timeZone != null && shared.timeZone != app.deviceZone)
                Text(zoneNameFor(shared.timeZone!, s), style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            final nav = Navigator.of(context);
            final messenger = ScaffoldMessenger.of(context);
            final r = await app.importShared(shared);
            messenger.showSnackBar(SnackBar(content: Text(s('imported'))));
            nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: r.id)));
          },
          icon: const Icon(Icons.download_done),
          label: Text(s('importSave')),
        ),
      ]),
    );
  }

  Widget _line(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: ChitColors.teal),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ]),
      );
}
