import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart' hide DayPeriod;

import '../models/models.dart';
import '../parsing/date_time_parser.dart';
import '../services/notification_service.dart';

/// UI text in English and Myanmar. `S.of(context)('key')` returns the text.
class S {
  S(this.myanmar);
  final bool myanmar;

  static S of(BuildContext context) =>
      S(Localizations.localeOf(context).languageCode == 'my');

  static bool resolveMyanmar(AppLanguage lang) => switch (lang) {
        AppLanguage.myanmar => true,
        AppLanguage.english => false,
        AppLanguage.system => PlatformDispatcher.instance.locale.languageCode == 'my',
      };

  String call(String key, [Map<String, Object?> args = const {}]) {
    var t = (myanmar ? _my[key] : null) ?? _en[key] ?? key;
    if (myanmar) t = toMyanmarDigits(t);
    // Numbers become Myanmar digits; user text (titles) is left as typed.
    args.forEach((k, v) => t = t.replaceAll('{$k}', myanmar && v is num ? toMyanmarDigits('$v') : '$v'));
    return t;
  }

  String get locale => myanmar ? 'my' : 'en';

  // ------------------------------------------------------------ formatting

  static String toMyanmarDigits(String s) => s.replaceAllMapped(
      RegExp(r'\d'), (m) => String.fromCharCode(0x1040 + int.parse(m.group(0)!)));

  /// Fri, 11 Dec 2026 / သောကြာ၊ ၁၁ ဒီဇင်ဘာ ၂၀၂၆
  String date(DateTime d, {bool withYear = true}) {
    if (myanmar) {
      final s = '${_mmWeekdays[d.weekday - 1]}၊ ${d.day} ${_mmMonths[d.month - 1]}${withYear ? ' ${d.year}' : ''}';
      return toMyanmarDigits(s);
    }
    // Hand-formatted so it also works in the background isolate, where
    // intl's locale data is not loaded.
    return '${_enWeekdays[d.weekday - 1]}, ${d.day} ${_enMonths[d.month - 1]}${withYear ? ' ${d.year}' : ''}';
  }

  String time(int hour, int minute) {
    final mm = minute.toString().padLeft(2, '0');
    if (myanmar) {
      final period = hour < 12
          ? 'မနက်'
          : hour < 16
              ? 'နေ့လည်'
              : hour < 19
                  ? 'ညနေ'
                  : 'ည';
      final h = hour % 12 == 0 ? 12 : hour % 12;
      return toMyanmarDigits('$period $h:$mm');
    }
    final h = hour % 12 == 0 ? 12 : hour % 12;
    return '$h:$mm ${hour < 12 ? 'AM' : 'PM'}';
  }

  String dateTime(DateTime d) => '${date(d)} · ${time(d.hour, d.minute)}';

  String localDue(LocalDateTime? due) {
    if (due == null) return call('noDate');
    final day = date(due.dateOnly);
    return due.hasTime ? '$day · ${time(due.hour!, due.minute ?? 0)}' : day;
  }

  String period(DayPeriod p) => call(p == DayPeriod.am ? 'am' : 'pm');

  String alertMode(AlertMode m) => call('alert_${m.name}');

  static const _enWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _enMonths = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _mmWeekdays = ['တနင်္လာ', 'အင်္ဂါ', 'ဗုဒ္ဓဟူး', 'ကြာသပတေး', 'သောကြာ', 'စနေ', 'တနင်္ဂနွေ'];
  static const _mmMonths = [
    'ဇန်နဝါရီ', 'ဖေဖော်ဝါရီ', 'မတ်', 'ဧပြီ', 'မေ', 'ဇွန်', 'ဇူလိုင်', 'ဩဂုတ်',
    'စက်တင်ဘာ', 'အောက်တိုဘာ', 'နိုဝင်ဘာ', 'ဒီဇင်ဘာ',
  ];

