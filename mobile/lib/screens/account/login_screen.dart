import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/account/change_password_screen.dart';
import 'package:mobile/screens/account/forgot_password_screen.dart';
import 'package:mobile/widgets/account_form.dart';

/// Login for lab staff and invited researchers.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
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
      await auth.login(_email.text, _password.text);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      final navigator = Navigator.of(context);
      if (auth.mustChangePassword) {
        navigator.pushReplacement(MaterialPageRoute(
            builder: (_) => const ChangePasswordScreen(required: true)));
      } else {
        navigator.pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = authErrorText(t, e);
        _password.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AccountFormPage(
      title: t.loginTitle,
      children: [
        Text(t.staffLoginHint, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _email,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  textDirection: TextDirection.ltr,
                  autofillHints: const [AutofillHints.username, AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  validator: (v) => validateEmail(t, v),
                  decoration: InputDecoration(labelText: t.emailLabel),
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _password,
                  label: t.passwordLabel,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) FormMessage(_error!),
        const SizedBox(height: 16),
        SubmitButton(label: t.loginTitle, busy: _busy, onPressed: _submit),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ForgotPasswordScreen(email: _email.text.trim()))),
          child: Text(t.forgotPassword),
        ),
      ],
    );
  }
}
