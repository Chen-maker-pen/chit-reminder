// OCR sits behind this interface. The provider (on-device vs cloud) is still
// to be decided after Myanmar accuracy tests, so v1 ships a sample-data
// implementation. A cloud provider must explain what is uploaded and why
// before sending the picture (see [TextRecognizer.uploadsImage]).

enum OcrStatus { ok, blurry, failed }

class OcrResult {
  const OcrResult(this.status, {this.text = '', this.confidence = 1});
  final OcrStatus status;
  final String text;

  /// 0–1. Below ~0.6 the preview warns that the picture looks blurry.
  final double confidence;
}

abstract class TextRecognizer {
  /// True for a cloud provider. The app then shows a consent note before
  /// the first upload.
  bool get uploadsImage;
  String get name;
  Future<OcrResult> read(String imagePath);
}

class SampleChat {
  const SampleChat({
    required this.id,
    required this.labelEn,
    required this.labelMy,
    required this.labelZh,
    required this.sender,
    required this.messages,
    this.status = OcrStatus.ok,
    this.confidence = 0.95,
  });

  final String id;
  final String labelEn;
  final String labelMy;
  final String labelZh;
  final String sender;

  String label(String lang) => lang == 'my' ? labelMy : lang == 'zh' ? labelZh : labelEn;
  final List<String> messages;
  final OcrStatus status;
  final double confidence;

  String get text => messages.join('\n');
}

/// Prototype test data for requirements sections 1 and 7.
const sampleChats = <SampleChat>[
  SampleChat(
    id: 'clear',
    labelEn: 'Clear date and time',
    labelMy: 'ရက်နဲ့အချိန် ရှင်းတယ်',
    labelZh: '日期时间清楚',
    sender: 'Class rep',
    messages: [
      'Assignment 2 ကို ၂၀.၁၂.၂၀၂၆ ည ၁၁:၅၉ နောက်ဆုံးတင်ရမယ်။',
      'PDF နဲ့ပဲ တင်ပါ။',
    ],
  ),
  SampleChat(
    id: 'unclear',
    labelEn: 'Unclear date (03/04)',
    labelMy: 'ရက်မရှင်း (03/04)',
    labelZh: '日期不清楚 (03/04)',
    sender: 'Tutor',
    messages: [
      'Midterm presentation 03/04 မှာ ရှိမယ်။',
      'Slides ကို အရင်တစ်ရက် ပို့ထားပါ။',
    ],
  ),
  SampleChat(
    id: 'two',
    labelEn: 'Two tasks (lab + report)',
    labelMy: 'လုပ်စရာ နှစ်ခု (Lab + Report)',
    labelZh: '两个任务（实验 + 报告）',
    sender: 'Study group',
    messages: [
      'မနက်ဖြန် ၉ နာရီ lab ရှိတယ်။ ID card ယူခဲ့ပါ။ Report ကို Friday 5 PM နောက်ဆုံးတင်ရမယ်။',
    ],
  ),
  SampleChat(
    id: 'shift',
    labelEn: 'Work shift (English)',
    labelMy: 'အလုပ် shift (English)',
    labelZh: '换班通知（英文）',
    sender: 'Manager',
    messages: [
      'Hi all, shift change: Saturday 2 PM - 10 PM at Block B2.',
      "Don't forget to bring your uniform.",
    ],
  ),
  SampleChat(
    id: 'chinese',
    labelEn: 'Chinese group chat',
    labelMy: 'တရုတ် group chat',
    labelZh: '中文群聊',
    sender: '学习小组',
    messages: [
      '明天上午9点实验课，记得带学生证。',
      '报告周五下午5点前提交。',
    ],
  ),
  SampleChat(
    id: 'blurry',
    labelEn: 'Blurry picture',
    labelMy: 'ပုံဝါးနေ',
    labelZh: '模糊的图片',
    sender: 'Family',
    messages: ['ည ၈ နာရီ အမေ့ဆီ ဖုန်းဆက်ဖို့ မမေ့နဲ့'],
    status: OcrStatus.blurry,
    confidence: 0.42,
  ),
  SampleChat(
    id: 'failed',
    labelEn: 'Unreadable picture',
    labelMy: 'ဖတ်မရတဲ့ပုံ',
    labelZh: '无法读取的图片',
    sender: '—',
    messages: [],
    status: OcrStatus.failed,
    confidence: 0,
  ),
];

/// Returns the text of the chosen sample chat instead of reading the image.
class SampleTextRecognizer implements TextRecognizer {
  SampleTextRecognizer({this.sampleId = 'two', this.delay = const Duration(milliseconds: 900)});

  /// Which sample the next read returns; the preview screen lets testers pick.
  String sampleId;
  final Duration delay;

  @override
  bool get uploadsImage => false;

  @override
  String get name => 'Sample data (prototype)';

  @override
  Future<OcrResult> read(String imagePath) async {
    await Future<void>.delayed(delay);
    final sample = sampleChats.firstWhere((s) => s.id == sampleId,
        orElse: () => sampleChats.first);
    return OcrResult(sample.status, text: sample.text, confidence: sample.confidence);
  }
}
