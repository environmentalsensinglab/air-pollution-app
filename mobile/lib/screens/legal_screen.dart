// Privacy policy, terms of use and accessibility statement: one reader screen
// for any LegalDocument, plus the licenses and attribution page. Reachable from
// About and by address (/privacy, /terms, /accessibility, /licenses), which the
// stores and the accessibility rules require to be linkable.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/config/organization.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/l10n/legal_texts.dart';

enum LegalPage { privacy, terms, accessibility }

/// Back button that also works when the page was opened directly by address
/// (there is nothing to go back to): then it leads to the app's home.
Widget _backButton(BuildContext context, String tooltip) {
  return IconButton(
    tooltip: tooltip,
    icon: const BackButtonIcon(),
    onPressed: () {
      final navigator = Navigator.of(context);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        navigator.pushReplacementNamed('/');
      }
    },
  );
}

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.page});
  final LegalPage page;

  LegalDocument _document(String lang) {
    const info = OrganizationInfo.fromBuild;
    switch (page) {
      case LegalPage.privacy:
        return privacyPolicy(lang, info);
      case LegalPage.terms:
        return termsOfUse(lang, info);
      case LegalPage.accessibility:
        return accessibilityStatement(lang, info);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final doc = _document(Localizations.localeOf(context).languageCode);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: _backButton(context, t.backToApp),
        title: Text(doc.title),
        actions: [
          IconButton(
            tooltip: t.language,
            icon: const Icon(Icons.translate),
            onPressed: () => context.read<LocaleProvider>().toggle(),
          ),
        ],
      ),
      body: SelectionArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(doc.title, style: theme.textTheme.headlineSmall),
                  ),
                  const SizedBox(height: 4),
                  Text('${t.lastUpdated}: ${doc.updated}',
                      style: theme.textTheme.bodySmall),
                  if (doc.draftNotice != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        border: Border.all(color: theme.colorScheme.error),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(doc.draftNotice!,
                          style: TextStyle(color: theme.colorScheme.error)),
                    ),
                  ],
                  for (final section in doc.sections) ...[
                    const SizedBox(height: 20),
                    Semantics(
                      header: true,
                      child: Text(section.heading,
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold)),
                    ),
                    for (final p in section.paragraphs)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(p, style: theme.textTheme.bodyMedium),
                      ),
                    for (final b in section.bullets)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('•  '),
                            Expanded(
                                child: Text(b, style: theme.textTheme.bodyMedium)),
                          ],
                        ),
                      ),
                  ],
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LicensesScreen extends StatelessWidget {
  const LicensesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    Widget item(String title, String body) => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(body, style: theme.textTheme.bodyMedium),
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(
        leading: _backButton(context, t.backToApp),
        title: Text(t.licensesTitle),
      ),
      body: SelectionArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text(t.licensesTitle, style: theme.textTheme.headlineSmall),
                  ),
                  item(t.licDataTitle, t.licData),
                  item(t.licMapsTitle, t.licMaps),
                  item(t.licFontsTitle, t.licFonts),
                  item(t.licIconsTitle, t.licIcons),
                  item(t.licCodeTitle, t.licCode),
                  const SizedBox(height: 24),
                  FilledButton.tonal(
                    onPressed: () => showLicensePage(
                      context: context,
                      applicationName: t.aboutAppName,
                    ),
                    child: Text(t.openSourceLicenses),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Registers the font licenses so they appear in the open source license list.
Future<void> registerBundledLicenses(Future<String> Function(String) load) async {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      ['Rubik'],
      await load('assets/fonts/rubik/OFL.txt'),
    );
    yield LicenseEntryWithLineBreaks(
      ['Noto Sans', 'Noto Sans Math', 'Noto Sans Symbols 2'],
      await load('assets/fonts/noto/OFL.txt'),
    );
  });
}

/// Kept so non-web builds compile without the web-only imports used in main.
bool get isWeb => kIsWeb;
