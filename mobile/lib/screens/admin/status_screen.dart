// System status: the poller, recent polls, sizes, the key in use and
// PurpleAir's remaining points.

import 'package:flutter/material.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/admin_common.dart';

class StatusScreen extends StatelessWidget {
  const StatusScreen({super.key, required this.api});
  final AdminApi api;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AdminPage(
      title: t.admStatus,
      body: AdminLoader<SystemStatus>(
        load: api.status,
        builder: (context, s, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _row(context, t.admPoller,
                s.lastBeat == null
                    ? t.admPollerNeverRan
                    : (s.pollerRunning ? t.admRunningAt : t.admStoppedAt)(formatDateTime(context, s.lastBeat!)),
                good: s.pollerRunning),
            _row(context, t.admFailures24h, formatCount(s.failures24h), good: s.failures24h == 0),
            _row(context, t.admKeyInUse, keyInUseText(t, s.keyInUse), good: s.keyInUse.source != 'none'),
            if (s.remainingPoints != null) _row(context, t.admPointsLeft, formatCount(s.remainingPoints!)),
            _row(context, t.admSensors, formatCount(s.sensors)),
            if (s.readingsEstimate != null) _row(context, t.admReadings, formatCount(s.readingsEstimate!)),
            _row(context, t.admDatabaseSize, formatBytes(s.databaseBytes)),
            if (s.redisBytes != null) _row(context, t.admCacheSize, formatBytes(s.redisBytes!)),
            const SizedBox(height: 16),
            Text(t.admAreas, style: Theme.of(context).textTheme.titleMedium),
            for (final a in s.areas) areaStatusTile(context, a),
            if (s.areas.isEmpty) Text(t.admNoAreas),
            const SizedBox(height: 16),
            Text(t.admRecentPolls, style: Theme.of(context).textTheme.titleMedium),
            for (final p in s.recentPolls)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  p.status == 'error' ? Icons.error_outline : Icons.check,
                  color: p.status == 'error' ? Theme.of(context).colorScheme.error : null,
                ),
                title: Text('${p.area} · ${formatDateTime(context, p.startedAt)}'),
                subtitle: Text(p.status == 'error'
                    ? (p.error ?? t.admPollFailed)
                    : t.admPollResult(p.sensors, p.inserted)),
              ),
            if (s.recentPolls.isEmpty) Text(t.admNoPolls),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value, {bool? good}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 2, child: Text(label, style: theme.textTheme.bodyMedium)),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: good == false ? theme.colorScheme.error : null,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Lab key (…1234)", "From the server settings (…1234)" or "None".
String keyInUseText(AppLocalizations t, KeyInUse k) {
  final hint = k.hint.isEmpty ? '' : ' ${ltr('…${k.hint}')}';
  switch (k.source) {
    case 'database':
      return '${k.label ?? ''}$hint';
    case 'environment':
      return '${t.admKeyFromEnv}$hint';
    default:
      return t.admKeyNone;
  }
}

/// An area with how its last poll went.
Widget areaStatusTile(BuildContext context, Area a, {VoidCallback? onTap, Widget? trailing}) {
  final t = AppLocalizations.of(context);
  final scheme = Theme.of(context).colorScheme;
  final String state;
  final ChipTone tone;
  if (!a.active) {
    state = t.admPaused;
    tone = ChipTone.neutral;
  } else if (a.lastStatus == 'error' || a.consecutiveFailures > 0) {
    state = t.admFailing;
    tone = ChipTone.bad;
  } else {
    state = t.admActive;
    tone = ChipTone.good;
  }
  final last = a.lastPollAt == null ? t.admNotPolledYet : t.admLastPoll(formatDateTime(context, a.lastPollAt!));
  return ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(Icons.crop_square, color: a.active ? scheme.primary : scheme.outline),
    title: Row(children: [
      Flexible(child: Text(a.name, overflow: TextOverflow.ellipsis)),
      const SizedBox(width: 8),
      StatusChip(state, tone: tone),
    ]),
    subtitle: Text('$last · ${t.admSensorsStored(a.sensorsStored)}'),
    trailing: trailing,
    onTap: onTap,
  );
}
