import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/account_form.dart';

/// Change the password of the logged-in account. [required] when an
/// administrator set a temporary password that must be replaced first.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, this.required = false});

  final bool required;

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final t = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().changePassword(_current.text, _password.text);
      TextInput.finishAutofillContext();
      messenger.showSnackBar(SnackBar(content: Text(t.passwordChanged)));
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = authErrorText(t, e);
        if (e is AuthError && e.code == 'wrong_password') _current.clear();
      });
      // A refused login (expired, logged out elsewhere) leaves nothing to do here.
      if (!context.read<AuthProvider>().isLoggedIn) navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AccountFormPage(
      title: t.changePassword,
      children: [
        if (widget.required) ...[
          FormMessage(t.mustChangePassword, isError: false),
          const SizedBox(height: 8),
        ],
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PasswordField(
                  controller: _current,
                  label: t.currentPassword,
                  autofocus: true,
                ),
                const SizedBox(height: 16),
                NewPasswordFields(password: _password, repeat: _repeat, onSubmitted: _submit),
              ],
            ),
          ),
        ),
        if (_error != null) FormMessage(_error!),
        const SizedBox(height: 16),
        SubmitButton(label: t.save, busy: _busy, onPressed: _submit),
      ],
    );
  }
}
