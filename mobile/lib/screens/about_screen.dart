/// About Screen - App information and credits

import 'package:flutter/material.dart';
import 'package:mobile/l10n/app_localizations.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(t.aboutTitle),
        centerTitle: true,
        elevation: 0,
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
                  Text('v1.0.0', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(height: 32),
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
                borderRadius: BorderRadius.circular(8),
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
            _buildAqiIndicator(t.aqiGoodLabel, '0-50', t.aqiGoodDesc),
            _buildAqiIndicator(t.aqiModerateLabel, '51-100', t.aqiModerateDesc),
            _buildAqiIndicator(
                t.aqiSensitiveLabel, '101-150', t.aqiSensitiveDesc),
            _buildAqiIndicator(
                t.aqiUnhealthyLabel, '151-200', t.aqiUnhealthyDesc),
            _buildAqiIndicator(
                t.aqiVeryUnhealthyLabel, '201-300', t.aqiVeryUnhealthyDesc),
            _buildAqiIndicator(t.aqiHazardousLabel, '301+', t.aqiHazardousDesc),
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

  Widget _buildAqiIndicator(String level, String range, String description) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(level, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Text(
                range,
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
