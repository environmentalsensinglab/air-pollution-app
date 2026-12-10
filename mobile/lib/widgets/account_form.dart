// Pieces shared by the account screens: a narrow form at the top, a password
// field with a show/hide button, an error box, and error-code translation.

import 'package:flutter/material.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/l10n/app_localizations.dart';

/// The text for an [AuthError] code from the server.
String authErrorText(AppLocalizations t, Object error) {
  if (error is! AuthError) return t.errGeneric;
  switch (error.code) {
    case 'invalid_credentials':
      return t.errInvalidCredentials;
    case 'account_locked':
      return t.errAccountLocked;
    case 'too_short':
      return t.errTooShort;
    case 'too_long':
      return t.errTooLong;
    case 'same_as_email':
      return t.errSameAsEmail;
    case 'wrong_password':
      return t.errWrongPassword;
    case 'same_password':
      return t.errSamePassword;
    case 'link_invalid':
      return t.linkInvalid;
    case 'invalid_input':
      return t.errInvalidEmail;
    case 'unauthorized':
      return t.errSessionExpired;
    case 'network':
      return t.errNetwork;
    case 'rate_limited':
      final seconds = error.retryAfter ?? 60;
      return t.errRateLimited((seconds / 60).ceil().clamp(1, 999));
    default:
      return t.errGeneric;
  }
}

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validateEmail(AppLocalizations t, String? value) {
  final v = (value ?? '').trim();
  if (v.isEmpty) return t.fieldRequired;
  if (!_emailPattern.hasMatch(v)) return t.errInvalidEmail;
  return null;
}

/// A centered column no wider than a phone, scrolling when the keyboard is up.
class AccountFormPage extends StatelessWidget {
  const AccountFormPage({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.autofillHints = const [AutofillHints.password],
    this.validator,
    this.textInputAction = TextInputAction.next,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final Iterable<String> autofillHints;
  final FormFieldValidator<String>? validator;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return TextFormField(
      controller: widget.controller,
      obscureText: !_visible,
      autocorrect: false,
      enableSuggestions: false,
      autofocus: widget.autofocus,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onSubmitted,
      validator: widget.validator ?? (v) => (v ?? '').isEmpty ? t.fieldRequired : null,
      decoration: InputDecoration(
        labelText: widget.label,
        suffixIcon: IconButton(
          tooltip: _visible ? t.hidePassword : t.showPassword,
          icon: Icon(_visible ? Icons.visibility_off_outlined : Icons.visibility_outlined),
          onPressed: () => setState(() => _visible = !_visible),
        ),
      ),
    );
  }
}

/// An error message in the error color, announced to screen readers.
class FormMessage extends StatelessWidget {
  const FormMessage(this.text, {super.key, this.isError = true});

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          text,
          style: TextStyle(color: isError ? scheme.error : scheme.onSurface),
        ),
      ),
    );
  }
}

/// A full-width button that shows a small spinner while [busy].
class SubmitButton extends StatelessWidget {
  const SubmitButton({super.key, required this.label, required this.busy, required this.onPressed});

  final String label;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: busy
          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(label),
    );
  }
}

/// New password + repeat, with the rules shown under them.
class NewPasswordFields extends StatelessWidget {
  const NewPasswordFields({
    super.key,
    required this.password,
    required this.repeat,
    required this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController password;
  final TextEditingController repeat;
  final VoidCallback onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PasswordField(
          controller: password,
          label: t.newPassword,
          autofocus: autofocus,
          autofillHints: const [AutofillHints.newPassword],
          validator: (v) {
            if ((v ?? '').isEmpty) return t.fieldRequired;
            if (v!.length < 10) return t.errTooShort;
            return null;
          },
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 16),
          child: Text(t.passwordRules, style: Theme.of(context).textTheme.bodySmall),
        ),
        PasswordField(
          controller: repeat,
          label: t.repeatPassword,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => onSubmitted(),
          validator: (v) => v != password.text ? t.passwordsDiffer : null,
        ),
      ],
    );
  }
}
