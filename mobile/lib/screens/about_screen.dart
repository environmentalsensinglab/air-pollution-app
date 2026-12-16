/// About Screen - App information and credits

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/core/utils/format.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/widgets/account_section.dart';
import 'package:mobile/widgets/install_guide.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    final loggedIn = context.select<AuthProvider, bool>((a) => a.isLoggedIn);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.aboutTitle),
        actions: [
          IconButton(
            tooltip: t.language,
            icon: const Icon(Icons.translate),
            onPressed: () => context.read<LocaleProvider>().toggle(),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Column(
                children: [
                  Icon(Icons.air, size: 64, color: colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    t.aboutAppName,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(ltr('v1.0.0'), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(height: 32),
            // Staff see their account first; visitors find the login near the end.
            if (loggedIn) ...[
              _SectionHeader(t.accountSection),
              const SizedBox(height: 4),
              const AccountSection(),
              const SizedBox(height: 24),
            ],
            // The banner on Home can be hidden; the guide stays reachable here.
            if (context.watch<InstallHint>().available) ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.add_to_home_screen),
                label: Text(t.installTitle),
                onPressed: () => showInstallGuide(context),
              ),
              const SizedBox(height: 24),
            ],
            _SectionHeader(t.aboutSectionAbout),
            const SizedBox(height: 12),
            Text(t.aboutBody, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 24),
            _SectionHeader(t.aboutSectionFeatures),
            const SizedBox(height: 12),
            _buildFeatureItem(t.featureSearchTitle, t.featureSearchDesc),
            _buildFeatureItem(t.featureRealtimeTitle, t.featureRealtimeDesc),
            _buildFeatureItem(t.featureColorTitle, t.featureColorDesc),
            _buildFeatureItem(t.featureSensorsTitle, t.featureSensorsDesc),
            _buildFeatureItem(t.featureHistoryTitle, t.featureHistoryDesc),
            const SizedBox(height: 24),
            _SectionHeader(t.aboutSectionDataSource),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.4),
                borderRadius: kBorderRadius,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.dataSourceTitle,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t.dataSourceBody,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            _SectionHeader(t.aboutSectionAqiScale),
            const SizedBox(height: 12),
            _buildAqiIndicator(t.catGood, '0-50', t.aqiGoodDesc, 25),
            _buildAqiIndicator(t.catModerate, '51-100', t.aqiModerateDesc, 75),
            _buildAqiIndicator(
                t.catSensitive, '101-150', t.aqiSensitiveDesc, 125),
            _buildAqiIndicator(
                t.catUnhealthy, '151-200', t.aqiUnhealthyDesc, 175),
            _buildAqiIndicator(
                t.catVeryUnhealthy, '201-300', t.aqiVeryUnhealthyDesc, 250),
            _buildAqiIndicator(
                t.catHazardous, '301+', t.aqiHazardousDesc, 320),
            const SizedBox(height: 24),
            if (!loggedIn) ...[
              _SectionHeader(t.accountSection),
              const SizedBox(height: 4),
              const AccountSection(),
              const SizedBox(height: 24),
            ],
            _SectionHeader(t.legalTitle),
            const SizedBox(height: 4),
            for (final (title, route) in [
              (t.privacyPolicy, '/privacy'),
              (t.termsOfUse, '/terms'),
              (t.accessibilityStatement, '/accessibility'),
              (t.licensesTitle, '/licenses'),
            ])
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(title),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).pushNamed(route),
              ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureItem(String title, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            description,
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildAqiIndicator(
      String level, String range, String description, double sampleAqi) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: colorForParameter(SensorParameter.aqi, sampleAqi),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(level, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Text(
                ltr(range),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(description, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: Theme.of(context)
          .textTheme
          .titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    );
  }
}
