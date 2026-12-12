import 'dart:async';

import 'dart:ui' show DartPluginRegistrant;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'app_state.dart';
import 'data/reminder_store.dart';
import 'extraction/text_recognizer.dart';
import 'l10n/strings.dart';
import 'models/models.dart';
import 'screens/detail_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/today_screen.dart';
import 'screens/upcoming_screen.dart';
import 'services/notification_service.dart';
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

Future<AppState> _buildState() async {
  tzdata.initializeTimeZones();
  final zone = await _deviceZone();
  tz.setLocalLocation(tz.getLocation(zone));
  final dir = await getApplicationDocumentsDirectory();
  return AppState(
    store: FileReminderStore(dir),
    notifier: LocalNotifier(backgroundHandler: notificationActionInBackground),
    recognizer: SampleTextRecognizer(),
    deviceZone: zone,
    contentBuilder: S.notificationContent,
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
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final app = await _buildState();

  void openDetail(String id) {
    if (id.isEmpty) return;
    navigatorKey.currentState?.push(MaterialPageRoute<void>(builder: (_) => DetailScreen(reminderId: id)));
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

  runApp(ChitApp(state: app));

  final launched = await app.notifier.launchPayload();
  if (launched != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => openDetail(launched));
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
          final myanmar = S.resolveMyanmar(widget.state.prefs.language);
          return MaterialApp(
            navigatorKey: navigatorKey,
            title: 'Chit',
            debugShowCheckedModeBanner: false,
            locale: widget.state.prefs.language == AppLanguage.system ? null : Locale(myanmar ? 'my' : 'en'),
            supportedLocales: const [Locale('en'), Locale('my')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B)),
              useMaterial3: true,
              fontFamilyFallback: widget.fontFallback,
            ),
            darkTheme: ThemeData(
              colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00897B), brightness: Brightness.dark),
              useMaterial3: true,
            ),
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