  /// Notification text, honouring the "show title" privacy preference.
  static NotificationContent notificationContent(Reminder r, Preferences p) {
    final s = S(resolveMyanmar(p.language));
    final showTitle = p.preview == NotificationPreview.showTitle;
    String body;
    if (!showTitle) {
      body = s('notifGenericBody');
    } else if (r.due != null) {
      body = s('notifDue', {'when': s.localDue(r.due)});
    } else {
      body = r.note.isEmpty ? s('notifTapToOpen') : r.note.split('\n').first;
    }
    return NotificationContent(
      title: showTitle ? r.title : s('notifGenericTitle'),
      body: body,
      snoozeLabel: s('snooze10'),
      doneLabel: s('done'),
    );
  }

  static const _en = <String, String>{
    'appName': 'Chit',
    'today': 'Today',
    'upcoming': 'Upcoming',
    'settings': 'Settings',
    'add': 'Add',
    'overdue': 'Overdue',
    'noDate': 'No date',
    'completed': 'Completed',
    'done': 'Done',
    'undo': 'Undo',
    'cancel': 'Cancel',
    'delete': 'Delete',
    'save': 'Save',
    'edit': 'Edit',
    'continue': 'Continue',
    'am': 'AM (morning)',
    'pm': 'PM (evening)',
    'markedDone': 'Marked done',
    'reopened': 'Reopened',
    // Today
    'firstUseTitle': 'Turn chat messages into reminders',
    'firstUseBody': 'Add a chat screenshot or paste a message. Chit suggests the task and time, you check it, and it reminds you.',
    'addFirst': 'Add your first reminder',
    'nothingToday': 'Nothing due today',
    'nothingTodayBody': '{n} upcoming. Tap Add to save something new.',
    'notifOffTitle': 'Notifications are off',
    'notifOffBody': 'Reminders are saved, but alerts won\'t show until you allow notifications.',
    'turnOn': 'Turn on',
    'openSettings': 'Open Settings',
    'doneToday': 'Done today ({n})',
    // Add
    'addTitle': 'Add reminder',
    'chooseScreenshot': 'Choose screenshot',
    'chooseScreenshotBody': 'Pick a chat screenshot from your gallery',
    'pasteText': 'Paste text',
    'pasteTextBody': 'Paste a message copied from chat (Myanmar, English or both)',
    'writeManually': 'Write manually',
    'writeManuallyBody': 'Type a short reminder yourself',
    'pasteHint': 'Paste the message here',
    'pasteFromClipboard': 'Paste from clipboard',
    'clipboardEmpty': 'Clipboard has no text',
    'findTasks': 'Find tasks',
    'photoDenied': 'Chit can\'t open your photos',
    'photoDeniedBody': 'Allow photo access in Settings, or paste the text instead.',
    'sampleChats': 'Try a sample chat (prototype)',
    // Preview
    'previewTitle': 'Screenshot',
    'crop': 'Crop',
    'cropHint': 'Drag the corners to keep only the chat bubbles you need',
    'useCrop': 'Use this crop',
    'readText': 'Read text',
    'reading': 'Reading text…',
    'blurryTitle': 'This picture looks blurry',
    'blurryBody': 'Some words may be read wrong. You can check everything on the next screen.',
    'readAnyway': 'Continue anyway',
    'chooseAnother': 'Choose another picture',
    'readFailedTitle': 'Couldn\'t read this picture',
    'readFailedBody': 'Try a clearer screenshot, paste the text, or write the reminder yourself.',
    'ocrPrototype': 'Prototype OCR result',
    'ocrPrototypeBody': 'Text reading isn\'t connected yet. Pick which sample text this picture should give.',
    'noTextFound': 'No text found',
    // Review
    'reviewTitle': 'Review',
    'original': 'Original message',
    'showOriginal': 'Show original',
    'hideOriginal': 'Hide original',
    'sentWhen': 'When was this message sent?',
    'sentWhenBody': '"{phrase}" depends on the day it was sent. A screenshot from yesterday changes the date.',
    'sentToday': 'Today',
    'sentYesterday': 'Yesterday',
    'pickDate': 'Pick date',
    'sentOn': 'Sent {date}',
    'tasksFound': '{n} reminders suggested. Choose the ones to save.',
    'oneTaskFound': '1 reminder suggested.',
    'noTasksFound': 'No tasks found. Add one yourself.',
    'addAnother': 'Add another reminder',
    'fromText': 'From: "{text}"',
    'title': 'Title',
    'date': 'Date',
    'time': 'Time',
    'chooseDate': 'Choose date',
    'chooseTime': 'Choose time',
    'clear': 'Clear',
    'note': 'Note',
    'location': 'Location (optional)',
    'alert': 'Remind me',
    'alert_none': 'No alert',
    'alert_atTime': 'At time',
    'alert_min15': '15 min before',
    'alert_hour1': '1 hour before',
    'alert_day1': '1 day before',
    'alert_custom': 'Custom…',
    'customAlertAt': 'Alert at {when}',
    'whichDate': '"{phrase}" can mean two dates. Which one?',
    'morningOrNight': '"{phrase}": morning or evening?',
    'pastWarning': 'This date has already passed. Change the date or time.',
    'multipleTimes': 'This message has more than one date or time. Check that this one belongs to this task.',
    'needsTimeForAlert': 'Choose a time to get an alert.',
    'noDateInfo': 'No date yet. It will be saved under "No date".',
    'duplicateTitle': 'You already have a similar reminder',
    'saveAsNew': 'Save as new',
    'updateExisting': 'Update the old one',
    'saveN': 'Save {n}',
    'saveOne': 'Save',
    'fixFirst': 'Answer the questions above to save',
    'savedTitle': 'Saved',
    'savedN': '{n} reminders saved',
    'savedOne': 'Reminder saved',
    'backToToday': 'Back to Today',
    'tzLabel': '{name} ({offset})',
    // Alert states
    'st_scheduled': 'Alert set · {when}',
    'st_notificationsOff': 'Saved · Notifications off, no alert will show',
    'st_noAlert': 'No alert',
    'st_needsTime': 'Choose a time to get an alert',
    'st_passed': 'Alert time passed',
    'st_done': 'Completed',
    // Upcoming
    'search': 'Search title or note',
    'noUpcoming': 'Nothing coming up',
    'noUpcomingBody': 'Reminders with a later date show here.',
    'noNoDate': 'No undated tasks',
    'noCompleted': 'Nothing completed yet',
    'noResults': 'No reminders match "{q}"',
    'tomorrow': 'Tomorrow',
    // Detail
    'detailTitle': 'Reminder',
    'deadline': 'Deadline',
    'alertTime': 'Alert',
    'snoozedUntil': 'Snoozed until {when}. The deadline stays the same.',
    'status_upcoming': 'Upcoming',
    'status_today': 'Today',
    'status_overdue': 'Overdue',
    'status_noDate': 'No date',
    'status_completed': 'Completed',
    'markDone': 'Mark done',
    'reopen': 'Reopen',
    'snooze': 'Snooze',
    'snooze10': 'Snooze 10 min',
    'snooze1h': '1 hour',
    'snoozeTomorrow': 'Tomorrow 9 AM',
    'snoozedTo': 'Alert moved to {when}',
    'deleteConfirm': 'Delete this reminder?',
    'deleteConfirmBody': 'Its alert will be cancelled.',
    'removeOriginal': 'Remove original screenshot',
    'removeOriginalConfirm': 'Remove the original screenshot?',
    'removeOriginalBody': 'The reminder and its text stay. The picture is deleted from this phone.',
    'sourceRemoved': 'Original screenshot removed',
    'savedIn': 'Saved in {zone}: {when}',
    'yourTime': 'Your time now ({zone}): {when}',
    'pastedText': 'Pasted text',
    'manualEntry': 'Written by you',
    // Edit / manual
    'newReminder': 'New reminder',
    'editReminder': 'Edit reminder',
    'titleRequired': 'Add a title',
    // Settings
    'notifications': 'Notifications',
    'notifOn': 'On. Alerts will show.',
    'notifOffShort': 'Off. Reminders save, but no alerts show.',
    'allow': 'Allow',
    'testNotification': 'Send a test notification',
    'testSent': 'Test notification sent',
    'preview': 'Notification preview',
    'previewTitleOpt': 'Show reminder title',
    'previewGenericOpt': 'Show only "Reminder due"',
    'defaultAlert': 'Default alert time',
    'language': 'Language',
    'lang_system': 'Phone setting',
    'lang_english': 'English',
    'lang_myanmar': 'မြန်မာ',
    'retention': 'Original screenshots',
    'ret_keep': 'Keep until I delete them',
    'ret_deleteWhenDone': 'Delete when all its reminders are done',
    'ret_textOnly': 'Don\'t keep pictures (keep text only)',
    'deleteImages': 'Delete stored screenshots ({n})',
    'deleteImagesConfirm': 'Delete {n} stored screenshots?',
    'deleteImagesBody': 'Your reminders and their text stay. This can\'t be undone.',
    'imagesDeleted': 'Screenshots deleted',
    'about': 'About',
    'ocrProvider': 'Text reading: {name}',
    'privacyNote': 'Everything stays on this phone. No account needed.',
    // Notifications
    'notifDue': 'Due {when}',
    'notifTapToOpen': 'Tap to open',
    'notifGenericTitle': 'Reminder due',
    'notifGenericBody': 'Open Chit to see it',
  };

