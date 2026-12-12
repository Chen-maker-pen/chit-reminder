import 'dart:async';

import 'dart:ui' show DartPluginRegistrant;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app_state.dart';
import 'data/reminder_store.dart';
import 'extraction/ocr.dart';
import 'extraction/text_recognizer.dart';
import 'l10n/strings.dart';
import 'models/models.dart';
import 'screens/detail_screen.dart';
import 'screens/import_screen.dart';
import 'screens/preview_screen.dart';
import 'screens/recap_screen.dart';
import 'screens/review_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/today_screen.dart';
import 'screens/upcoming_screen.dart';
import 'services/notification_service.dart';
import 'services/share_codec.dart';
import 'services/buddy_service.dart';
import 'services/firebase_buddy_service.dart';
import 'services/widget_service.dart';
import 'theme.dart';
import 'widgets/common.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<String> _deviceZone() async {
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    tz.getLocation(info.identifier);
    return info.identifier;
  } catch (_) {
    return 'UTC';
  }
}

Future<AppState> _buildState({BuddyService? buddy, TextRecognizer? recognizer}) async {
  tzdata.initializeTimeZones();
  final zone = await _deviceZone();
  tz.setLocalLocation(tz.getLocation(zone));
  final dir = await getApplicationDocumentsDirectory();
  return AppState(
    store: FileReminderStore(dir),
    notifier: LocalNotifier(backgroundHandler: notificationActionInBackground),
    recognizer: recognizer ?? SampleTextRecognizer(),
    deviceZone: zone,
    onChanged: WidgetService.update,
    buddy: buddy,
  );
}

/// Snooze / Done tapped on a notification while the app is not open.
@pragma('vm:entry-point')
Future<void> notificationActionInBackground(NotificationResponse response) async {
  DartPluginRegistrant.ensureInitialized();
  final id = response.payload;
  if (id == null) return;
  final app = await _buildState();
  await app.notifier.init(onTap: (_) {}, onAction: (_, _) async {});
  await app.load();
  await _handleAction(app, response.actionId, id);
}

Future<void> _handleAction(AppState app, String? action, String id) async {
  if (action == actionDone) {
    await app.markDone(id);
  } else if (action == actionSnooze) {
    await app.snooze(id, const Duration(minutes: 10));
  } else if (action == actionSnooze60) {
    await app.snooze(id, const Duration(hours: 1));
  }
}

/// Text or a picture shared from Viber, Messenger, Telegram, Photos…
void _openShared(List<SharedMediaFile> files) {
  final nav = navigatorKey.currentState;
  if (nav == null || files.isEmpty) return;
  final f = files.first;
  if (f.type == SharedMediaType.image) {
    nav.push(MaterialPageRoute<void>(builder: (_) => PreviewScreen(imagePath: f.path)));
    return;
  }
  final text = (f.type == SharedMediaType.text || f.type == SharedMediaType.url ? f.path : f.message ?? '').trim();
  if (text.isEmpty) return;
  final shared = ShareCodec.find(text);
  nav.push(MaterialPageRoute<void>(
    builder: (_) => shared != null
        ? ImportScreen(shared: shared)
        : ReviewScreen(kind: SourceKind.pastedText, text: text),
  ));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Study buddy needs Firebase; without its config files the app runs as before.
  final buddy = await FirebaseBuddyService.create();
  late final AppState app;
  final recognizer = HybridTextRecognizer(
    onDevice: MlKitTextRecognizer(),
    // Cloud reading needs Firebase and a build with CHIT_CLOUD_OCR=true.
    cloud: cloudOcrEnabled && buddy.availability != BuddyAvailability.notConfigured ? GeminiTextRecognizer() : null,
    cloudAllowed: () => app.prefs.cloudOcr == true,
    expectMyanmar: () => S.codeFor(app.prefs.language) == 'my',
  );
  app = await _buildState(buddy: buddy, recognizer: recognizer);

  void openDetail(String id) {
    final nav = navigatorKey.currentState;
    if (id.isEmpty || nav == null) return;
    if (id == 'brief') {
      nav.popUntil((r) => r.isFirst);
    } else if (id == 'recap') {
      nav.push(MaterialPageRoute<void>(builder: (_) => const RecapScreen()));
    } else {
      nav.push(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: id)));
    }
  }

  await app.notifier.init(
    onTap: openDetail,
    onAction: (action, id) async {
      await app.reload();
      await _handleAction(app, action, id);
    },
  );
  await app.load();
  // Ask once on first launch; saving still works if the user says no.
  if (!app.notificationsAllowed && app.reminders.isEmpty) {
    unawaited(app.requestNotificationPermission());
  } else {
    unawaited(app.resyncAll());
  }

  await WidgetService.init();
  unawaited(WidgetService.update(app));

  runApp(ChitApp(state: app));

  final launched = await app.notifier.launchPayload();
  if (launched != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => openDetail(launched));
  }

  // Share-in: while running, and the share that opened the app.
  try {
    ReceiveSharingIntent.instance.getMediaStream().listen(_openShared);
    final initial = await ReceiveSharingIntent.instance.getInitialMedia();
    if (initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openShared(initial);
        ReceiveSharingIntent.instance.reset();
      });
    }
  } catch (_) {
    // Not available on this platform.
  }
}

class ChitApp extends StatefulWidget {
  const ChitApp({super.key, required this.state, this.fontFallback});
  final AppState state;

  /// Extra fonts to try for glyphs the main font lacks (used when rendering
  /// screenshots, where the phone's Myanmar font is not available).
  final List<String>? fontFallback;

  @override
  State<ChitApp> createState() => _ChitAppState();
}

class _ChitAppState extends State<ChitApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState s) async {
    if (s != AppLifecycleState.resumed) return;
    final app = widget.state;
    // A notification action may have changed data; the user may have changed
    // permission or travelled to another time zone.
    final zone = await _deviceZone();
    if (zone != app.deviceZone) {
      app.deviceZone = zone;
      tz.setLocalLocation(tz.getLocation(zone));
    }
    await app.reload();
    await app.resyncAll();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: widget.state,
      child: ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          final code = S.codeFor(widget.state.prefs.language);
          return MaterialApp(
            navigatorKey: navigatorKey,
            title: 'Chit',
            debugShowCheckedModeBanner: false,
            locale: widget.state.prefs.language == AppLanguage.system ? null : Locale(code),
            supportedLocales: const [Locale('en'), Locale('my'), Locale('zh')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: chitTheme(Brightness.light, fontFallback: widget.fontFallback),
            darkTheme: chitTheme(Brightness.dark, fontFallback: widget.fontFallback),
            home: const HomeShell(),
          );
        },
      ),
    );
  }
}

/// Bottom navigation: Today · Upcoming · Settings.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final todayCount = app.reminders.where((r) {
      final b = app.bucket(r);
      return b.name == 'today' || b.name == 'overdue';
    }).length;
    return Scaffold(
      body: IndexedStack(index: _index, children: const [TodayScreen(), UpcomingScreen(), SettingsScreen()]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: Badge(isLabelVisible: todayCount > 0, label: Text('$todayCount'), child: const Icon(Icons.today_outlined)),
            selectedIcon: const Icon(Icons.today),
            label: s('today'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.event_note_outlined),
            selectedIcon: const Icon(Icons.event_note),
            label: s('upcoming'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings),
            label: s('settings'),
          ),
        ],
      ),
    );
  }
}
