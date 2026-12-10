import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_api.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/account_form.dart';

/// Where this account is logged in; log out any other device.
class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  late Future<List<SessionInfo>> _sessions;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sessions = context.read<AuthProvider>().sessions();
  }

  Future<void> _revoke(SessionInfo s) async {
    final t = AppLocalizations.of(context);
    final auth = context.read<AuthProvider>();
    try {
      await auth.revokeSession(s.id);
      if (mounted) setState(() => _sessions = auth.sessions());
    } catch (e) {
      if (mounted) setState(() => _error = authErrorText(t, e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return AccountFormPage(
      title: t.devicesTitle,
      children: [
        Text(t.devicesHint, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 16),
        if (_error != null) FormMessage(_error!),
        FutureBuilder<List<SessionInfo>>(
          future: _sessions,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) return FormMessage(authErrorText(t, snap.error!));
            return Column(
              children: [
                // This device first, then the others, newest first.
                for (final s in [
                  ...snap.data!.where((s) => s.isCurrent),
                  ...snap.data!.where((s) => !s.isCurrent),
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(s.isCurrent ? Icons.smartphone : Icons.devices_other),
                    title: Text(s.isCurrent ? t.thisDevice : t.otherDevice),
                    subtitle: Text(t.deviceTimes(
                      ltr(formatDateTime(context, s.createdAt)),
                      ltr(formatDateTime(context, s.lastActivity ?? s.createdAt)),
                    )),
                    trailing: s.isCurrent
                        ? null
                        : TextButton(onPressed: () => _revoke(s), child: Text(t.logout)),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
