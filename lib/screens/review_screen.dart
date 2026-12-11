import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../extraction/text_recognizer.dart';
import '../l10n/strings.dart';
import '../models/draft.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../widgets/reminder_form.dart';
import 'detail_screen.dart';

/// Screen 4: check each suggested reminder, pick the ones to keep, save.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.kind, required this.text, this.imagePath, this.sample});

  final SourceKind kind;
  final String text;
  final String? imagePath;
  final SampleChat? sample;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late DateTime _base;
  bool _baseConfirmed = false;
  bool _showOriginal = true;
  List<ReminderDraft> _drafts = [];
  List<String>? _savedIds;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_drafts.isNotEmpty || _savedIds != null) return;
    final app = AppScope.read(context);
    final now = app.now();
    _base = DateTime(now.year, now.month, now.day);
    final tasks = app.extractor.extract(widget.text, base: now);
    _drafts = [for (final t in tasks) ReminderDraft.fromSuggestion(t, app.prefs.defaultAlert)];
    if (_drafts.isEmpty) {
      _drafts = [ReminderDraft(title: '', note: widget.text, alertMode: app.prefs.defaultAlert)];
    }
  }

  bool get _needsBaseQuestion =>
      !_baseConfirmed && _drafts.any((d) => d.selected && d.relative && !d.dateTouched);

  void _setBase(DateTime day) {
    final app = AppScope.read(context);
    final now = app.now();
    setState(() {
      _base = DateTime(day.year, day.month, day.day);
      _baseConfirmed = true;
      final moment = DateTime(day.year, day.month, day.day, now.hour, now.minute);
      for (final d in _drafts) {
        if (d.sentence != null && !d.dateTouched && d.relative) {
          d.applyParse(app.extractor.reparse(d.sentence!, base: moment));
        }
      }
    });
  }

  Future<String?> _keepImage(String path) async {
    final app = AppScope.read(context);
    final dir = app.store.imageDir;
    if (dir == null) return path;
    await dir.create(recursive: true);
    final ext = path.contains('.') ? path.substring(path.lastIndexOf('.')) : '.jpg';
    final target = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}$ext';
    await File(path).copy(target);
    return target;
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    setState(() => _saving = true);
    final source = app.newSource(
      widget.kind,
      text: widget.text,
      imagePath: widget.imagePath == null ? null : await _keepImage(widget.imagePath!),
    )
      ..sentOn = _base
      ..sentOnConfirmed = _baseConfirmed;

    final fresh = <Reminder>[];
    final ids = <String>[];
    for (final d in _drafts.where((d) => d.selected)) {
      final dup = d.duplicate;
      if (dup != null && d.updateDuplicate) {
        final updated = d.applyTo(dup.copy())..sourceId = source.id;
        if (!app.data.sources.any((s) => s.id == source.id)) {
          await app.saveNew(const [], source: source);
        }
        await app.update(updated);
        ids.add(updated.id);
      } else {
        fresh.add(d.applyTo(app.newReminder(title: d.title, sourceId: source.id)));
      }
    }
    final saved = await app.saveNew(fresh, source: source);
    ids.addAll(saved.map((r) => r.id));
    if (!mounted) return;
    setState(() {
      _savedIds = ids;
      _saving = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_savedIds != null) return _SavedView(ids: _savedIds!);
    final s = S.of(context);
    final app = AppScope.of(context);
    final now = app.now().toUtc();
    final scheme = Theme.of(context).colorScheme;

    for (final d in _drafts) {
      d.duplicate = d.title.trim().isEmpty ? null : app.findDuplicate(d.title, d.due);
    }
    final selected = _drafts.where((d) => d.selected).toList();
    final canSave = selected.isNotEmpty &&
        !_needsBaseQuestion &&
        selected.every((d) => d.canSave(now, app.deviceZone));
    final relPhrase = _drafts.firstWhere((d) => d.relative, orElse: () => ReminderDraft()).datePhrase ??
        _drafts.firstWhere((d) => d.relative, orElse: () => ReminderDraft()).timePhrase ??
        '';

    return Scaffold(
      appBar: AppBar(title: Text(s('reviewTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          // ---- Original message, side by side with the suggestions
          Card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ListTile(
                leading: Icon(widget.kind == SourceKind.screenshot ? Icons.image_outlined : Icons.notes),
                title: Text(s('original')),
                trailing: TextButton(
                  onPressed: () => setState(() => _showOriginal = !_showOriginal),
                  child: Text(_showOriginal ? s('hideOriginal') : s('showOriginal')),
                ),
              ),
              if (_showOriginal) ...[
                if (widget.imagePath != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: Image.file(File(widget.imagePath!), fit: BoxFit.contain),
                    ),
                  )
                else if (widget.sample != null && widget.kind == SourceKind.screenshot)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: ChatMock(sender: widget.sample!.sender, messages: widget.sample!.messages),
                  ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(widget.text, style: Theme.of(context).textTheme.bodyMedium),
                ),
              ],
            ]),
          ),

          // ---- Which day was it sent?
          if (_drafts.any((d) => d.relative))
            Card(
              color: _needsBaseQuestion ? scheme.tertiaryContainer : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.event_available_outlined),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _baseConfirmed ? s('sentOn', {'date': s.date(_base)}) : s('sentWhen'),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                  if (!_baseConfirmed) ...[
                    const SizedBox(height: 4),
                    Text(s('sentWhenBody', {'phrase': relPhrase})),
                  ],
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [
                    ChoiceChip(
                      label: Text(s('sentToday')),
                      selected: _baseConfirmed && _isSameDay(_base, app.now()),
                      onSelected: (_) => _setBase(app.now()),
                    ),
                    ChoiceChip(
                      label: Text(s('sentYesterday')),
                      selected: _baseConfirmed && _isSameDay(_base, app.now().subtract(const Duration(days: 1))),
                      onSelected: (_) => _setBase(app.now().subtract(const Duration(days: 1))),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.calendar_month, size: 18),
                      label: Text(s('pickDate')),
                      onPressed: () async {
                        final n = app.now();
                        final d = await showDatePicker(
                          context: context,
                          initialDate: _base,
                          firstDate: n.subtract(const Duration(days: 365)),
                          lastDate: n,
                        );
                        if (d != null) _setBase(d);
                      },
                    ),
                  ]),
                ]),
              ),
            ),

          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              _drafts.length > 1 ? s('tasksFound', {'n': _drafts.length}) : s('oneTaskFound'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),

          // ---- One card per suggested reminder
          for (final (i, d) in _drafts.indexed)
            Card(
              key: ObjectKey(d),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: d.selected,
                    onChanged: (v) => setState(() => d.selected = v ?? false),
                    title: Text('${i + 1}. ${d.title.isEmpty ? '…' : d.title}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: d.sentence == null
                        ? null
                        : Text(s('fromText', {'text': d.sentence}), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ),
                  if (d.selected) ...[
                    if (d.duplicate != null) _DuplicateNotice(draft: d, onChanged: () => setState(() {})),
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: ReminderForm(draft: d, onChanged: () => setState(() {})),
                    ),
                  ],
                ]),
              ),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _drafts.add(ReminderDraft(alertMode: app.prefs.defaultAlert))),
            icon: const Icon(Icons.add),
            label: Text(s('addAnother')),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!canSave && selected.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(s('fixFirst'), style: TextStyle(color: scheme.tertiary)),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('review-save'),
                onPressed: canSave && !_saving ? _save : null,
                icon: const Icon(Icons.check),
                label: Text(selected.length > 1 ? s('saveN', {'n': selected.length}) : s('saveOne')),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
}

