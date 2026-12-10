import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/account_form.dart';

enum LinkPurpose { invitation, reset }

/// Opened from an emailed link: /invite?token=... or /reset-password?token=...
/// Choose a password, then go to the app logged in. The address with the
/// token is replaced as soon as the password is set.
class LinkPasswordScreen extends StatefulWidget {
  const LinkPasswordScreen({super.key, required this.purpose, required this.token});

  final LinkPurpose purpose;
  final String token;

  @override
  State<LinkPasswordScreen> createState() => _LinkPasswordScreenState();
}

class _LinkPasswordScreenState extends State<LinkPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  late Future<Invitation?> _details;
  bool _busy = false;
  String? _error;
  bool _linkDead = false;

  bool get _isInvite => widget.purpose == LinkPurpose.invitation;

  @override
  void initState() {
    super.initState();
    _details = _load();
  }

  Future<Invitation?> _load() async {
    if (widget.token.length < 10) {
      _linkDead = true;
      return null;
    }
    if (!_isInvite) return null; // reset links are checked when used
    try {
      return await context.read<AuthProvider>().api.invitation(widget.token);
    } on AuthError catch (e) {
      if (e.code == 'link_invalid') _linkDead = true;
      rethrow;
    }
  }

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final t = AppLocalizations.of(context);
    final auth = context.read<AuthProvider>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = _isInvite
          ? await auth.api.acceptInvitation(widget.token, _password.text)
          : await auth.api.confirmPasswordReset(widget.token, _password.text);
      auth.adopt(result);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      // Leave the address that holds the token; open the app logged in.
      Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
    } on AuthError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _linkDead = e.code == 'link_invalid';
        _error = authErrorText(t, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AccountFormPage(
      title: _isInvite ? t.inviteTitle : t.chooseNewPassword,
      children: [
        FutureBuilder<Invitation?>(
          future: _details,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (_linkDead) return _deadLink(t);
            if (snap.hasError) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FormMessage(authErrorText(t, snap.error!)),
                  OutlinedButton(
                    onPressed: () => setState(() => _details = _load()),
                    child: Text(t.refresh),
                  ),
                ],
              );
            }
            return _passwordForm(t, snap.data);
          },
        ),
      ],
    );
  }

  Widget _deadLink(AppLocalizations t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormMessage(t.linkInvalid),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false),
          child: Text(t.backToApp),
        ),
      ],
    );
  }

  Widget _passwordForm(AppLocalizations t, Invitation? invitation) {
    if (_linkDead) return _deadLink(t);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (invitation != null) ...[
          Text(t.inviteGreeting(invitation.fullName, ltr(invitation.email)),
              style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 24),
        ],
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Lets password managers save the new password under the right account.
                if (invitation != null)
                  Offstage(
                    child: TextFormField(
                      initialValue: invitation.email,
                      autofillHints: const [AutofillHints.username],
                      readOnly: true,
                    ),
                  ),
                NewPasswordFields(
                  password: _password,
                  repeat: _repeat,
                  onSubmitted: _submit,
                  autofocus: true,
                ),
              ],
            ),
          ),
        ),
        if (_error != null) FormMessage(_error!),
        const SizedBox(height: 16),
        SubmitButton(label: t.setPasswordAndLogin, busy: _busy, onPressed: _submit),
      ],
    );
  }
}
