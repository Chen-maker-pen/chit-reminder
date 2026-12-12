import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../extraction/text_recognizer.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import '../services/share_codec.dart';
import 'edit_screen.dart';
import 'import_screen.dart';
import 'preview_screen.dart';
import 'review_screen.dart';

/// Screen 2: Choose Screenshot, Paste Text or Write Manually.
class AddScreen extends StatefulWidget {
  const AddScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AddScreen()));

  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  final _paste = TextEditingController();
  bool _pasteOpen = false;
  bool _photoDenied = false;

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  Future<void> _chooseScreenshot() async {
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (file == null || !mounted) return;
      setState(() => _photoDenied = false);
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => PreviewScreen(imagePath: file.path),
      ));
    } on PlatformException catch (e) {
      if (e.code.contains('denied') || e.code.contains('access')) {
        setState(() => _photoDenied = true);
      } else {
        rethrow;
      }
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(S.of(context)('clipboardEmpty'))));
      return;
    }
    setState(() {
      _pasteOpen = true;
      _paste.text = text;
    });
  }

  void _findTasks() {
    final text = _paste.text.trim();
    if (text.isEmpty) return;
    final shared = ShareCodec.find(text);
    if (shared != null) {
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ImportScreen(shared: shared)));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ReviewScreen(kind: SourceKind.pastedText, text: text),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;

    Widget option(IconData icon, String title, String body, VoidCallback onTap, {bool primary = false}) => Card(
          color: primary ? scheme.primaryContainer : null,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: Icon(icon, size: 32, color: primary ? scheme.onPrimaryContainer : scheme.primary),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(body),
            onTap: onTap,
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(s('addTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          option(Icons.add_photo_alternate_outlined, s('chooseScreenshot'), s('chooseScreenshotBody'),
              _chooseScreenshot,
              primary: true),
          if (_photoDenied)
            Card(
              color: scheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.no_photography_outlined),
                title: Text(s('photoDenied')),
                subtitle: Text(s('photoDeniedBody')),
                trailing: TextButton(
                  onPressed: openAppSettingsPage,
                  child: Text(s('openSettings')),
                ),
              ),
            ),
          option(Icons.content_paste, s('pasteText'), s('pasteTextBody'), () => setState(() => _pasteOpen = true)),
          if (_pasteOpen)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    controller: _paste,
                    autofocus: _paste.text.isEmpty,
                    minLines: 3,
                    maxLines: 8,
                    decoration: InputDecoration(hintText: s('pasteHint'), border: const OutlineInputBorder()),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 8),
                  Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    TextButton.icon(
                      onPressed: _pasteFromClipboard,
                      icon: const Icon(Icons.paste),
                      label: Text(s('pasteFromClipboard')),
                    ),
                    FilledButton(
                      onPressed: _paste.text.trim().isEmpty ? null : _findTasks,
                      child: Text(s('findTasks')),
                    ),
                  ]),
                ]),
              ),
            ),
          option(Icons.edit_note, s('writeManually'), s('writeManuallyBody'), () {
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EditScreen()));
          }),
          const SizedBox(height: 8),
          Card(
            color: scheme.secondaryContainer.withValues(alpha: 0.5),
            child: ListTile(
              leading: Icon(Icons.share_outlined, color: scheme.secondary),
              title: Text(s('shareInTip'), style: const TextStyle(fontSize: 14)),
            ),
          ),
          const SizedBox(height: 8),
          SectionHeader(s('sampleChats')),
          for (final sample in sampleChats)
            ListTile(
              dense: true,
              leading: const Icon(Icons.science_outlined),
              title: Text(sample.label(s.code)),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => PreviewScreen(sample: sample),
              )),
            ),
        ],
      ),
    );
  }
}
