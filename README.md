# Chit · Chat → Reminder

**Turn chat messages and screenshots into reminders, in Myanmar, English and Chinese.**

Deadlines get lost in group chats. Share a message or a screenshot to Chit and it finds the task, the date and the time, asks only when something is unclear, and reminds you on time. Built with Flutter for Android and iOS.

<p>
  <img src="docs/screenshots/en_02_today_items.webp" width="200" alt="Today screen with progress ring, streak and an overdue check-in card">
  <img src="docs/screenshots/en_08_review_two_tasks.webp" width="200" alt="Review screen with two tasks found in a chat message">
  <img src="docs/screenshots/en_22_ask_chit.webp" width="200" alt="Ask Chit answering what is on today and what to bring">
  <img src="docs/screenshots/en_29_buddy_group.webp" width="200" alt="Study buddy group with progress bars, streaks and cheers">
</p>
<p>
  <img src="docs/screenshots/my_02_today_items.webp" width="200" alt="Today screen in Myanmar">
  <img src="docs/screenshots/my_09_review_unclear_date.webp" width="200" alt="Review asking which date 03/04 means, in Myanmar">
  <img src="docs/screenshots/zh_02_today_items.webp" width="200" alt="Today screen in Chinese">
  <img src="docs/screenshots/zh_22_ask_chit.webp" width="200" alt="Ask Chit in Chinese">
</p>

## Features

| | |
| --- | --- |
| **Chat in, reminders out** | Add from a screenshot, pasted text, or a chat app's Share button. One message can hold several tasks. |
| **Asks before it guesses** | "03/04" (3 April or 4 March?), "၉ နာရီ" (morning or night?), past dates and relative words like "tomorrow" are confirmed against the day the message was sent. |
| **Three languages** | Full UI and date understanding in English, Myanmar (မနက်ဖြန် ည ၈ နာရီ, Myanmar digits) and Simplified Chinese (下周五下午5点, 十五号). |
| **A warm assistant** | Morning brief, prep nudges before big deadlines, "Still on for this?" check-ins, streaks, cheers and a weekly recap. |
| **Ask Chit** | "What's due Friday?", "ဘာယူသွားရမလဲ", "报告什么时候交" by text or voice, answered from your reminders. |
| **Study buddy** | Small invite-code groups: see each other's done/left counts and streaks, send cheers, send a reminder straight to a friend. Names and counts only, never reminder titles. |
| **Reliable alerts** | Each reminder keeps its own time zone, snooze moves only the alert, alerts survive reboots, Done and Snooze work from the lock screen. |
| **Everyday extras** | Repeating reminders, share as a normal chat message, add to calendar, home-screen widget. |

See the [interactive UI preview](https://claude.ai/artifact/9UC9EYQCcykU1sETapEEtF) for every screen in all three languages, and the [case study](https://claude.ai/artifact/WAweZVTjvXSxCZQLLmFruz) for the problem, design decisions and trade-offs.

## Tech stack

| Area | Choice |
| --- | --- |
| App | Flutter 3.50 / Dart 3.14, Material 3 (`material_ui`), one codebase for Android and iOS |
| State and storage | `ChangeNotifier` + `InheritedNotifier`; one JSON file written atomically on the phone, no account needed |
| Notifications | `flutter_local_notifications` with exact alarms, action buttons, boot rescheduling, per-reminder IANA time zones (`timezone`) |
| Date understanding | Hand-written rule-based parser for Myanmar, English and Chinese (relative days, weekdays, numerals, AM/PM periods), 38 tests |
| Text reading | Google ML Kit on the phone for English and Chinese; Gemini via Firebase AI Logic for Myanmar, opt-in |
| Study buddy | Firebase Authentication (Google, phone) + Cloud Firestore with security rules that limit what buddies can read and write |
| Platform features | Share-in (`receive_sharing_intent`), home-screen widgets (`home_widget` + Kotlin and SwiftUI), calendar (`add_2_calendar`), voice (`speech_to_text`) |
| Quality | 91 unit and widget tests, `flutter analyze` clean, 96 screenshots rendered from golden tests in three languages |

## How it is built

```
lib/
  parsing/       date_time_parser.dart   Myanmar / English / Chinese dates and times
  extraction/    task_extractor.dart     sentences → suggested tasks
                 ocr.dart                ML Kit on the phone, Gemini fallback
  services/      notification_service, reminder_time, insights (brief, streak, recap),
                 assistant (Ask Chit), buddy_service + firebase_buddy_service, share_codec
  screens/       Today, Add, Preview, Review, Upcoming, Detail, Edit, Settings,
                 Ask, Recap, Import, Study buddy
  l10n/          en.dart, my.dart, zh.dart (≈ 330 strings each)
firestore.rules  who may read and write what
```

Every outside service sits behind an interface (`TextRecognizer`, `Assistant`, `BuddyService`, `Notifier`) with an in-memory version for tests, so the whole app runs and is tested without network access.

## Run it

```bash
flutter pub get
```

```bash
flutter test
```

```bash
flutter run
```

The app runs without any setup; Study buddy and cloud reading switch on once a Firebase project is connected. Setup, Firebase, release signing and iOS steps are in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md). Privacy policy: [docs/privacy.html](docs/privacy.html).
