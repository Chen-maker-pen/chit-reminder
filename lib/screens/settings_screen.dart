import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../widgets/common.dart';
import 'buddy_screen.dart';

/// Screen 7: notifications, preview privacy, default alert, language and
/// what happens to original screenshots.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = AppScope.of(context);
    final p = app.prefs;
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.of(context);

    Widget radios<T>(List<(T, String)> options, T value, void Function(T) onChanged) => RadioGroup<T>(
          groupValue: value,
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
          child: Column(children: [
            for (final (v, label) in options) RadioListTile<T>(value: v, title: Text(label), dense: true),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: Text(s('settings'))),
      body: ListView(children: [
        SectionHeader(s('notifications')),
        ListTile(
          leading: Icon(
            app.notificationsAllowed ? Icons.notifications_active : Icons.notifications_off,
            color: app.notificationsAllowed ? scheme.primary : scheme.error,
          ),
          title: Text(app.notificationsAllowed ? s('notifOn') : s('notifOffShort')),
          trailing: app.notificationsAllowed
              ? TextButton(onPressed: openNotificationSettings, child: Text(s('openSettings')))
              : FilledButton(
                  onPressed: () async {
                    final ok = await app.requestNotificationPermission();
                    if (!ok) await openNotificationSettings();
                  },
                  child: Text(s('allow')),
                ),
        ),
        if (app.notificationsAllowed)
          ListTile(
            leading: const Icon(Icons.send_outlined),
            title: Text(s('testNotification')),
            onTap: () async {
              await app.sendTestNotification();
              messenger.showSnackBar(SnackBar(content: Text(s('testSent'))));
            },
          ),

        SectionHeader(s('assistant')),
        SwitchListTile(
          secondary: const Icon(Icons.wb_sunny_outlined),
          title: Text(s('dailyBriefOpt')),
          subtitle: Text(s('dailyBriefBody')),
          value: p.dailyBrief,
          onChanged: (v) => app.updatePrefs((p) => p.dailyBrief = v),
        ),
        if (p.dailyBrief)
          ListTile(
            leading: const SizedBox(width: 24),
            title: Text(s('briefTimeOpt', {'time': s.time(p.briefHour, p.briefMinute)})),
            trailing: const Icon(Icons.edit_outlined, size: 18),
            onTap: () async {
              final t = await showTimePicker(
                context: context,
                initialTime: TimeOfDay(hour: p.briefHour, minute: p.briefMinute),
              );
              if (t != null) {
                await app.updatePrefs((p) => p
                  ..briefHour = t.hour
                  ..briefMinute = t.minute);
              }
            },
          ),
        SwitchListTile(
          secondary: const Icon(Icons.lightbulb_outline),
          title: Text(s('prepOpt')),
          subtitle: Text(s('prepToggleBody')),
          value: p.prepReminders,
          onChanged: (v) => app.updatePrefs((p) => p.prepReminders = v),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.help_outline),
          title: Text(s('checkInOpt')),
          subtitle: Text(s('checkInOptBody')),
          value: p.checkIns,
          onChanged: (v) => app.updatePrefs((p) => p.checkIns = v),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.celebration_outlined),
          title: Text(s('celebrateOpt')),
          value: p.celebrate,
          onChanged: (v) => app.updatePrefs((p) => p.celebrate = v),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.insights_outlined),
          title: Text(s('weeklyRecapOpt')),
          value: p.weeklyRecap,
          onChanged: (v) => app.updatePrefs((p) => p.weeklyRecap = v),
        ),
        ListTile(
          leading: const Icon(Icons.widgets_outlined),
          title: Text(s('widgetOpt')),
          subtitle: Text(s('widgetOptBody')),
        ),
        ListTile(
          leading: const Icon(Icons.groups_2_outlined),
          title: Text(s('studyBuddy')),
          subtitle: Text(s('studyBuddyBody')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BuddyScreen())),
        ),

        SectionHeader(s('preview')),
        radios<NotificationPreview>(
          [
            (NotificationPreview.showTitle, s('previewTitleOpt')),
            (NotificationPreview.generic, s('previewGenericOpt')),
          ],
          p.preview,
          (v) => app.updatePrefs((p) => p.preview = v),
        ),

        SectionHeader(s('defaultAlert')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DropdownButton<AlertMode>(
            isExpanded: true,
            value: p.defaultAlert,
            items: [
              for (final m in [AlertMode.atTime, AlertMode.min15, AlertMode.hour1, AlertMode.day1, AlertMode.none])
                DropdownMenuItem(value: m, child: Text(s.alertMode(m))),
            ],
            onChanged: (v) {
              if (v != null) app.updatePrefs((p) => p.defaultAlert = v);
            },
          ),
        ),

        SectionHeader(s('language')),
        radios<AppLanguage>(
          [
            (AppLanguage.system, s('lang_system')),
            (AppLanguage.english, s('lang_english')),
            (AppLanguage.myanmar, s('lang_myanmar')),
            (AppLanguage.chinese, s('lang_chinese')),
          ],
          p.language,
          (v) => app.updatePrefs((p) => p.language = v),
        ),

        SectionHeader(s('retention')),
        radios<SourceRetention>(
          [
            (SourceRetention.keep, s('ret_keep')),
            (SourceRetention.deleteWhenDone, s('ret_deleteWhenDone')),
            (SourceRetention.textOnly, s('ret_textOnly')),
          ],
          p.retention,
          (v) => app.updatePrefs((p) => p.retention = v),
        ),
        ListTile(
          enabled: app.storedImageCount > 0,
          leading: Icon(Icons.delete_sweep_outlined, color: app.storedImageCount > 0 ? scheme.error : null),
          title: Text(s('deleteImages', {'n': app.storedImageCount})),
          onTap: () async {
            final n = app.storedImageCount;
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(s('deleteImagesConfirm', {'n': n})),
                content: Text(s('deleteImagesBody')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(s('cancel'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(s('delete'))),
                ],
              ),
            );
            if (ok == true) {
              await app.deleteAllSourceImages();
              messenger.showSnackBar(SnackBar(content: Text(s('imagesDeleted'))));
            }
          },
        ),

        SectionHeader(s('about')),
        if (app.recognizer.uploadsImage)
          SwitchListTile(
            secondary: const Icon(Icons.cloud_outlined),
            title: Text(s('cloudOcrOpt')),
            subtitle: Text(s('cloudOcrOptBody')),
            value: p.cloudOcr ?? false,
            onChanged: (v) => app.updatePrefs((p) => p.cloudOcr = v),
          ),
        ListTile(
          leading: const Icon(Icons.document_scanner_outlined),
          title: Text(s('ocrProvider', {'name': app.recognizer.name})),
          subtitle: Text(s('privacyNote')),
        ),
        const SizedBox(height: 24),
      ]),
    );
  }
}
