// The activity log: who did what and when, newest first, filtered by action.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/admin_common.dart';

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key, required this.api});
  final AdminApi api;

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  final List<AuditEntry> _entries = [];
  List<String> _actions = const [];
  String? _action;
  int? _next;
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  Future<void> _load({bool reset = false}) async {
    final auth = context.read<AuthProvider>();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await auth.authorized(
          (tok) => widget.api.audit(tok, action: _action, before: reset ? null : _next));
      if (!mounted) return;
      setState(() {
        if (reset) _entries.clear();
        _entries.addAll(page.entries);
        _next = page.nextBefore;
        _actions = page.actions;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AdminPage(
      title: t.admActivity,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          DropdownButton<String?>(
            value: _action,
            isExpanded: true,
            items: [
              DropdownMenuItem(value: null, child: Text(t.admAllActions)),
              for (final a in _actions) DropdownMenuItem(value: a, child: Text(t.auditAction(a))),
            ],
            onChanged: (v) {
              setState(() => _action = v);
              _load(reset: true);
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(adminErrorText(t, _error!)),
            TextButton(onPressed: () => _load(reset: _entries.isEmpty), child: Text(t.resRetry)),
          ],
          for (final e in _entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.auditAction(e.action)),
              subtitle: Text([
                formatDateTime(context, e.at),
                e.actorName ?? t.admSomeone,
                if (auditDetails(t, e).isNotEmpty) auditDetails(t, e),
              ].join(' · ')),
            ),
          if (!_loading && _entries.isEmpty && _error == null)
            Padding(padding: const EdgeInsets.only(top: 16), child: Text(t.admNoActivity)),
          if (_loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          if (!_loading && _next != null)
            Center(child: OutlinedButton(onPressed: _load, child: Text(t.admLoadMore))),
          const SizedBox(height: 4),
          Text(t.admActivityNote, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

/// An entry's details in words: "Polling interval: 5 min → 10 min" (← in Hebrew), "Hidden, name on the map: Center".
String auditDetails(AppLocalizations t, AuditEntry e) {
  final d = e.details;
  if (d == null || d.isEmpty) return '';
  String role(Object? r) => r == 'admin' ? t.admRoleAdmin : (r == 'researcher' ? t.admRoleResearcher : '$r');
  if (d.containsKey('from') && d.containsKey('to')) {
    final from = d['from'], to = d['to'];
    final arrow = t.admArrow;
    return switch ((e.action, e.targetId)) {
      ('setting_changed', 'polling_interval_seconds') when from is int && to is int =>
        '${t.admInterval}: ${t.admMinutes(from ~/ 60)} $arrow ${t.admMinutes(to ~/ 60)}',
      ('setting_changed', 'data_retention_days') when from is int && to is int =>
        '${t.admRetention}: ${t.admDaysN(from)} $arrow ${t.admDaysN(to)}',
      ('user_role_changed', _) => '${role(from)} $arrow ${role(to)}',
      _ => '$from $arrow $to',
    };
  }
  if (e.action.startsWith('research_') && d.containsKey('sensors')) {
    return t.admDetResearch(d['sensors'], d['days'], d['bucket'] ?? '-', d['fields']);
  }
  return [
    for (final MapEntry(:key, :value) in d.entries)
      switch (key) {
        'name' => '$value',
        'role' => role(value),
        'hint' => t.admKeyEnding(ltr('$value')),
        'active' => value == true ? t.admActive : t.admPaused,
        'hidden' => value == true ? t.admHidden : t.admShown,
        'bounds' => t.admEdgesChanged,
        'display_name' => value == null || value == '' ? t.admNameFromPurpleAir : '${t.admDisplayName}: $value',
        _ => ltr('$key: $value'),
      },
  ].join(', ');
}
