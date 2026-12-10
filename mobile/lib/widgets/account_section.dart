// The Account part of the About tab: a login link for staff and
// researchers, or who is logged in with their account actions.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/account/change_password_screen.dart';
import 'package:mobile/screens/account/devices_screen.dart';
import 'package:mobile/screens/account/login_screen.dart';

class AccountSection extends StatelessWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final auth = context.watch<AuthProvider>();
    final text = Theme.of(context).textTheme;
    final account = auth.account;

    void open(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

    if (auth.isRestoring) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(),
      );
    }

    if (account == null) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.login),
        title: Text(t.staffLoginTitle),
        subtitle: Text(t.staffLoginHint),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => open(const LoginScreen()),
      );
    }

    final role = account.isAdmin ? t.roleAdmin : t.roleResearcher;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(account.fullName, style: text.bodyLarge?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(ltr(account.email), style: text.bodyMedium),
        const SizedBox(height: 2),
        Text(
          [role, if (account.organization != null) account.organization!].join(' · '),
          style: text.bodySmall,
        ),
        if (account.mustChangePassword) ...[
          const SizedBox(height: 8),
          Text(t.mustChangePassword,
              style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.error)),
        ],
        const SizedBox(height: 4),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.password),
          title: Text(t.changePassword),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => open(ChangePasswordScreen(required: account.mustChangePassword)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.devices),
          title: Text(t.devicesTitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => open(const DevicesScreen()),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.logout),
          title: Text(t.logout),
          onTap: () => context.read<AuthProvider>().logout(),
        ),
      ],
    );
  }
}
