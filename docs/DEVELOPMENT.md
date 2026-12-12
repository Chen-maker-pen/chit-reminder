# Chit: development guide

Everything needed to build, configure and release the app. The project overview is in the [README](../README.md).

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

## Assistant features (v2)

| Feature | How it works | Where |
| --- | --- | --- |
| Daily brief | A 7:30 notification (time set in Settings) with today's items, what to bring and overdue count. Scheduled 7 days ahead and refreshed on every change and app open. | `app_state.dart` `scheduleAssistant`, `services/insights.dart` |
| Prep reminders | For big tasks (assignment, report, exam, 报告, တင်ရန်…) an 8 PM nudge two days before, one day for close deadlines. Toggle per reminder. | `app_state.dart` `prepTime` |
| Gentle check-ins | At the deadline: "Still on for this?". Overdue items show a card on Today with Done, Reschedule or Drop (with Undo). | `today_screen.dart` `CheckInCard` |
| Streaks, cheers, weekly recap | Each Done is logged. Today shows the streak and progress ring; a cheer snackbar follows Done; Sunday 7 PM recap notification and the Your week screen. | `insights.dart`, `recap_screen.dart` |
| Ask Chit | Type or speak (speech_to_text) questions like "What's due Friday?", "ဘာယူသွားရမလဲ", "报告什么时候交". Rule-based and on the phone today, behind the `Assistant` interface so an AI service can replace it later. | `services/assistant.dart`, `ask_screen.dart` |
| Repeating items | Daily, weekdays, weekly, monthly. Done keeps a history copy and moves the reminder to its next date. Editing the date asks "only this one" or "all future". | `models.dart` `Repeat`, `app_state.dart` `markDone` |
| Share with a friend | Detail > Share sends a readable message with a `chit:` code. Pasting or sharing that message into Chit opens an import screen. No account needed. | `services/share_codec.dart`, `import_screen.dart` |
| Share-in from chat apps | Share text or a screenshot from Telegram, Viber, Messenger etc. straight into Chit. | `main.dart` (receive_sharing_intent) |
| Add to calendar | Detail > Add to calendar opens the phone's calendar with the event filled in. | `detail_screen.dart` (add_2_calendar) |
| Home-screen widget | Today's count and next items. | `services/widget_service.dart`, Android `ChitWidgetProvider.kt`, iOS `ios/ChitWidget/` |
| Study buddy | Sign in with Google or phone number, create or join a group (6-character invite code, up to 12 people), see each other's done/left counts and streaks, send cheers, and send a reminder straight to a buddy's inbox. Buddies never see reminder titles unless you send one. The rest of the app needs no account. | `services/buddy_service.dart`, `services/firebase_buddy_service.dart`, `buddy_screen.dart`, `firestore.rules` |

### Turning on study buddy (Firebase, one time)

Until these steps are done the app runs normally and Study buddy says it isn't switched on yet.

1. Create a project at https://console.firebase.google.com (the free Spark plan is enough).
2. In the console: **Authentication > Sign-in method**, enable **Google** and **Phone**. Then **Firestore Database > Create database** (production mode, a region near your users, e.g. asia-southeast1).
3. On your Mac, install the tools once:

```bash
npm install -g firebase-tools
```

```bash
dart pub global activate flutterfire_cli
```

```bash
firebase login
```

4. In the project folder, connect the app (pick your project, Android and iOS):

```bash
flutterfire configure
```

This adds `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist` and the Google services Gradle plugin. The app calls `Firebase.initializeApp()` and reads those files, so the generated `lib/firebase_options.dart` is not needed. If it rewrote `firebase.json`, put back the `"firestore": {"rules": "firestore.rules"}` block.

5. Upload the security rules:

```bash
firebase deploy --only firestore:rules
```

