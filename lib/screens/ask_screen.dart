import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/assistant.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'detail_screen.dart';

class _Msg {
  _Msg.user(this.text)
      : fromUser = true,
        reply = null;
  _Msg.chit(this.reply)
      : fromUser = false,
        text = '';
  final bool fromUser;
  final String text;
  final AssistantReply? reply;
}

/// Ask Chit: type or speak a question in Myanmar, English or Chinese.
class AskScreen extends StatefulWidget {
  const AskScreen({super.key, this.initialQuestion});
  final String? initialQuestion;

  @override
  State<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends State<AskScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _msgs = <_Msg>[];
  final _speech = SpeechToText();
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialQuestion != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ask(widget.initialQuestion!));
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    if (_listening) _speech.stop();
    super.dispose();
  }

  void _ask(String q) {
    final text = q.trim();
    if (text.isEmpty) return;
    final app = AppScope.read(context);
    final reply = app.assistant.answer(text,
        reminders: app.reminders, log: app.data.completions, now: app.now().toUtc(), zone: app.deviceZone);
    setState(() {
      _msgs
        ..add(_Msg.user(text))
        ..add(_Msg.chit(reply));
      _input.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _toggleMic() async {
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      if (_input.text.trim().isNotEmpty) _ask(_input.text);
      return;
    }
    final ok = await _speech.initialize(onStatus: (st) {
      if (st == 'done' || st == 'notListening') {
        if (mounted && _listening) {
          setState(() => _listening = false);
          if (_input.text.trim().isNotEmpty) _ask(_input.text);
        }
      }
    }, onError: (_) {
      if (mounted) setState(() => _listening = false);
    });
    if (!ok) {
      messenger.showSnackBar(SnackBar(content: Text(s('askMicDenied'))));
      return;
    }
    final localeId = switch (s.code) {
      'my' => 'my_MM',
      'zh' => 'zh_CN',
      _ => 'en_US',
    };
    setState(() => _listening = true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(localeId: localeId),
      onResult: (r) => setState(() => _input.text = r.recognizedWords),
    );
  }

  String _replyText(S s, AssistantReply r) {
    final args = {...r.args};
    if (args['day'] is DateTime) args['day'] = s.date(args['day'] as DateTime, withYear: false);
    return s(r.key, args);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final suggestions = [
      s('askSuggestToday'),
      s('askSuggestWeek'),
      s('askSuggestBring'),
      s('askSuggestOverdue'),
      s('askSuggestNext'),
    ];

    Widget bubble({required bool user, required Widget child}) => Align(
          alignment: user ? Alignment.centerRight : Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!user) ...[
                const CircleAvatar(
                  radius: 16,
                  backgroundColor: ChitColors.teal,
                  child: Icon(Icons.auto_awesome, size: 16, color: Colors.white),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 320),
                  margin: const EdgeInsets.symmetric(vertical: 5),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: user ? ChitColors.teal : (Theme.of(context).cardTheme.color ?? scheme.surface),
                    border: user ? null : Border.all(color: scheme.outlineVariant),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(user ? 18 : 4),
                      bottomRight: Radius.circular(user ? 4 : 18),
                    ),
                  ),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: user ? Colors.white : scheme.onSurface, fontSize: 15),
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        );

    Widget miniCard(Reminder r) => InkWell(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: r.id))),
          child: Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: ChitColors.mint.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(r.isDone ? Icons.check_circle : Icons.event_note, size: 18, color: ChitColors.teal),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.title, style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF10201E))),
                  Text(dueLabel(context, r), style: const TextStyle(fontSize: 12, color: Color(0xFF41524F))),
                ]),
              ),
              const Icon(Icons.chevron_right, size: 18, color: Color(0xFF41524F)),
            ]),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(s('askTitle'))),
      body: Column(children: [
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            children: [
              bubble(user: false, child: Text(s('askHello'))),
              for (final m in _msgs)
                if (m.fromUser)
                  bubble(user: true, child: Text(m.text))
                else
                  bubble(
                    user: false,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_replyText(s, m.reply!)),
                      for (final r in m.reply!.items.take(6)) miniCard(r),
                    ]),
                  ),
            ],
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final q in suggestions)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ActionChip(label: Text(q), onPressed: () => _ask(q)),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _ask,
                  decoration: InputDecoration(
                    hintText: _listening ? s('askListening') : s('askHint'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: s('askListening'),
                onPressed: _toggleMic,
                icon: Icon(_listening ? Icons.stop : Icons.mic),
                style: IconButton.styleFrom(
                  backgroundColor: _listening ? ChitColors.coral : null,
                  foregroundColor: _listening ? Colors.white : null,
                  minimumSize: const Size(48, 48),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                tooltip: s('askTitle'),
                onPressed: () => _ask(_input.text),
                icon: const Icon(Icons.send),
                style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
