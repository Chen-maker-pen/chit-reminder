# Chit · Chat → Reminder

Turn a chat screenshot or a copied message into reminders. Built with Flutter for Android first, then iOS, from one codebase. v1 needs no account: everything stays on the phone.

## Run it

Run these one at a time in the project folder:

```bash
flutter pub get
```

```bash
flutter test
```

```bash
flutter run
```

`flutter test` runs the parser, extraction, reminder-rule and section-7 scenario tests. `flutter run` starts the app on a connected Android phone or emulator; for iOS, open `ios/Runner.xcworkspace` in Xcode once to set signing.

Requires Flutter 3.50 or newer (Dart 3.14). Material comes from the `material_ui` package. Android needs compileSdk 37 and core library desugaring; both are already set in `android/app/build.gradle.kts`.

## What v1 does

| Area | Where |
| --- | --- |
| Today · Upcoming · Settings bottom nav, Add on Today and Upcoming | `lib/main.dart`, `lib/screens/` |
| 1 Today: overdue + today, Done with undo, first-use empty, notifications-off banner | `today_screen.dart` |
| 2 Add: Choose Screenshot, Paste Text, Write Manually, photo-access-denied state | `add_screen.dart` |
| 3 Screenshot preview: crop, reading, blurry, read failed (→ paste / manual) | `preview_screen.dart` |
| 4 Review & Save: original next to suggestions, pick which to save, message-sent day, 03/04 choice, AM/PM choice, past-date block, several-times warning, duplicate (save new / update old), saved state | `review_screen.dart`, `widgets/reminder_form.dart` |
| 5 Upcoming: by day, No date, Completed, search title + note | `upcoming_screen.dart` |
| 6 Detail: deadline, alert, snooze, done/reopen, edit/reschedule, delete, original source, remove screenshot, saved-zone vs current-zone time | `detail_screen.dart`, `edit_screen.dart` |
| 7 Settings: permission on/off, preview (title or "Reminder due"), default alert, language, screenshot retention, delete screenshots with confirmation | `settings_screen.dart` |
| Lock-screen notification with Snooze 10 min and Done; tap opens Detail | `services/notification_service.dart`, `main.dart` |

### Date and notification rules (section 3)

* `lib/parsing/date_time_parser.dart` is a rule-based Myanmar/English parser: မနက်ဖြန်, သဘက်ခါ, ဒီည, weekdays in both languages (next Friday too), ည/မနက်/ညနေ periods, ၉ နာရီခွဲ, 5 PM, 17:00, Myanmar digits, 20.12.2026, 03/04 (both readings offered), English and Myanmar month names, ၁၅ ရက်နေ့.
* Relative dates are worked out from the day the message was sent; Review asks for that day (Today / Yesterday / pick) whenever the text has a relative date.
* Due time and alert time are separate. Alerts: at time, 15 min, 1 hour, 1 day before, or custom (also for "No date" tasks).
* Nothing is scheduled before Save. Edit, Done and Delete cancel the pending alert; an edit schedules exactly one new one. Snooze moves only the alert.
* Each reminder stores its IANA time zone. Alerts are scheduled as absolute instants, so changing the phone's zone does not move them; Detail shows both the saved-zone time and the phone's current time when they differ.
* Saved and alert-scheduled are separate states in the UI ("Saved · Notifications off, no alert will show").
* Android reschedules alerts after reboot through the plugin's boot receiver; data is one JSON file written atomically in the app documents folder.

### Text reading (OCR)

OCR is behind `TextRecognizer` (`lib/extraction/text_recognizer.dart`). The provider (on-device vs cloud) is still open pending Myanmar accuracy tests, so v1 ships `SampleTextRecognizer`: the preview screen lets testers pick which sample text a picture returns, and Add has sample chats for the test scenarios. A cloud provider should set `uploadsImage = true` so the app explains the upload first. Task extraction is behind `TaskExtractor` (`RuleBasedTaskExtractor` today).

## Still to test on real phones

* Notifications on Android 13+ (POST_NOTIFICATIONS prompt), Android 14+ exact alarms, after reboot, and Snooze/Done from the lock screen with the app closed.
* The same on iOS (permission prompt, actions, background action handler).
* Myanmar text rendering on older Android fonts; Zawgyi-encoded text is not handled yet.
