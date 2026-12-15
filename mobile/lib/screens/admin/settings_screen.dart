// Settings: how often areas are polled and how long readings are kept.
// Lowering the retention needs a code emailed to the administrator.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/admin_common.dart';
import 'package:mobile/widgets/account_form.dart';

/// Polling interval choices, in minutes.
const intervalChoices = [2, 5, 10, 15, 30, 60];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.api});
  final AdminApi api;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _loader = GlobalKey<AdminLoaderState<AdminSettings>>();
  final _days = TextEditingController();
  int? _shownDays;

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  Future<void> _interval(int minutes) async {
    final t = AppLocalizations.of(context);
    if (await adminAction(context, (tok) => widget.api.setPollingInterval(tok, minutes * 60), done: t.admSaved)) {
      _loader.currentState?.reload();
    }
  }

  Future<void> _retention(AdminSettings s) async {
    final t = AppLocalizations.of(context);
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < s.retentionMin || days > s.retentionMax) {
      notify(context, t.admErrOutOfRange);
      return;
    }
    if (days == s.retentionDays) return;
    final auth = context.read<AuthProvider>();
    try {
      final first = await auth.authorized((tok) => widget.api.setRetention(tok, days));
      if (!mounted) return;
      if (first.codeSent) {
        final done = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _CodeDialog(api: widget.api, days: days, minutes: first.codeMinutes!),
        );
        if (done != true || !mounted) return;
      }
      notify(context, t.admSaved);
      _shownDays = null;
      _loader.currentState?.reload();
    } catch (e) {
      if (mounted) notify(context, adminErrorText(t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AdminPage(
      title: t.admSettings,
      body: AdminLoader<AdminSettings>(
        key: _loader,
        load: widget.api.settings,
        builder: (context, s, _) {
          if (_shownDays != s.retentionDays) {
            _shownDays = s.retentionDays;
            _days.text = '${s.retentionDays}';
          }
          final minutes = s.pollingIntervalSeconds ~/ 60;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Text(t.admInterval, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(t.admIntervalHint, style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in intervalChoices)
                  if (m * 60 >= s.intervalMin && m * 60 <= s.intervalMax)
                    ChoiceChip(
                      label: Text(t.admMinutes(m)),
                      selected: m == minutes && s.pollingIntervalSeconds % 60 == 0,
                      onSelected: (_) => _interval(m),
                    ),
              ]),
              const SizedBox(height: 28),
              Text(t.admRetention, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(t.admRetentionHint, style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _days,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: t.admDays,
                      helperText: t.admRange(s.retentionMin, s.retentionMax),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: FilledButton(onPressed: () => _retention(s), child: Text(t.admSave)),
                ),
              ]),
              const SizedBox(height: 8),
              Text(t.admRetentionLowerNote, style: theme.textTheme.bodySmall),
            ],
          );
        },
      ),
    );
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog({required this.api, required this.days, required this.minutes});
  final AdminApi api;
  final int days;
  final int minutes;

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final auth = context.read<AuthProvider>();
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.authorized((tok) => widget.api.setRetention(tok, widget.days, code: _code.text));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = adminErrorText(t, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(t.admCodeTitle),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.admCodeBody(widget.days, widget.minutes)),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            textDirection: TextDirection.ltr,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: t.admCode),
            onSubmitted: (_) => _confirm(),
          ),
          if (_error != null) FormMessage(_error!),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text(t.cancel)),
        SubmitButton(label: t.admConfirm, busy: _busy, onPressed: _confirm),
      ],
    );
  }
}
