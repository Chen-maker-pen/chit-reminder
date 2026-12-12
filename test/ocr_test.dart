import 'package:chit_reminder/extraction/ocr.dart';
import 'package:chit_reminder/extraction/text_recognizer.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fixed implements TextRecognizer {
  _Fixed(this.result, {this.cloud = false});
  final OcrResult result;
  final bool cloud;
  int calls = 0;
  @override
  bool get uploadsImage => cloud;
  @override
  String get name => 'fixed';
  @override
  Future<OcrResult> read(String imagePath) async {
    calls++;
    return result;
  }
}

void main() {
  const ok = OcrStatus.ok;

  test('English and Chinese stay on the phone; Myanmar-looking results go to the cloud', () {
    expect(HybridTextRecognizer.needsCloud(const OcrResult(ok, text: 'Lab tomorrow at 9 AM, bring your ID card please'), expectMyanmar: false), isFalse);
    expect(HybridTextRecognizer.needsCloud(const OcrResult(ok, text: '明天上午9点实验课，记得带学生证。'), expectMyanmar: false), isFalse);
    // ML Kit on a Myanmar chat: only the English words survive.
    expect(HybridTextRecognizer.needsCloud(const OcrResult(ok, text: 'Lab 9 ID card Report Friday 5 PM'), expectMyanmar: true), isTrue);
    expect(HybridTextRecognizer.needsCloud(const OcrResult(OcrStatus.failed), expectMyanmar: false), isTrue);
    expect(HybridTextRecognizer.needsCloud(const OcrResult(ok, text: 'မနက်ဖြန် Lab'), expectMyanmar: true), isFalse);
  });

  test('the cloud is used only when allowed, and a cloud failure keeps the phone result', () async {
    const weak = OcrResult(ok, text: 'Lab 9');
    final local = _Fixed(weak);
    final cloud = _Fixed(const OcrResult(ok, text: 'မနက်ဖြန် ၉ နာရီ Lab'), cloud: true);
    var allowed = false;
    final h = HybridTextRecognizer(onDevice: local, cloud: cloud, cloudAllowed: () => allowed, expectMyanmar: () => true);
    expect(h.uploadsImage, isTrue);

    expect((await h.read('x')).text, 'Lab 9');
    expect(cloud.calls, 0);

    allowed = true;
    expect((await h.read('x')).text, contains('မနက်ဖြန်'));
    expect(h.lastUsedCloud, isTrue);

    final failing = HybridTextRecognizer(
        onDevice: local, cloud: _Fixed(const OcrResult(OcrStatus.failed), cloud: true), cloudAllowed: () => true, expectMyanmar: () => true);
    expect((await failing.read('x')).text, 'Lab 9');
  });

  test('without a cloud reader nothing is uploaded', () async {
    final h = HybridTextRecognizer(onDevice: _Fixed(const OcrResult(ok, text: 'hi')), cloudAllowed: () => true, expectMyanmar: () => true);
    expect(h.uploadsImage, isFalse);
    expect((await h.read('x')).text, 'hi');
  });
}