  static const _my = <String, String>{
    'today': 'ဒီနေ့',
    'upcoming': 'လာမယ့်',
    'settings': 'ဆက်တင်',
    'add': 'ထည့်မယ်',
    'overdue': 'ရက်ကျော်',
    'noDate': 'ရက်မသတ်မှတ်ရသေး',
    'completed': 'ပြီးပြီ',
    'done': 'ပြီးပြီ',
    'undo': 'ပြန်ဖျက်',
    'cancel': 'မလုပ်တော့ဘူး',
    'delete': 'ဖျက်မယ်',
    'save': 'သိမ်းမယ်',
    'edit': 'ပြင်မယ်',
    'continue': 'ဆက်လုပ်မယ်',
    'am': 'မနက် (AM)',
    'pm': 'ညနေ/ည (PM)',
    'markedDone': 'ပြီးပြီလို့ မှတ်ပြီး',
    'reopened': 'ပြန်ဖွင့်ပြီး',
    'firstUseTitle': 'Chat စာတွေကို သတိပေးချက် ပြောင်းလိုက်ပါ',
    'firstUseBody': 'Chat screenshot ထည့် ဒါမှမဟုတ် စာ paste လုပ်ပါ။ Chit က လုပ်စရာနဲ့ အချိန်ကို အကြံပြုမယ်၊ သင်စစ်ပြီးရင် အချိန်မီ သတိပေးမယ်။',
    'addFirst': 'ပထမဆုံး reminder ထည့်မယ်',
    'nothingToday': 'ဒီနေ့ လုပ်စရာ မရှိပါ',
    'nothingTodayBody': 'လာမယ့် {n} ခု ရှိတယ်။ အသစ်ထည့်ဖို့ ထည့်မယ် ကိုနှိပ်ပါ။',
    'notifOffTitle': 'Notification ပိတ်ထားတယ်',
    'notifOffBody': 'Reminder တွေ သိမ်းထားပြီးပါပြီ၊ ဒါပေမဲ့ notification ခွင့်မပြုမချင်း သတိပေးချက် မတက်ပါ။',
    'turnOn': 'ဖွင့်မယ်',
    'openSettings': 'Settings ဖွင့်မယ်',
    'doneToday': 'ဒီနေ့ ပြီးတာ ({n})',
    'addTitle': 'Reminder ထည့်မယ်',
    'chooseScreenshot': 'Screenshot ရွေးမယ်',
    'chooseScreenshotBody': 'Gallery ထဲက chat screenshot ကို ရွေးပါ',
    'pasteText': 'စာ Paste လုပ်မယ်',
    'pasteTextBody': 'Chat က copy ထားတဲ့စာ (မြန်မာ၊ English ဒါမှမဟုတ် ရော) ကို paste လုပ်ပါ',
    'writeManually': 'ကိုယ်တိုင်ရေးမယ်',
    'writeManuallyBody': 'Reminder တိုတိုကို ကိုယ်တိုင် ရိုက်ထည့်ပါ',
    'pasteHint': 'စာကို ဒီမှာ paste လုပ်ပါ',
    'pasteFromClipboard': 'Clipboard က paste လုပ်မယ်',
    'clipboardEmpty': 'Clipboard ထဲမှာ စာမရှိပါ',
    'findTasks': 'လုပ်စရာ ရှာမယ်',
    'photoDenied': 'Chit က ဓာတ်ပုံတွေကို မဖွင့်နိုင်ပါ',
    'photoDeniedBody': 'Settings မှာ ဓာတ်ပုံခွင့်ပြုပါ၊ ဒါမှမဟုတ် စာကို paste လုပ်ပါ။',
    'sampleChats': 'နမူနာ chat နဲ့ စမ်းမယ် (prototype)',
    'previewTitle': 'Screenshot',
    'crop': 'Crop',
    'cropHint': 'လိုတဲ့ chat bubble တွေပဲ ကျန်အောင် ထောင့်တွေကို ဆွဲပါ',
    'useCrop': 'ဒီအတိုင်း ယူမယ်',
    'readText': 'စာဖတ်မယ်',
    'reading': 'စာဖတ်နေတယ်…',
    'blurryTitle': 'ပုံက ဝါးနေပုံရတယ်',
    'blurryBody': 'စကားလုံးတချို့ မှားဖတ်နိုင်တယ်။ နောက် screen မှာ အကုန်ပြန်စစ်လို့ရတယ်။',
    'readAnyway': 'ဆက်လုပ်မယ်',
    'chooseAnother': 'တခြားပုံ ရွေးမယ်',
    'readFailedTitle': 'ဒီပုံကို ဖတ်မရပါ',
    'readFailedBody': 'ပိုရှင်းတဲ့ screenshot ရွေးပါ၊ စာ paste လုပ်ပါ ဒါမှမဟုတ် ကိုယ်တိုင်ရေးပါ။',
    'ocrPrototype': 'Prototype OCR ရလဒ်',
    'ocrPrototypeBody': 'စာဖတ်စနစ် မချိတ်ရသေးပါ။ ဒီပုံက ဘယ်နမူနာစာ ထွက်ရမလဲ ရွေးပါ။',
    'noTextFound': 'စာ မတွေ့ပါ',
    'reviewTitle': 'စစ်ဆေးမယ်',
    'original': 'မူရင်းစာ',
    'showOriginal': 'မူရင်းစာ ပြမယ်',
    'hideOriginal': 'မူရင်းစာ ဖွက်မယ်',
    'sentWhen': 'ဒီစာကို ဘယ်နေ့က ပို့ခဲ့တာလဲ?',
    'sentWhenBody': '"{phrase}" က စာပို့တဲ့နေ့ပေါ် မူတည်တယ်။ မနေ့က screenshot ဆိုရင် ရက်ပြောင်းသွားမယ်။',
    'sentToday': 'ဒီနေ့',
    'sentYesterday': 'မနေ့က',
    'pickDate': 'ရက်ရွေးမယ်',
    'sentOn': '{date} က ပို့',
    'tasksFound': 'Reminder {n} ခု အကြံပြုထားတယ်။ သိမ်းချင်တာကို ရွေးပါ။',
    'oneTaskFound': 'Reminder ၁ ခု အကြံပြုထားတယ်။',
    'noTasksFound': 'လုပ်စရာ မတွေ့ပါ။ ကိုယ်တိုင် ထည့်ပါ။',
    'addAnother': 'Reminder နောက်တစ်ခု ထည့်မယ်',
    'fromText': 'မူရင်း: "{text}"',
    'title': 'ခေါင်းစဉ်',
    'date': 'ရက်',
    'time': 'အချိန်',
    'chooseDate': 'ရက်ရွေးမယ်',
    'chooseTime': 'အချိန်ရွေးမယ်',
    'clear': 'ဖယ်မယ်',
    'note': 'မှတ်စု',
    'location': 'နေရာ (မထည့်လည်းရ)',
    'alert': 'သတိပေးချိန်',
    'alert_none': 'မသတိပေးနဲ့',
    'alert_atTime': 'အချိန်ရောက်မှ',
    'alert_min15': '၁၅ မိနစ် အလို',
    'alert_hour1': '၁ နာရီ အလို',
    'alert_day1': '၁ ရက် အလို',
    'alert_custom': 'ကိုယ်တိုင် ရွေးမယ်…',
    'customAlertAt': '{when} မှာ သတိပေးမယ်',
    'whichDate': '"{phrase}" က ရက်နှစ်မျိုး ဖြစ်နိုင်တယ်။ ဘယ်ရက်လဲ?',
    'morningOrNight': '"{phrase}": မနက်လား ညလား?',
    'pastWarning': 'ဒီရက်က ကျော်သွားပြီ။ ရက် ဒါမှမဟုတ် အချိန်ကို ပြင်ပါ။',
    'multipleTimes': 'ဒီစာမှာ ရက်/အချိန် တစ်ခုထက်ပိုပါတယ်။ ဒီလုပ်စရာနဲ့ ဒီအချိန် ကိုက်လား စစ်ပါ။',
    'needsTimeForAlert': 'သတိပေးချက်ရဖို့ အချိန်ရွေးပါ။',
    'noDateInfo': 'ရက်မသတ်မှတ်ရသေးပါ။ "ရက်မသတ်မှတ်ရသေး" အောက်မှာ သိမ်းမယ်။',
    'duplicateTitle': 'ဆင်တူ reminder ရှိပြီးသား',
    'saveAsNew': 'အသစ်သိမ်းမယ်',
    'updateExisting': 'အဟောင်းကို ပြင်မယ်',
    'saveN': '{n} ခု သိမ်းမယ်',
    'saveOne': 'သိမ်းမယ်',
    'fixFirst': 'သိမ်းဖို့ အပေါ်က မေးခွန်းတွေကို ဖြေပါ',
    'savedTitle': 'သိမ်းပြီး',
    'savedN': 'Reminder {n} ခု သိမ်းပြီးပါပြီ',
    'savedOne': 'Reminder သိမ်းပြီးပါပြီ',
    'backToToday': 'ဒီနေ့ ကို ပြန်သွားမယ်',
    'st_scheduled': 'သတိပေးချက် စီစဉ်ပြီး · {when}',
    'st_notificationsOff': 'သိမ်းပြီး · Notification ပိတ်ထားလို့ သတိပေးချက် မတက်ပါ',
    'st_noAlert': 'သတိပေးချက် မရှိ',
    'st_needsTime': 'သတိပေးချက်ရဖို့ အချိန်ရွေးပါ',
    'st_passed': 'သတိပေးချိန် ကျော်သွားပြီ',
    'st_done': 'ပြီးပြီ',
    'search': 'ခေါင်းစဉ် ဒါမှမဟုတ် မှတ်စုနဲ့ ရှာမယ်',
    'noUpcoming': 'လာမယ့် လုပ်စရာ မရှိပါ',
    'noUpcomingBody': 'နောက်ရက်တွေမှာ လုပ်ရမယ့် reminder တွေ ဒီမှာ ပြမယ်။',
    'noNoDate': 'ရက်မသတ်မှတ်ရသေးတဲ့ လုပ်စရာ မရှိပါ',
    'noCompleted': 'ပြီးထားတာ မရှိသေးပါ',
    'noResults': '"{q}" နဲ့ ကိုက်တဲ့ reminder မရှိပါ',
    'tomorrow': 'မနက်ဖြန်',
    'detailTitle': 'Reminder',
    'deadline': 'လုပ်ရမယ့်အချိန်',
    'alertTime': 'သတိပေးချိန်',
    'snoozedUntil': '{when} အထိ snooze လုပ်ထားတယ်။ မူရင်း deadline မပြောင်းပါ။',
    'status_upcoming': 'လာမယ့်',
    'status_today': 'ဒီနေ့',
    'status_overdue': 'ရက်ကျော်',
    'status_noDate': 'ရက်မသတ်မှတ်ရသေး',
    'status_completed': 'ပြီးပြီ',
    'markDone': 'ပြီးပြီလို့ မှတ်မယ်',
    'reopen': 'ပြန်ဖွင့်မယ်',
    'snooze': 'Snooze',
    'snooze10': '၁၀ မိနစ် Snooze',
    'snooze1h': '၁ နာရီ',
    'snoozeTomorrow': 'မနက်ဖြန် မနက် ၉ နာရီ',
    'snoozedTo': 'သတိပေးချိန်ကို {when} သို့ ရွှေ့ပြီး',
    'deleteConfirm': 'ဒီ reminder ကို ဖျက်မလား?',
    'deleteConfirmBody': 'သူ့သတိပေးချက်ကိုပါ ပယ်ဖျက်မယ်။',
    'removeOriginal': 'မူရင်း screenshot ဖျက်မယ်',
    'removeOriginalConfirm': 'မူရင်း screenshot ကို ဖျက်မလား?',
    'removeOriginalBody': 'Reminder နဲ့ စာသား ကျန်မယ်။ ပုံကိုပဲ ဖုန်းထဲက ဖျက်မယ်။',
    'sourceRemoved': 'မူရင်း screenshot ဖျက်ထားပြီး',
    'savedIn': '{zone} နဲ့ သိမ်းထား: {when}',
    'yourTime': 'လက်ရှိဒေသအချိန် ({zone}): {when}',
    'pastedText': 'Paste လုပ်ထားတဲ့စာ',
    'manualEntry': 'ကိုယ်တိုင်ရေးထား',
    'newReminder': 'Reminder အသစ်',
    'editReminder': 'Reminder ပြင်မယ်',
    'titleRequired': 'ခေါင်းစဉ် ထည့်ပါ',
    'notifications': 'Notification',
    'notifOn': 'ဖွင့်ထားတယ်။ သတိပေးချက် တက်မယ်။',
    'notifOffShort': 'ပိတ်ထားတယ်။ Reminder သိမ်းလို့ရပေမဲ့ သတိပေးချက် မတက်ပါ။',
    'allow': 'ခွင့်ပြုမယ်',
    'testNotification': 'စမ်းသပ် notification ပို့မယ်',
    'testSent': 'စမ်းသပ် notification ပို့ပြီး',
    'preview': 'Notification preview',
    'previewTitleOpt': 'Reminder ခေါင်းစဉ် ပြမယ်',
    'previewGenericOpt': '"Reminder due" လို့ပဲ ပြမယ်',
    'defaultAlert': 'ပုံသေ သတိပေးချိန်',
    'language': 'ဘာသာစကား',
    'lang_system': 'ဖုန်း setting အတိုင်း',
    'retention': 'မူရင်း screenshot များ',
    'ret_keep': 'ကိုယ်တိုင်မဖျက်မချင်း သိမ်းထားမယ်',
    'ret_deleteWhenDone': 'Reminder အားလုံး ပြီးရင် ဖျက်မယ်',
    'ret_textOnly': 'ပုံ မသိမ်းဘူး (စာသားပဲ သိမ်းမယ်)',
    'deleteImages': 'သိမ်းထားတဲ့ screenshot ဖျက်မယ် ({n})',
    'deleteImagesConfirm': 'Screenshot {n} ပုံ ဖျက်မလား?',
    'deleteImagesBody': 'Reminder နဲ့ စာသားတွေ ကျန်မယ်။ ပြန်ယူလို့ မရပါ။',
    'imagesDeleted': 'Screenshot များ ဖျက်ပြီး',
    'about': 'အကြောင်း',
    'ocrProvider': 'စာဖတ်စနစ်: {name}',
    'privacyNote': 'အားလုံး ဒီဖုန်းထဲမှာပဲ ရှိတယ်။ Account မလိုပါ။',
    'notifDue': '{when} နောက်ဆုံး',
    'notifTapToOpen': 'ဖွင့်ဖို့ နှိပ်ပါ',
    'notifGenericTitle': 'Reminder due',
    'notifGenericBody': 'ကြည့်ဖို့ Chit ကို ဖွင့်ပါ',
  };

  static Iterable<String> get englishKeys => _en.keys;
  static Iterable<String> get myanmarKeys => _my.keys;
}
