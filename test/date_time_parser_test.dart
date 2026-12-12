import 'package:chit_reminder/parsing/date_time_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = DateTimeParser();
  // Wednesday 9 December 2026, 10:00.
  final base = DateTime(2026, 12, 9, 10, 0);

  DateTimeParse p(String s, [DateTime? b]) => parser.parse(s, base: b ?? base);

  group('digits', () {
    test('Myanmar digits normalize to ASCII', () {
      expect(normalizeDigits('၀၁၂၃၄၅၆၇၈၉'), '0123456789');
      expect(normalizeDigits('ည ၈ နာရီ'), 'ည 8 နာရီ');
    });
  });

  group('relative days', () {
    test('မနက်ဖြန် ၉ နာရီ is tomorrow, 9, AM/PM needs a choice', () {
      final r = p('မနက်ဖြန် ၉ နာရီ lab ရှိတယ်။');
      expect(r.date, DateTime(2026, 12, 10));
      expect(r.hour, 9);
      expect(r.minute, 0);
      expect(r.needsAmPm, isTrue);
      expect(r.relativeToBase, isTrue);
      expect(r.datePhrase, 'မနက်ဖြန်');
    });

    test('မနက်ဖြန် does not count as the morning period', () {
      final r = p('မနက်ဖြန် ည ၈ နာရီ meeting');
      expect(r.hour, 20);
      expect(r.needsAmPm, isFalse);
    });

    test('tomorrow morning 9 is AM', () {
      final r = p('Tomorrow morning at 9 we meet');
      expect(r.date, DateTime(2026, 12, 10));
      expect(r.hour, 9);
      expect(r.needsAmPm, isFalse);
    });

    test('သဘက်ခါ is the day after tomorrow', () {
      expect(p('သဘက်ခါ ပြန်ပေးရမယ်').date, DateTime(2026, 12, 11));
    });

    test('tonight 8 is 20:00 today', () {
      final r = p('tonight 8 call');
      expect(r.date, DateTime(2026, 12, 9));
      expect(r.hour, 20);
    });

    test('a bare time means the base day', () {
      final r = p('5 PM report တင်');
      expect(r.date, DateTime(2026, 12, 9));
      expect(r.hour, 17);
      expect(r.relativeToBase, isTrue);
    });
  });

  group('weekdays', () {
    test('Friday 5 PM is this Friday at 17:00', () {
      final r = p('Report ကို Friday 5 PM နောက်ဆုံးတင်ရမယ်။');
      expect(r.date, DateTime(2026, 12, 11));
      expect(r.hour, 17);
      expect(r.needsAmPm, isFalse);
      expect(r.datePhrase, 'Friday');
      expect(r.timePhrase, '5 PM');
    });

    test('Myanmar weekday သောကြာနေ့', () {
      expect(p('သောကြာနေ့ quiz ရှိတယ်').date, DateTime(2026, 12, 11));
    });

    test('Friday with no time has no time', () {
      final r = p('Submit by Friday');
      expect(r.date, DateTime(2026, 12, 11));
      expect(r.hasTime, isFalse);
    });

    test('next Monday is in the following week', () {
      expect(p('next Monday class').date, DateTime(2026, 12, 14));
      expect(p('next Friday class').date, DateTime(2026, 12, 18));
    });

    test('same weekday as base means the base day', () {
      expect(p('Wednesday 3pm').date, DateTime(2026, 12, 9));
    });

    test('lowercase sat/sun inside words are not weekdays', () {
      expect(p('I sat down').hasDate, isFalse);
    });
  });

  group('times', () {
    test('ည ၈ နာရီ is 20:00', () {
      final r = p('ည ၈ နာရီ zoom');
      expect(r.hour, 20);
      expect(r.needsAmPm, isFalse);
    });

    test('မနက် ၇ နာရီခွဲ is 07:30', () {
      final r = p('မနက် ၇ နာရီခွဲ bus');
      expect(r.hour, 7);
      expect(r.minute, 30);
    });

    test('ညနေ ၄:၃၀ is 16:30', () {
      final r = p('ညနေ ၄:၃၀ မှာ');
      expect(r.hour, 16);
      expect(r.minute, 30);
    });

    test('Myanmar digits with AM/PM', () {
      final r = p('၅ PM');
      expect(r.hour, 17);
    });

    test('24-hour time is not ambiguous', () {
      final r = p('Meeting 17:00');
      expect(r.hour, 17);
      expect(r.needsAmPm, isFalse);
    });

    test('12 PM is noon and 12 AM is midnight', () {
      expect(p('12 PM lunch').hour, 12);
      expect(p('12 AM deploy').hour, 0);
    });

    test('5:30pm and 9.30am', () {
      expect(p('5:30pm').hour, 17);
      expect(p('5:30pm').minute, 30);
      expect(p('9.30am').hour, 9);
    });

    test('several times are flagged', () {
      final r = p('Lab 9 AM and report 5 PM');
      expect(r.multipleTimes, isTrue);
      expect(r.hour, 9);
    });
  });

  group('numeric dates', () {
    test('03/04 offers 3 April and 4 March', () {
      final r = p('03/04 exam');
      expect(r.date, isNull);
      expect(r.dateOptions, [DateTime(2027, 4, 3), DateTime(2027, 3, 4)]);
    });

    test('25/12 is unambiguous', () {
      final r = p('25/12 party');
      expect(r.date, DateTime(2026, 12, 25));
      expect(r.dateOptions, isEmpty);
    });

    test('Myanmar digits ၂၀.၁၂.၂၀၂၆ with a year', () {
      final r = p('၂၀.၁၂.၂၀၂၆ ည ၁၁:၅၉');
      expect(r.date, DateTime(2026, 12, 20));
      expect(r.hour, 23);
      expect(r.minute, 59);
    });

    test('ISO date', () {
      expect(p('due 2027-01-05').date, DateTime(2027, 1, 5));
    });

    test('a date with a past year is flagged past', () {
      final r = p('1/2/2025 meeting');
      expect(r.isPast, isTrue);
    });

    test('same day and month is not ambiguous', () {
      final r = p('04/04');
      expect(r.date, DateTime(2027, 4, 4));
    });
  });

  group('month names', () {
    test('English', () {
      expect(p('15 Dec').date, DateTime(2026, 12, 15));
      expect(p('Jan 5th').date, DateTime(2027, 1, 5));
      expect(p('December 20, 2026 5pm').hour, 17);
    });

    test('Myanmar month and day', () {
      expect(p('ဒီဇင်ဘာ ၁၅ ရက် ပွဲ').date, DateTime(2026, 12, 15));
      expect(p('၁၅ ရက်နေ့ fees ပေးရမယ်').date, DateTime(2026, 12, 15));
    });

    test('a past day of month rolls to next month', () {
      expect(p('၅ ရက်နေ့').date, DateTime(2027, 1, 5));
    });
  });

  group('past and empty', () {
    test('today at a time already passed is past', () {
      expect(p('today 8 AM').isPast, isTrue);
    });

    test('no date or time', () {
      final r = p('Report တင်ဖို့ မမေ့နဲ့');
      expect(r.isEmpty, isTrue);
    });
  });

  group('Chinese', () {
    test('明天上午9点', () {
      final r = p('明天上午9点实验课');
      expect(r.date, DateTime(2026, 12, 10));
      expect(r.hour, 9);
      expect(r.needsAmPm, isFalse);
    });

    test('周五下午5点 with Chinese numerals', () {
      final r = p('报告周五下午五点前提交');
      expect(r.date, DateTime(2026, 12, 11));
      expect(r.hour, 17);
    });

    test('晚上八点半', () {
      final r = p('今晚八点半开会');
      expect(r.date, DateTime(2026, 12, 9));
      expect(r.hour, 20);
      expect(r.minute, 30);
    });

    test('后天 and 下周一', () {
      expect(p('后天交作业').date, DateTime(2026, 12, 11));
      expect(p('下周一考试').date, DateTime(2026, 12, 14));
      expect(p('星期天聚餐').date, DateTime(2026, 12, 13));
    });

    test('12月20日 and 15号', () {
      expect(p('12月20日截止').date, DateTime(2026, 12, 20));
      expect(p('十五号交学费').date, DateTime(2026, 12, 15));
    });

    test('3点 with no period asks AM/PM', () {
      expect(p('明天3点').needsAmPm, isTrue);
    });
  });
}