class _DuplicateNotice extends StatelessWidget {
  const _DuplicateNotice({required this.draft, required this.onChanged});
  final ReminderDraft draft;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final dup = draft.duplicate!;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.copy_all_outlined, size: 18),
          const SizedBox(width: 6),
          Expanded(child: Text(s('duplicateTitle'), style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 4),
        Text('${dup.title} · ${dueLabel(context, dup)}'),
        const SizedBox(height: 6),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(s('saveAsNew'))),
            ButtonSegment(value: true, label: Text(s('updateExisting'))),
          ],
          selected: {draft.updateDuplicate},
          onSelectionChanged: (v) {
            draft.updateDuplicate = v.first;
            onChanged();
          },
        ),
      ]),
    );
  }
}

/// "Saved" state: shows saving and alert scheduling as separate facts.
class _SavedView extends StatelessWidget {
  const _SavedView({required this.ids});
  final List<String> ids;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final saved = [for (final id in ids) app.byId(id)].whereType<Reminder>().toList();
    return Scaffold(
      appBar: AppBar(title: Text(s('savedTitle')), automaticallyImplyLeading: false),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Icon(Icons.check_circle, size: 56, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(saved.length > 1 ? s('savedN', {'n': saved.length}) : s('savedOne'),
                style: Theme.of(context).textTheme.titleLarge),
          ]),
        ),
        if (!app.notificationsAllowed) const NotificationsOffBanner(),
        for (final r in saved)
          ListTile(
            title: Text(r.title),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dueLabel(context, r)),
              AlertStatusLine(reminder: r, dense: true),
            ]),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: r.id))),
          ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
            child: Text(s('backToToday')),
          ),
        ),
      ),
    );
  }
}
