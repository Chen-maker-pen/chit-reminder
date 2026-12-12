import 'package:material_ui/material_ui.dart' hide DayPeriod;

import '../l10n/strings.dart';
import '../models/draft.dart';
import '../models/models.dart';
import '../parsing/date_time_parser.dart';
import '../services/reminder_time.dart';
import 'common.dart';

/// The fields of one reminder: title, deadline, alert, location and note,
/// plus the questions the app must ask (which date, AM or PM, past date).
class ReminderForm extends StatefulWidget {
  const ReminderForm({super.key, required this.draft, required this.onChanged, this.autofocusTitle = false});
  final ReminderDraft draft;
  final VoidCallback onChanged;
  final bool autofocusTitle;

  @override
  State<ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<ReminderForm> {
  late final _title = TextEditingController(text: widget.draft.title);
  late final _note = TextEditingController(text: widget.draft.note);
  late final _location = TextEditingController(text: widget.draft.location ?? '');

  ReminderDraft get d => widget.draft;

  @override
  void didUpdateWidget(ReminderForm old) {
    super.didUpdateWidget(old);
    if (_title.text != d.title) _title.text = d.title;
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    _location.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: d.date ?? (d.dateOptions.isNotEmpty ? d.dateOptions.first : now),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) {
      d.chooseDate(picked);
      _changed();
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: d.hour ?? 9, minute: d.minute ?? 0),
    );
    if (picked != null) {
      d.chosenPeriod = null;
      d.chooseTime(picked.hour, picked.minute);
      _changed();
    }
  }

  Future<void> _pickCustomAlert() async {
    final now = DateTime.now();
    final base = d.customAlert?.naive ?? d.due?.naive ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: base.isBefore(now) ? now : base,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (time == null) return;
    d.customAlert = LocalDateTime(date.year, date.month, date.day, time.hour, time.minute);
    d.alertMode = AlertMode.custom;
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final scheme = Theme.of(context).colorScheme;
    final now = app.now().toUtc();
    final zone = d.existing?.timeZone ?? app.deviceZone;

    Widget question(IconData icon, String text, List<Widget> choices, {Color? color}) => Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: (color ?? scheme.tertiaryContainer),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, size: 18),
              const SizedBox(width: 6),
              Expanded(child: Text(text)),
            ]),
            if (choices.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 4, children: choices),
            ],
          ]),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _title,
          autofocus: widget.autofocusTitle,
          decoration: InputDecoration(
            labelText: s('title'),
            errorText: d.title.trim().isEmpty ? s('titleRequired') : null,
          ),
          onChanged: (v) {
            d.title = v;
            _changed();
          },
        ),
        const SizedBox(height: 12),

        // ---- Questions the app must ask
        if (d.needsDateChoice)
          question(Icons.help_outline, s('whichDate', {'phrase': d.datePhrase ?? ''}), [
            for (final o in d.dateOptions)
              ChoiceChip(
                label: Text(s.date(o)),
                selected: false,
                onSelected: (_) {
                  d.chooseDate(o);
                  _changed();
                },
              ),
          ]),
        if (d.needsPeriodChoice)
          question(Icons.wb_twilight, s('morningOrNight', {'phrase': d.timePhrase ?? ''}), [
            for (final p in DayPeriod.values)
              ChoiceChip(
                label: Text('${s.period(p)} · ${s.time(_hourFor(p), d.minute ?? 0)}'),
                selected: false,
                onSelected: (_) {
                  d.choosePeriod(p);
                  _changed();
                },
              ),
          ]),

        // ---- Date and time
        Row(children: [
          Expanded(
            child: _FieldButton(
              icon: Icons.event,
              label: s('date'),
              value: d.date == null ? (d.needsDateChoice ? s('chooseDate') : s('noDate')) : s.date(d.date!),
              onTap: _pickDate,
              onClear: d.date == null ? null : () {
                d.clearDate();
                _changed();
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _FieldButton(
              icon: Icons.schedule,
              label: s('time'),
              value: d.hour == null
                  ? s('chooseTime')
                  : d.needsPeriodChoice
                      ? '${d.hour! % 12 == 0 ? 12 : d.hour! % 12}:${(d.minute ?? 0).toString().padLeft(2, '0')} ?'
                      : s.time(d.hour!, d.minute ?? 0),
              highlight: d.date != null && d.hour == null,
              onTap: d.date == null && !d.needsDateChoice ? _pickDateThenTime : _pickTime,
              onClear: d.hour == null ? null : () {
                d.clearTime();
                _changed();
              },
            ),
          ),
        ]),
        if (d.date != null || d.hour != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              s('tzLabel', {
                'name': zoneName(zone, lang: s.code),
                'offset': ReminderTime.offsetLabel(zone, now),
              }),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (d.blocksAsPast(now, zone))
          question(Icons.history, s('pastWarning'), const [], color: scheme.errorContainer),
        if (d.multipleTimes && d.existing == null)
          question(Icons.rule, s('multipleTimes'), const []),
        if (d.date == null && !d.needsDateChoice && d.existing == null)
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 4),
            child: Text(s('noDateInfo'), style: Theme.of(context).textTheme.bodySmall),
          ),

        // ---- Alert
        const SizedBox(height: 12),
        DropdownButtonFormField<AlertMode>(
          isExpanded: true,
          initialValue: d.alertMode,
          decoration: InputDecoration(labelText: s('alert'), prefixIcon: const Icon(Icons.notifications_outlined)),
          items: [
            for (final m in [AlertMode.atTime, AlertMode.min15, AlertMode.hour1, AlertMode.day1, AlertMode.custom, AlertMode.none])
              DropdownMenuItem(value: m, child: Text(s.alertMode(m), overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (m) {
            if (m == null) return;
            if (m == AlertMode.custom) {
              _pickCustomAlert();
              return;
            }
            d.alertMode = m;
            _changed();
          },
        ),
        if (d.alertMode == AlertMode.custom && d.customAlert != null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: InkWell(
              onTap: _pickCustomAlert,
              child: Text(s('customAlertAt', {'when': s.localDue(d.customAlert)}),
                  style: TextStyle(color: scheme.primary)),
            ),
          ),
        if (d.alertMode != AlertMode.none && d.alertMode != AlertMode.custom && d.hour == null)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(s('needsTimeForAlert'), style: TextStyle(color: scheme.tertiary, fontSize: 12)),
          ),

        if (d.date != null) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<Repeat>(
            isExpanded: true,
            initialValue: d.repeat,
            decoration: InputDecoration(labelText: s('repeat'), prefixIcon: const Icon(Icons.repeat)),
            items: [for (final r in Repeat.values) DropdownMenuItem(value: r, child: Text(s('repeat_${r.name}'), overflow: TextOverflow.ellipsis))],
            onChanged: (r) {
              d.repeat = r ?? Repeat.none;
              _changed();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.lightbulb_outline),
            title: Text(s('prepToggle')),
            subtitle: Text(s('prepToggleBody')),
            value: d.prep,
            onChanged: (v) {
              d.prep = v;
              _changed();
            },
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _location,
          decoration: InputDecoration(labelText: s('location'), prefixIcon: const Icon(Icons.place_outlined)),
          onChanged: (v) {
            d.location = v;
            widget.onChanged();
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 4,
          decoration: InputDecoration(labelText: s('note'), prefixIcon: const Icon(Icons.notes)),
          onChanged: (v) {
            d.note = v;
            widget.onChanged();
          },
        ),
      ],
    );
  }

  int _hourFor(DayPeriod p) {
    final h12 = d.hour! % 12 == 0 ? 12 : d.hour! % 12;
    return p == DayPeriod.am ? (h12 == 12 ? 0 : h12) : (h12 == 12 ? 12 : h12 + 12);
  }

  Future<void> _pickDateThenTime() async {
    await _pickDate();
    if (d.date != null && mounted) await _pickTime();
  }
}

class _FieldButton extends StatelessWidget {
  const _FieldButton({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
    this.highlight = false,
  });
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: onClear == null
              ? null
              : IconButton(icon: const Icon(Icons.close, size: 18), onPressed: onClear),
        ),
        child: Text(value,
            style: TextStyle(color: highlight ? scheme.primary : null, fontWeight: highlight ? FontWeight.w600 : null)),
      ),
    );
  }
}
