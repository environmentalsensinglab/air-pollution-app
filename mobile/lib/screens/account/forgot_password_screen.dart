import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/account_form.dart';

/// Ask for a reset link by email. The answer is the same whether or not the
/// address has an account.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    final t = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().api.requestPasswordReset(_email.text);
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) setState(() => _error = authErrorText(t, e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AccountFormPage(
      title: t.resetTitle,
      children: [
        Text(t.resetIntro, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: TextFormField(
            controller: _email,
            autofocus: widget.email.isEmpty,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            textDirection: TextDirection.ltr,
            autofillHints: const [AutofillHints.email],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            validator: (v) => validateEmail(t, v),
            decoration: InputDecoration(labelText: t.emailLabel),
          ),
        ),
        if (_error != null) FormMessage(_error!),
        if (_sent) FormMessage(t.resetSent, isError: false),
        const SizedBox(height: 16),
        SubmitButton(label: t.sendLink, busy: _busy, onPressed: _submit),
      ],
    );
  }
}
