// Pieces shared by the admin pages: error texts, a load-and-retry view,
// a confirmation dialog and number formatting.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/account_form.dart';

/// The text for an error from an admin call.
String adminErrorText(AppLocalizations t, Object e) {
  if (e is AuthError) {
    switch (e.code) {
      case 'not_found':
        return t.admErrNotFound;
      case 'not_yourself':
        return t.admErrNotYourself;
      case 'last_admin':
        return t.admErrLastAdmin;
      case 'account_exists':
        return t.admErrAccountExists;
      case 'email_failed':
        return t.admErrEmailFailed;
      case 'key_rejected':
        return t.admErrKeyRejected;
      case 'key_not_read':
        return t.admErrKeyNotRead;
      case 'key_in_use':
        return t.admErrKeyInUse;
      case 'purpleair_unreachable':
        return t.admErrPurpleAir;
      case 'encryption_key_missing':
      case 'encryption_key_invalid':
        return t.admErrEncryptionMissing;
      case 'encryption_key_changed':
        return t.admErrEncryptionChanged;
      case 'no_purpleair_key':
        return t.admErrNoKey;
      case 'name_taken':
        return t.admErrNameTaken;
      case 'out_of_range':
        return t.admErrOutOfRange;
      case 'code_invalid':
        return t.admErrCodeInvalid;
      case 'invalid_input':
        return t.admErrInvalid;
    }
  }
  return authErrorText(t, e);
}

/// "1,234,567" (digits stay left to right in Hebrew).
String formatCount(int n) => ltr(NumberFormat.decimalPattern('en').format(n));

/// "12.3 MB".
String formatBytes(int bytes) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return ltr('${value.toStringAsFixed(value < 10 && unit > 0 ? 1 : 0)} ${units[unit]}');
}

Future<bool> confirm(BuildContext context, String title, String body, String action,
    {bool destructive = false}) async {
  final t = AppLocalizations.of(context);
  final scheme = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.cancel)),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: scheme.error, foregroundColor: scheme.onError) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Show a short message at the bottom.
void notify(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Loads [load] with the login token, shows a spinner, an error with a
/// retry button, or [builder] with the data and a reload function.
class AdminLoader<T> extends StatefulWidget {
  const AdminLoader({super.key, required this.load, required this.builder});

  final Future<T> Function(String token) load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  @override
  State<AdminLoader<T>> createState() => AdminLoaderState<T>();
}

class AdminLoaderState<T> extends State<AdminLoader<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => reload());
  }

  Future<void> reload() async {
    final auth = context.read<AuthProvider>();
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final data = await auth.authorized(widget.load);
      if (mounted) setState(() => _data = data);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error == null ? t.errGeneric : adminErrorText(t, _error!), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton(onPressed: reload, child: Text(t.resRetry)),
          ]),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: reload,
      child: widget.builder(context, _data as T, reload),
    );
  }
}

/// A page with an app bar and content no wider than [maxWidth].
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.title, required this.body, this.actions, this.fab});

  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? fab;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title), actions: actions),
        floatingActionButton: fab,
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: body),
          ),
        ),
      );
}

/// Run [action] with the token; show the translated error if it fails.
/// Returns true when it worked.
Future<bool> adminAction(BuildContext context, Future<void> Function(String token) action,
    {String? done}) async {
  final auth = context.read<AuthProvider>();
  final t = AppLocalizations.of(context);
  try {
    await auth.authorized(action);
    if (done != null && context.mounted) notify(context, done);
    return true;
  } catch (e) {
    if (context.mounted) notify(context, adminErrorText(t, e));
    return false;
  }
}

/// A small coloured label ("Active", "Invited", "Hidden").
class StatusChip extends StatelessWidget {
  const StatusChip(this.text, {super.key, this.tone = ChipTone.neutral});

  final String text;
  final ChipTone tone;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (tone) {
      ChipTone.good => (scheme.primaryContainer, scheme.onPrimaryContainer),
      ChipTone.bad => (scheme.errorContainer, scheme.onErrorContainer),
      ChipTone.neutral => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
      child: Text(text, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg)),
    );
  }
}

enum ChipTone { good, bad, neutral }
