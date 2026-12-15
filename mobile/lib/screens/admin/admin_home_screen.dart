// The Admin tab: a short system summary and the admin sections.

import 'package:flutter/material.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/activity_screen.dart';
import 'package:mobile/screens/admin/admin_common.dart';
import 'package:mobile/screens/admin/areas_screen.dart';
import 'package:mobile/screens/admin/keys_screen.dart';
import 'package:mobile/screens/admin/sensors_admin_screen.dart';
import 'package:mobile/screens/admin/settings_screen.dart';
import 'package:mobile/screens/admin/status_screen.dart';
import 'package:mobile/screens/admin/users_screen.dart';

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key, this.api});

  /// For tests.
  final AdminApi? api;

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  late final AdminApi _api = widget.api ?? AdminApi();
  final _summary = GlobalKey<AdminLoaderState<SystemStatus>>();

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    // Something may have changed (a key, an area): refresh the summary.
    _summary.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final sections = <(IconData, String, String, Widget)>[
      (Icons.monitor_heart_outlined, t.admStatus, t.admStatusHint, StatusScreen(api: _api)),
      (Icons.people_outline, t.admUsers, t.admUsersHint, UsersScreen(api: _api)),
      (Icons.key_outlined, t.admKeys, t.admKeysHint, KeysScreen(api: _api)),
      (Icons.crop_square, t.admAreas, t.admAreasHint, AreasScreen(api: _api)),
      (Icons.sensors, t.admSensors, t.admSensorsHint, SensorsAdminScreen(api: _api)),
      (Icons.tune, t.admSettings, t.admSettingsHint, SettingsScreen(api: _api)),
      (Icons.history, t.admActivity, t.admActivityHint, ActivityScreen(api: _api)),
    ];
    return AdminPage(
      title: t.admTitle,
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          SizedBox(
            height: 132,
            child: AdminLoader<SystemStatus>(
              key: _summary,
              load: _api.status,
              builder: (context, s, _) => ListView(children: [_Summary(s)]),
            ),
          ),
          const Divider(height: 1),
          for (final (icon, title, hint, page) in sections)
            ListTile(
              leading: Icon(icon),
              title: Text(title),
              subtitle: Text(hint),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(page),
            ),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.s);
  final SystemStatus s;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final ok = s.pollerRunning && s.failures24h == 0 && s.keyInUse.source != 'none';
    final activeAreas = s.areas.where((a) => a.active).length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(ok ? Icons.check_circle : Icons.warning_amber,
                color: ok ? theme.colorScheme.primary : theme.colorScheme.error, size: 20),
            const SizedBox(width: 8),
            Text(ok ? t.admAllOk : t.admNeedsAttention, style: theme.textTheme.titleMedium),
          ]),
          const SizedBox(height: 6),
          Text(
            s.lastBeat == null
                ? t.admPollerNeverRan
                : (s.pollerRunning ? t.admPollerRan : t.admPollerStopped)(formatDateTime(context, s.lastBeat!)),
            style: theme.textTheme.bodySmall,
          ),
          Text(t.admSummaryCounts(s.sensors, activeAreas, s.failures24h), style: theme.textTheme.bodySmall),
          if (s.remainingPoints != null)
            Text(t.admRemainingPoints(formatCount(s.remainingPoints!)), style: theme.textTheme.bodySmall),
          if (s.keyInUse.source == 'none') Text(t.admNoKeyInUse, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
