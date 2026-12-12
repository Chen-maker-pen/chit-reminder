import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Weekly recap: what got done, on time, the streak — encouraging, never nagging.
class RecapScreen extends StatelessWidget {
  const RecapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final w = app.recap;
    final scheme = Theme.of(context).colorScheme;
    final maxCount = w.counts.fold(1, (a, b) => a > b ? a : b);
    String n(int v) => s.myanmar ? S.toMyanmarDigits('$v') : '$v';

    Widget stat(String value, String label, IconData icon, Color color) => Expanded(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: color),
                const SizedBox(height: 8),
                Text(value, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                Text(label, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
              ]),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(s('yourWeek'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          stat(n(w.total), s('recapDone'), Icons.task_alt, ChitColors.teal),
          const SizedBox(width: 10),
          stat(w.total == 0 ? '–' : '${n(w.onTimePercent)}%', s('recapOnTime'), Icons.schedule, ChitColors.coral),
          const SizedBox(width: 10),
          stat(n(w.streak), s('recapStreak'), Icons.local_fire_department, const Color(0xFFE0A100)),
        ]),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
            child: Column(children: [
              SizedBox(
                height: 150,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        if (w.counts[i] > 0)
                          Text(n(w.counts[i]), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        const SizedBox(height: 4),
                        Container(
                          height: 8 + 110 * w.counts[i] / maxCount,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            color: i == 6 ? ChitColors.coral : ChitColors.teal.withValues(alpha: w.counts[i] == 0 ? 0.15 : 0.85),
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ]),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              Row(children: [
                for (final d in w.days)
                  Expanded(
                    child: Text(
                      s.weekday(d),
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                    ),
                  ),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          color: ChitColors.mint,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              const Icon(Icons.emoji_events_outlined, color: ChitColors.tealDeep, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    w.total == 0
                        ? s('recapEmpty')
                        : w.bestDay == null
                            ? s('recapCheer')
                            : s('recapBestDay', {'day': s.date(w.bestDay!, withYear: false)}),
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF0E2B28)),
                  ),
                  if (w.total > 0) Text(s('recapCheer'), style: const TextStyle(color: Color(0xFF2D4A46))),
                  const SizedBox(height: 4),
                  Text(s('recapOpen', {'n': w.stillOpen}), style: const TextStyle(color: Color(0xFF2D4A46), fontSize: 13)),
                ]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
