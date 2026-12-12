import 'dart:io';
import 'dart:typed_data';

import 'package:crop_your_image/crop_your_image.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../extraction/text_recognizer.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'edit_screen.dart';
import 'review_screen.dart';

enum _Stage { preview, cropping, reading, blurry, failed }

/// Screen 3: look at the screenshot, crop it, read it.
class PreviewScreen extends StatefulWidget {
  const PreviewScreen({super.key, this.imagePath, this.sample})
      : assert(imagePath != null || sample != null);

  final String? imagePath;

  /// Prototype: a sample chat stands in for a real screenshot.
  final SampleChat? sample;

  @override
  State<PreviewScreen> createState() => _PreviewScreenState();
}

class _PreviewScreenState extends State<PreviewScreen> {
  late String? _imagePath = widget.imagePath;
  late String _sampleId = widget.sample?.id ?? 'two';
  _Stage _stage = _Stage.preview;
  Uint8List? _cropBytes;
  final _crop = CropController();
  OcrResult? _result;

  Future<void> _startCrop() async {
    final bytes = await File(_imagePath!).readAsBytes();
    setState(() {
      _cropBytes = bytes;
      _stage = _Stage.cropping;
    });
  }

  Future<void> _onCropped(CropResult r) async {
    if (r is CropSuccess) {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/crop_${DateTime.now().millisecondsSinceEpoch}.png');
      await f.writeAsBytes(r.croppedImage);
      setState(() => _imagePath = f.path);
    }
    if (mounted) setState(() => _stage = _Stage.preview);
  }

  Future<void> _read() async {
    final app = AppScope.read(context);
    setState(() => _stage = _Stage.reading);
    // A sample chat (Add > examples) is read from its sample text; a real
    // picture goes to the app's recognizer.
    TextRecognizer recognizer = app.recognizer;
    if (widget.sample != null && recognizer is! SampleTextRecognizer) {
      recognizer = SampleTextRecognizer(sampleId: _sampleId);
    }
    if (recognizer is SampleTextRecognizer) recognizer.sampleId = _sampleId;
    if (recognizer.uploadsImage && app.prefs.cloudOcr == null) {
      final allow = await _askCloud();
      if (!mounted) return;
      await app.updatePrefs((p) => p.cloudOcr = allow);
    }
    final result = await recognizer.read(_imagePath ?? '');
    if (!mounted) return;
    _result = result;
    if (result.status == OcrStatus.failed || result.text.trim().isEmpty) {
      setState(() => _stage = _Stage.failed);
    } else if (result.status == OcrStatus.blurry || result.confidence < 0.6) {
      setState(() => _stage = _Stage.blurry);
    } else {
      _goReview();
    }
  }

  Future<bool> _askCloud() async {
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.cloud_outlined),
        title: Text(s('cloudOcrTitle')),
        content: Text(s('cloudOcrBody')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(s('cloudOcrNo'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(s('cloudOcrAllow'))),
        ],
      ),
    );
    return ok ?? false;
  }

  void _goReview() {
    setState(() => _stage = _Stage.preview);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => ReviewScreen(
        kind: SourceKind.screenshot,
        text: _result!.text,
        imagePath: _imagePath,
        sample: widget.sample ??
            (AppScope.read(context).recognizer is SampleTextRecognizer
                ? sampleChats.firstWhere((s) => s.id == _sampleId)
                : null),
      ),
    ));
  }

  Future<void> _chooseAnother() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return;
    setState(() {
      _imagePath = file.path;
      _stage = _Stage.preview;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    final sample = widget.sample;

    if (_stage == _Stage.cropping && _cropBytes != null) {
      return Scaffold(
        appBar: AppBar(title: Text(s('crop'))),
        body: Column(children: [
          Padding(padding: const EdgeInsets.all(12), child: Text(s('cropHint'))),
          Expanded(child: Crop(image: _cropBytes!, controller: _crop, onCropped: _onCropped)),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              TextButton(onPressed: () => setState(() => _stage = _Stage.preview), child: Text(s('cancel'))),
              const Spacer(),
              FilledButton(onPressed: _crop.crop, child: Text(s('useCrop'))),
            ]),
          ),
        ]),
      );
    }

    final picture = sample != null
        ? ChatMock(sender: sample.sender, messages: sample.messages, blurred: sample.status == OcrStatus.blurry)
        : Image.file(File(_imagePath!), fit: BoxFit.contain);

    return Scaffold(
      appBar: AppBar(title: Text(s('previewTitle'))),
      body: Stack(children: [
        ListView(padding: const EdgeInsets.all(16), children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: picture),
          const SizedBox(height: 12),
          if (_stage == _Stage.blurry)
            _StatusCard(
              color: scheme.tertiaryContainer,
              icon: Icons.blur_on,
              title: s('blurryTitle'),
              body: s('blurryBody'),
              actions: [
                FilledButton(onPressed: _goReview, child: Text(s('readAnyway'))),
                if (sample == null) TextButton(onPressed: _chooseAnother, child: Text(s('chooseAnother'))),
              ],
            ),
          if (_stage == _Stage.failed)
            _StatusCard(
              color: scheme.errorContainer,
              icon: Icons.image_not_supported_outlined,
              title: s('readFailedTitle'),
              body: s('readFailedBody'),
              actions: [
                if (sample == null) FilledButton.tonal(onPressed: _chooseAnother, child: Text(s('chooseAnother'))),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(s('pasteText')),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context)
                      .pushReplacement(MaterialPageRoute<void>(builder: (_) => const EditScreen())),
                  child: Text(s('writeManually')),
                ),
              ],
            ),
          if (sample == null && AppScope.of(context).recognizer is SampleTextRecognizer) ...[
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s('ocrPrototype'), style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text(s('ocrPrototypeBody'), style: Theme.of(context).textTheme.bodySmall),
                  DropdownButton<String>(
                    isExpanded: true,
                    value: _sampleId,
                    items: [
                      for (final c in sampleChats)
                        DropdownMenuItem(value: c.id, child: Text(c.label(s.code))),
                    ],
                    onChanged: (v) => setState(() => _sampleId = v ?? _sampleId),
                  ),
                ]),
              ),
            ),
          ],
          const SizedBox(height: 96),
        ]),
        if (_stage == _Stage.reading)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black38,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 16),
                      Text(s('reading')),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
      bottomNavigationBar: _stage == _Stage.preview
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  if (_imagePath != null)
                    OutlinedButton.icon(onPressed: _startCrop, icon: const Icon(Icons.crop), label: Text(s('crop'))),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _read,
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: Text(s('readText')),
                  ),
                ]),
              ),
            )
          : null,
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.color, required this.icon, required this.title, required this.body, required this.actions});
  final Color color;
  final IconData icon;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Card(
        color: color,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 6),
            Text(body),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: actions),
          ]),
        ),
      );
}
