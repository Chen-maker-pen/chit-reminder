import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart' as mlkit;

import 'text_recognizer.dart';

/// Real text reading for screenshots.
///
/// * On the phone: Google ML Kit (free, offline). Reads English and Chinese,
///   but has no Myanmar model.
/// * In the cloud: Gemini through Firebase AI Logic, used for Myanmar text
///   and when the phone finds too little. Only switched on in builds made
///   with `--dart-define=CHIT_CLOUD_OCR=true`, after the Firebase project is
///   on the paid (Blaze) plan so pictures are not used to train models.

const cloudOcrEnabled = bool.fromEnvironment('CHIT_CLOUD_OCR');
const cloudOcrModel = String.fromEnvironment('CHIT_OCR_MODEL', defaultValue: 'gemini-2.5-flash-lite');

final _myanmar = RegExp(r'[က-႟]');
final _han = RegExp(r'[一-鿿]');
final _letters = RegExp(r'[A-Za-zက-႟一-鿿]');

class MlKitTextRecognizer implements TextRecognizer {
  @override
  bool get uploadsImage => false;
  @override
  String get name => 'ML Kit (on this phone)';

  @override
  Future<OcrResult> read(String imagePath) async {
    if (imagePath.isEmpty || !File(imagePath).existsSync()) return const OcrResult(OcrStatus.failed);
    final input = mlkit.InputImage.fromFilePath(imagePath);
    // The Chinese model also reads Latin letters; the Latin model is better
    // for pure English. Run Latin first and Chinese only when it helps.
    final latin = mlkit.TextRecognizer(script: mlkit.TextRecognitionScript.latin);
    final chinese = mlkit.TextRecognizer(script: mlkit.TextRecognitionScript.chinese);
    try {
      final a = await latin.processImage(input);
      var best = a.text;
      final b = await chinese.processImage(input);
      if (_han.hasMatch(b.text)) best = b.text;
      return _result(best);
    } catch (_) {
      return const OcrResult(OcrStatus.failed);
    } finally {
      await latin.close();
      await chinese.close();
    }
  }
}

OcrResult _result(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const OcrResult(OcrStatus.failed);
  final letters = _letters.allMatches(text).length;
  // Mostly symbols and stray marks: the picture was probably blurry.
  final ratio = letters / text.replaceAll(RegExp(r'\s'), '').length;
  return OcrResult(ratio < 0.4 ? OcrStatus.blurry : OcrStatus.ok, text: text, confidence: ratio < 0.4 ? 0.4 : 0.9);
}

class GeminiTextRecognizer implements TextRecognizer {
  GeminiTextRecognizer({this.model = cloudOcrModel});
  final String model;

  @override
  bool get uploadsImage => true;
  @override
  String get name => 'Gemini ($model)';

  static const _prompt = '''
You read chat screenshots for a reminder app. Copy the text of the chat messages exactly as written, one message per line, in their original language (Myanmar, English or Chinese). Keep Myanmar digits as they are. Leave out the phone status bar, app buttons, reactions and the "typing" line. Put the message date or day header on its own line if one is visible.
If the picture is too blurry to read, answer only BLURRY. If it has no readable text, answer only NONE.''';

  @override
  Future<OcrResult> read(String imagePath) async {
    if (imagePath.isEmpty || !File(imagePath).existsSync()) return const OcrResult(OcrStatus.failed);
    try {
      final bytes = await File(imagePath).readAsBytes();
      final lower = imagePath.toLowerCase();
      final mime = lower.endsWith('.png') ? 'image/png' : lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg';
      final m = FirebaseAI.googleAI(app: Firebase.app())
          .generativeModel(model: model, generationConfig: GenerationConfig(temperature: 0, maxOutputTokens: 2048));
      final res = await m.generateContent([
        Content.multi([TextPart(_prompt), InlineDataPart(mime, bytes)]),
      ]);
      final text = (res.text ?? '').trim();
      if (text == 'BLURRY') return const OcrResult(OcrStatus.blurry, confidence: 0.3);
      if (text.isEmpty || text == 'NONE') return const OcrResult(OcrStatus.failed);
      return OcrResult(OcrStatus.ok, text: text, confidence: 0.95);
    } catch (_) {
      return const OcrResult(OcrStatus.failed);
    }
  }
}

/// Phone first; the cloud for Myanmar or when the phone reads too little.
class HybridTextRecognizer implements TextRecognizer {
  HybridTextRecognizer({
    required this.onDevice,
    this.cloud,
    required this.cloudAllowed,
    required this.expectMyanmar,
  });

  final TextRecognizer onDevice;
  final TextRecognizer? cloud;

  /// The user agreed to cloud reading.
  final bool Function() cloudAllowed;

  /// The app is in Myanmar, so screenshots are likely Myanmar too.
  final bool Function() expectMyanmar;

  @override
  bool get uploadsImage => cloud != null;
  @override
  String get name => cloud == null ? onDevice.name : '${onDevice.name} + ${cloud!.name}';

  /// What [read] decided last time, for tests.
  bool lastUsedCloud = false;

  @override
  Future<OcrResult> read(String imagePath) async {
    lastUsedCloud = false;
    final local = await onDevice.read(imagePath);
    final c = cloud;
    if (c == null || !cloudAllowed()) return local;
    if (!needsCloud(local, expectMyanmar: expectMyanmar())) return local;
    final remote = await c.read(imagePath);
    lastUsedCloud = true;
    return remote.status == OcrStatus.failed ? local : remote;
  }

  /// ML Kit cannot read Myanmar letters: it returns little or nothing, or
  /// stray Latin marks. Chinese or plenty of English means the phone did fine.
  static bool needsCloud(OcrResult local, {required bool expectMyanmar}) {
    if (local.status != OcrStatus.ok) return true;
    final t = local.text;
    if (_myanmar.hasMatch(t)) return false;
    if (_han.allMatches(t).length >= 4) return false;
    final words = RegExp(r'[A-Za-z]{3,}').allMatches(t).length;
    if (expectMyanmar) return words < 12;
    return words < 4;
  }
}
