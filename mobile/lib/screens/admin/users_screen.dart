// Users: invite researchers and administrators, change roles, deactivate
// and restore accounts, send an invitation again.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/admin/admin_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/admin/admin_common.dart';
import 'package:mobile/widgets/account_form.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key, required this.api});
  final AdminApi api;

  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _loader = GlobalKey<AdminLoaderState<List<AdminUser>>>();

  String _roleName(AppLocalizations t, String role) => role == 'admin' ? t.admRoleAdmin : t.admRoleResearcher;

  Future<void> _invite({AdminUser? again}) async {
    final t = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _InviteDialog(api: widget.api, again: again),
    );
    if (ok == true && mounted) {
      notify(context, t.admInviteSent);
      _loader.currentState?.reload();
    }
  }

  Future<void> _change(AdminUser u, {String? role, bool? active}) async {
    final t = AppLocalizations.of(context);
    if (active == false &&
        !await confirm(context, t.admDeactivateTitle, t.admDeactivateBody(u.fullName), t.admDeactivate,
            destructive: true)) {
      return;
    }
    if (!mounted) return;
    final done = await adminAction(context, (tok) => widget.api.changeUser(tok, u.id, role: role, active: active),
        done: t.admSaved);
    if (done) _loader.currentState?.reload();
  }

  void _actions(AdminUser u) {
    final t = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) {
        void run(VoidCallback f) {
          Navigator.pop(sheet);
          f();
        }

        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            ListTile(title: Text(u.fullName), subtitle: Text(ltr(u.email))),
            const Divider(height: 1),
            if (u.status == 'invited')
              ListTile(
                leading: const Icon(Icons.forward_to_inbox),
                title: Text(t.admInviteAgain),
                onTap: () => run(() => _invite(again: u)),
              ),
            if (u.role == 'researcher')
              ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined),
                title: Text(t.admMakeAdmin),
                onTap: () => run(() => _change(u, role: 'admin')),
              )
            else
              ListTile(
                leading: const Icon(Icons.science_outlined),
                title: Text(t.admMakeResearcher),
                onTap: () => run(() => _change(u, role: 'researcher')),
              ),
            if (u.status == 'deactivated')
              ListTile(
                leading: const Icon(Icons.restore),
                title: Text(t.admRestore),
                onTap: () => run(() => _change(u, active: true)),
              )
            else
              ListTile(
                leading: Icon(Icons.block, color: Theme.of(context).colorScheme.error),
                title: Text(t.admDeactivate),
                onTap: () => run(() => _change(u, active: false)),
              ),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final me = context.select<AuthProvider, String?>((a) => a.account?.id);
    return AdminPage(
      title: t.admUsers,
      fab: FloatingActionButton.extended(
        onPressed: _invite,
        icon: const Icon(Icons.person_add_alt),
        label: Text(t.admInvite),
      ),
      body: AdminLoader<List<AdminUser>>(
        key: _loader,
        load: widget.api.users,
        builder: (context, users, _) => ListView.separated(
          padding: const EdgeInsets.only(bottom: 88),
          itemCount: users.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final u = users[i];
            final isMe = u.id == me;
            final (status, tone) = switch (u.status) {
              'invited' => (t.admInvited, ChipTone.neutral),
              'deactivated' => (t.admDeactivated, ChipTone.bad),
              _ => (t.admActive, ChipTone.good),
            };
            final last = u.lastLogin == null ? t.admNeverLoggedIn : t.admLastLogin(formatDateTime(context, u.lastLogin!));
            return ListTile(
              title: Text(isMe ? '${u.fullName} (${t.admYou})' : u.fullName),
              subtitle: Text('${ltr(u.email)}\n${_roleName(t, u.role)} · $last'),
              isThreeLine: true,
              trailing: StatusChip(status, tone: tone),
              onTap: isMe ? null : () => _actions(u),
            );
          },
        ),
      ),
    );
  }
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog({required this.api, this.again});
  final AdminApi api;
  final AdminUser? again;

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.again?.email);
  late final _name = TextEditingController(text: widget.again?.fullName);
  late final _org = TextEditingController(text: widget.again?.organization);
  late String _role = widget.again?.role ?? 'researcher';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _name.dispose();
    _org.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthProvider>();
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.authorized((tok) => widget.api.invite(tok,
          email: _email.text, fullName: _name.text, role: _role, organization: _org.text));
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
      title: Text(widget.again == null ? t.admInviteTitle : t.admInviteAgain),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.admInviteExplain, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                decoration: InputDecoration(labelText: t.admFullName),
                validator: (v) => (v ?? '').trim().isEmpty ? t.fieldRequired : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                readOnly: widget.again != null,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: t.emailLabel),
                validator: (v) => validateEmail(t, v),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _org,
                decoration: InputDecoration(labelText: t.admOrganization),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'researcher', label: Text(t.admRoleResearcher)),
                  ButtonSegment(value: 'admin', label: Text(t.admRoleAdmin)),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              if (_error != null) FormMessage(_error!),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(t.cancel)),
        SubmitButton(label: t.admSendInvite, busy: _busy, onPressed: _send),
      ],
    );
  }
}
