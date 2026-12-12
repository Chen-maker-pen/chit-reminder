import 'package:chit_reminder/extraction/task_extractor.dart';
import 'package:chit_reminder/extraction/text_recognizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const extractor = RuleBasedTaskExtractor();
  // Wednesday 9 December 2026.
  final base = DateTime(2026, 12, 9, 10);

  String text(String id) => sampleChats.firstWhere((s) => s.id == id).text;

  test('section 1 example: Lab with ID card note, and Report', () {
    final tasks = extractor.extract(text('two'), base: base);
    expect(tasks, hasLength(2));

    expect(tasks[0].title, 'Lab တက်ရန်');
    expect(tasks[0].note, contains('ID card ယူခဲ့ပါ'));
    expect(tasks[0].parse.date, DateTime(2026, 12, 10));
    expect(tasks[0].parse.hour, 9);
    expect(tasks[0].parse.needsAmPm, isTrue);
    expect(tasks[0].parse.relativeToBase, isTrue);

    expect(tasks[1].title, 'Report တင်ရန်');
    expect(tasks[1].parse.date, DateTime(2026, 12, 11));
    expect(tasks[1].parse.hour, 17);
    expect(tasks[1].parse.needsAmPm, isFalse);
  });

  test('clear sample has an absolute date and time', () {
    final tasks = extractor.extract(text('clear'), base: base);
    expect(tasks, hasLength(1));
    expect(tasks[0].title, 'Assignment 2 တင်ရန်');
    expect(tasks[0].parse.date, DateTime(2026, 12, 20));
    expect(tasks[0].parse.hour, 23);
    expect(tasks[0].parse.minute, 59);
    expect(tasks[0].parse.relativeToBase, isFalse);
    expect(tasks[0].note, contains('PDF'));
  });

  test('unclear sample offers two dates', () {
    final tasks = extractor.extract(text('unclear'), base: base);
    expect(tasks, hasLength(1));
    expect(tasks[0].parse.dateOptions, hasLength(2));
    expect(tasks[0].title, contains('Midterm presentation'));
  });

  test('English shift sample: location, several times, note', () {
    final tasks = extractor.extract(text('shift'), base: base);
    expect(tasks, hasLength(1));
    expect(tasks[0].location, 'Block B2');
    expect(tasks[0].parse.date, DateTime(2026, 12, 12));
    expect(tasks[0].parse.hour, 14);
    expect(tasks[0].parse.multipleTimes, isTrue);
    expect(tasks[0].note, contains('uniform'));
    expect(tasks[0].title.toLowerCase(), contains('shift'));
  });

  test('no-date task', () {
    final tasks = extractor.extract('Report တင်ဖို့ မမေ့နဲ့', base: base);
    expect(tasks, hasLength(1));
    expect(tasks[0].parse.hasDate, isFalse);
    expect(tasks[0].title, 'Report တင်ရန်');
  });

  test('chat noise lines are ignored', () {
    final tasks = extractor.extract('Ko Aung\n9:41 PM\nကျောင်းလခ ၁၅ ရက်နေ့ ပေးရမယ်\nSeen', base: base);
    expect(tasks.map((t) => t.sentence), isNot(contains('9:41 PM')));
    final fee = tasks.firstWhere((t) => t.parse.hasDate);
    expect(fee.parse.date, DateTime(2026, 12, 15));
    expect(fee.title, contains('ကျောင်းလခ'));
  });

  test('sentence splitting keeps dotted dates', () {
    expect(RuleBasedTaskExtractor.splitSentences('Due 20.12.2026. Bring laptop.'),
        ['Due 20.12.2026', 'Bring laptop']);
  });

  test('Chinese message with two tasks', () {
    final tasks = extractor.extract('明天上午9点实验课，记得带学生证。报告周五下午5点前提交。', base: base);
    expect(tasks, hasLength(2));
    expect(tasks[0].parse.hour, 9);
    expect(tasks[1].parse.date, DateTime(2026, 12, 11));
    expect(tasks[1].parse.hour, 17);
    expect(tasks[1].title, contains('报告'));
  });
}
