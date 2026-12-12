import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/draft.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/reminder_form.dart';
import 'detail_screen.dart';

/// Write a reminder by hand, or edit / reschedule a saved one.
class EditScreen extends StatefulWidget {
  const EditScreen({super.key, this.reminderId});
  final String? reminderId;

  @override
  State<EditScreen> createState() => _EditScreenState();
}

class _EditScreenState extends State<EditScreen> {
  ReminderDraft? _draft;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draft != null) return;
    final app = AppScope.read(context);
    final existing = widget.reminderId == null ? null : app.byId(widget.reminderId!);
    _draft = existing == null
        ? ReminderDraft(alertMode: app.prefs.defaultAlert)
        : ReminderDraft.fromReminder(existing);
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    final d = _draft!;
    final nav = Navigator.of(context);
    if (d.existing != null) {
      final old = d.existing!;
      final edited = d.applyTo(old.copy());
      if (old.repeat != Repeat.none && old.due != edited.due) {
        final s = S.of(context);
        final onlyThis = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(s('editRepeatTitle')),
            content: Text(s('editRepeatBody')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s('onlyThis'))),
              FilledButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s('allFuture'))),
            ],
          ),
        );
        if (onlyThis == null) return;
        if (onlyThis) {
          await app.updateOnlyThis(old, edited..repeat = Repeat.none);
          nav.pop();
          return;
        }
      }
      await app.update(edited);
      nav.pop();
    } else {
      final saved = await app.saveNew([d.applyTo(app.newReminder(title: d.title))]);
      nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: saved.first.id)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final d = _draft!;
    final canSave = d.canSave(app.now().toUtc(), d.existing?.timeZone ?? app.deviceZone);
    return Scaffold(
      appBar: AppBar(
        title: Text(d.existing == null ? s('newReminder') : s('editReminder')),
        actions: [TextButton(onPressed: canSave ? _save : null, child: Text(s('save')))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ReminderForm(draft: d, autofocusTitle: d.existing == null, onChanged: () => setState(() {})),
          const SizedBox(height: 24),
          FilledButton(onPressed: canSave ? _save : null, child: Text(s('save'))),
        ],
      ),
    );
  }
}