6. Android Google and phone sign-in need your app's SHA-1 and SHA-256: run `cd android && ./gradlew signingReport` and add both under **Project settings > Your apps > Android**.
7. iOS: in Xcode add the `REVERSED_CLIENT_ID` from `GoogleService-Info.plist` as a URL Type (Google sign-in), and the Encoded App ID from the Firebase console as another URL Type (phone sign-in's reCAPTCHA fallback). For silent phone verification also upload an APNs key under **Project settings > Cloud Messaging**.

### One-time iOS setup in Xcode

Android needs nothing extra. On iOS, three features need targets that only Xcode can add:

1. **Home-screen widget:** File > New > Target > Widget Extension named `ChitWidget` (no configuration intent), replace its Swift file with `ios/ChitWidget/ChitWidget.swift`, and add the App Group `group.app.chit.reminder` to both Runner and ChitWidget (Signing & Capabilities).
2. **Share-in from chat apps:** File > New > Target > Share Extension named `Share Extension`, then follow the iOS steps in the receive_sharing_intent package README (its `RSIShareViewController`, the same App Group, and the URL scheme `ShareMedia-$(PRODUCT_BUNDLE_IDENTIFIER)` in Runner's Info.plist).
3. Speech, microphone and calendar permission texts are already in `ios/Runner/Info.plist`.

### Date and notification rules (section 3)

* `lib/parsing/date_time_parser.dart` is a rule-based Myanmar/English/Chinese parser: မနက်ဖြန်, သဘက်ခါ, ဒီည, weekdays in both languages (next Friday too), ည/မနက်/ညနေ periods, ၉ နာရီခွဲ, 5 PM, 17:00, Myanmar digits, 20.12.2026, 03/04 (both readings offered), English and Myanmar month names, ၁၅ ရက်နေ့, and Chinese 明天, 后天, 下周五, 12月20日, 十五号, 下午5点, 晚上8点半.
* Relative dates are worked out from the day the message was sent; Review asks for that day (Today / Yesterday / pick) whenever the text has a relative date.
* Due time and alert time are separate. Alerts: at time, 15 min, 1 hour, 1 day before, or custom (also for "No date" tasks).
* Nothing is scheduled before Save. Edit, Done and Delete cancel the pending alert; an edit schedules exactly one new one. Snooze moves only the alert.
* Each reminder stores its IANA time zone. Alerts are scheduled as absolute instants, so changing the phone's zone does not move them; Detail shows both the saved-zone time and the phone's current time when they differ.
* Saved and alert-scheduled are separate states in the UI ("Saved · Notifications off, no alert will show").
* Android reschedules alerts after reboot through the plugin's boot receiver; data is one JSON file written atomically in the app documents folder.

## Still to test on real phones

* Notifications on Android 13+ (POST_NOTIFICATIONS prompt), Android 14+ exact alarms, after reboot, and Snooze/Done from the lock screen with the app closed.
* The same on iOS (permission prompt, actions, background action handler).
* Myanmar text rendering on older Android fonts; Zawgyi-encoded text is not handled yet.
* Voice input in Myanmar depends on the phone's speech service supporting `my_MM`; English and Chinese are widely supported.
* The home-screen widget and share-in on both platforms.

## Screenshot reading (OCR)

`lib/extraction/ocr.dart` reads real screenshots:

* **On the phone:** Google ML Kit, free and offline. Reads English and Chinese on Android; on iOS only Latin letters for now. It has no Myanmar model.
* **In the cloud:** Gemini through Firebase AI Logic, used only when the phone reads too little (Myanmar text, or Chinese on iOS) and only after the user allows it (asked once, changeable in Settings).
* Sample chats under Add still use the sample text, so the test scenarios keep working.

Cloud reading is off in normal builds. To switch it on:

1. Firebase console > upgrade the project to the **Blaze** plan (pay as you go). On the free Spark plan Gemini uses Google's unpaid terms, where pictures may be used to improve Google's models, so do not ship cloud reading on Spark.
2. Google Cloud console > Billing > Budgets & alerts: set a monthly budget (for example US$5) with email alerts. At roughly US$0.001 per screenshot, US$5 covers about 5,000 screenshots.
3. Firebase console > **AI Logic** > Get started > choose the **Gemini Developer API**.
4. Strongly recommended: Firebase console > **App Check** with Play Integrity, so only your app can call Gemini.
5. Build with the flag:

```bash
flutter build apk --release --dart-define=CHIT_CLOUD_OCR=true
```

To try another model, add `--dart-define=CHIT_OCR_MODEL=<model id>`.

## Release build and signing (Android)

Release builds use `android/key.properties` when it exists; without it they fall back to the debug key, which is fine for sharing test APKs with friends.

1. Make an upload key once and keep it safe (back it up; losing it means you cannot update the app):

```bash
keytool -genkey -v -keystore ~/chit-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

2. Create `android/key.properties` (already in `.gitignore`, never commit it):

```
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=/Users/YOU/chit-upload.jks
```

3. Add the new key's fingerprints to Firebase, or Google sign-in will fail in release builds:

```bash
keytool -list -v -keystore ~/chit-upload.jks -alias upload
```

Copy the SHA-1 and SHA-256 into Firebase console > Project settings > Your apps > Android > Add fingerprint. After you upload to Play, also add the **App signing key** SHA-1 and SHA-256 from Play Console > Test and release > App integrity, because Play re-signs the app.

4. Build:

```bash
flutter build appbundle --release
```

for Play (`build/app/outputs/bundle/release/app-release.aab`), or `flutter build apk --release` for an APK to share directly. Raise `version:` in `pubspec.yaml` (for example `1.0.1+2`) before every upload.

Friends who installed a debug-signed test APK must uninstall it once before installing a release-signed one.

## UI screenshots

`flutter test --update-goldens screenshots/screens_test.dart` renders every screen in all three languages to `screenshots/out/` (84 images). It needs the Noto Sans Myanmar fonts in `screenshots/` and, for Chinese and emoji, WenQuanYi Zen Hei and Noto Color Emoji installed at the Linux paths in the test.
