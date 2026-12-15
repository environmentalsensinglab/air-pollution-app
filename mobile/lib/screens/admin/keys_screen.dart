// PurpleAir keys: which key the poller uses, add a key (checked with
// PurpleAir, stored encrypted), switch, check, deactivate and delete.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/auth/auth_api.dart' show AuthError;
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/admin_common.dart';
import 'package:mobile/screens/admin/status_screen.dart' show keyInUseText;
import 'package:mobile/widgets/account_form.dart';

class KeysScreen extends StatefulWidget {
  const KeysScreen({super.key, required this.api});
  final AdminApi api;

  @override
  State<KeysScreen> createState() => _KeysScreenState();
}

class _KeysScreenState extends State<KeysScreen> {
  final _loader = GlobalKey<AdminLoaderState<KeyList>>();

  Future<void> _reload() async => _loader.currentState?.reload();

  Future<void> _add() async {
    final t = AppLocalizations.of(context);
    final points = await showDialog<_Added>(context: context, builder: (_) => _AddKeyDialog(api: widget.api));
    if (points == null || !mounted) return;
    notify(context, points.remaining == null ? t.admKeyAdded : t.admKeyAddedPoints(formatCount(points.remaining!)));
    _reload();
  }

  Future<void> _check(StoredKey k) async {
    final t = AppLocalizations.of(context);
    String? problem;
    final ok = await adminAction(context, (tok) async => problem = await widget.api.checkKey(tok, k.id));
    if (!ok || !mounted) return;
    notify(context, problem == null ? t.admKeyWorks : adminErrorText(t, AuthError(problem!)));
    _reload();
  }

  Future<void> _activate(StoredKey k) async {
    final t = AppLocalizations.of(context);
    if (await adminAction(context, (tok) => widget.api.activateKey(tok, k.id), done: t.admKeySwitched)) _reload();
  }

  Future<void> _deactivate(StoredKey k) async {
    final t = AppLocalizations.of(context);
    if (!await confirm(context, t.admKeyDeactivateTitle, t.admKeyDeactivateBody, t.admDeactivate)) return;
    if (!mounted) return;
    if (await adminAction(context, (tok) => widget.api.deactivateKey(tok, k.id), done: t.admSaved)) _reload();
  }

  Future<void> _delete(StoredKey k) async {
    final t = AppLocalizations.of(context);
    if (!await confirm(context, t.admKeyDeleteTitle, t.admKeyDeleteBody(k.label), t.admDelete, destructive: true)) {
      return;
    }
    if (!mounted) return;
    if (await adminAction(context, (tok) => widget.api.deleteKey(tok, k.id), done: t.admDeleted)) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AdminPage(
      title: t.admKeys,
      body: AdminLoader<KeyList>(
        key: _loader,
        load: widget.api.keys,
        builder: (context, list, _) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Text(t.admKeyInUse, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(keyInUseText(t, list.inUse),
                style: theme.textTheme.bodyLarge?.copyWith(
                    color: list.inUse.source == 'none' ? theme.colorScheme.error : null)),
            if (list.inUse.source == 'environment') Text(t.admKeyEnvExplain, style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            if (!list.encryptionReady) FormMessage(t.admErrEncryptionMissing),
            FilledButton.icon(
              onPressed: list.encryptionReady ? _add : null,
              icon: const Icon(Icons.add),
              label: Text(t.admAddKey),
            ),
            const SizedBox(height: 8),
            Text(t.admKeysExplain, style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            for (final k in list.keys) ...[
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Row(children: [
                  Flexible(child: Text('${k.label} ${ltr('…${k.hint}')}', overflow: TextOverflow.ellipsis)),
                  const SizedBox(width: 8),
                  if (k.isActive) StatusChip(t.admInUse, tone: ChipTone.good),
                  if (k.lastCheckOk == false) ...[
                    const SizedBox(width: 4),
                    StatusChip(t.admKeyFailed, tone: ChipTone.bad),
                  ],
                ]),
                subtitle: Text(t.admKeyAddedOn(formatDateTime(context, k.createdAt)) +
                    (k.lastCheckedAt == null ? '' : ' · ${t.admKeyChecked(formatDateTime(context, k.lastCheckedAt!))}')),
                trailing: PopupMenuButton<String>(
                  tooltip: t.admMore,
                  onSelected: (v) => switch (v) {
                    'check' => _check(k),
                    'activate' => _activate(k),
                    'deactivate' => _deactivate(k),
                    _ => _delete(k),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'check', child: Text(t.admKeyCheck)),
                    if (!k.isActive) PopupMenuItem(value: 'activate', child: Text(t.admKeyUse)),
                    if (k.isActive) PopupMenuItem(value: 'deactivate', child: Text(t.admDeactivate)),
                    if (!k.isActive) PopupMenuItem(value: 'delete', child: Text(t.admDelete)),
                  ],
                ),
              ),
            ],
            if (list.keys.isEmpty) Text(t.admNoStoredKeys, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _Added {
  const _Added(this.remaining);
  final int? remaining;
}

class _AddKeyDialog extends StatefulWidget {
  const _AddKeyDialog({required this.api});
  final AdminApi api;

  @override
  State<_AddKeyDialog> createState() => _AddKeyDialogState();
}

class _AddKeyDialogState extends State<_AddKeyDialog> {
  final _form = GlobalKey<FormState>();
  final _label = TextEditingController();
  final _key = TextEditingController();
  bool _activate = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final points = await auth.authorized(
          (tok) => widget.api.addKey(tok, label: _label.text, key: _key.text, activate: _activate));
      _key.clear(); // don't keep the key in memory longer than needed
      if (mounted) Navigator.pop(context, _Added(points));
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
      title: Text(t.admAddKey),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.admAddKeyExplain, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            TextFormField(
              controller: _label,
              decoration: InputDecoration(labelText: t.admKeyLabel, hintText: t.admKeyLabelHint),
              validator: (v) => (v ?? '').trim().isEmpty ? t.fieldRequired : null,
            ),
            const SizedBox(height: 12),
            PasswordField(
              controller: _key,
              label: t.admKeyValue,
              autofillHints: const [],
              validator: (v) => (v ?? '').trim().length < 8 ? t.admErrKeyRejected : null,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _activate,
              onChanged: (v) => setState(() => _activate = v ?? true),
              title: Text(t.admKeyUseNow),
            ),
            if (_error != null) FormMessage(_error!),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(t.cancel)),
        SubmitButton(label: t.admCheckAndSave, busy: _busy, onPressed: _save),
      ],
    );
  }
}
