// "Add to home screen": a banner on the Home tab (in a phone or computer
// browser, not once installed) and a guide that first asks which device and
// browser are in use, then shows those steps. Chrome and Edge on Android can
// install directly; their own dialog is offered when the browser allows it.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/browser.dart' as browser;
import 'package:mobile/l10n/app_localizations.dart';

/// Whether to offer the banner: in a browser, not installed, not hidden.
class InstallHint extends ChangeNotifier {
  InstallHint(this._prefs, {bool? inBrowser, bool? installed})
    : _inBrowser = inBrowser ?? browser.isBrowser,
      _installed = installed ?? browser.isInstalledApp,
      _hidden = _prefs.getBool(_key) ?? false;

  static const _key = 'install_hint_hidden';
  final SharedPreferences _prefs;
  final bool _inBrowser;
  final bool _installed;
  bool _hidden;

  bool get available => _inBrowser && !_installed;
  bool get showBanner => available && !_hidden;

  void hide() {
    _hidden = true;
    _prefs.setBool(_key, true);
    notifyListeners();
  }
}

/// The steps for a device and browser.
List<String> installSteps(
  AppLocalizations t,
  browser.DeviceKind device,
  browser.BrowserKind kind,
) {
  switch (device) {
    case browser.DeviceKind.iphone:
      return switch (kind) {
        browser.BrowserKind.safari => [t.iosSafari1, t.iosSafari2, t.iosAdd],
        browser.BrowserKind.chrome => [t.iosChrome1, t.iosChrome2, t.iosAdd],
        browser.BrowserKind.other => [t.iosOther],
      };
    case browser.DeviceKind.android:
      return switch (kind) {
        browser.BrowserKind.chrome => [
          t.androidChrome1,
          t.androidChrome2,
          t.androidChrome3,
        ],
        browser.BrowserKind.safari => [t.androidSafari],
        browser.BrowserKind.other => [
          t.androidOther1,
          t.androidOther2,
          t.androidOther3,
        ],
      };
    case browser.DeviceKind.other:
      return switch (kind) {
        browser.BrowserKind.chrome => [t.desktopChrome],
        browser.BrowserKind.safari => [t.desktopSafari],
        browser.BrowserKind.other => [t.desktopOther],
      };
  }
}

Future<void> showInstallGuide(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const InstallGuide(),
  );
}

class InstallGuide extends StatefulWidget {
  const InstallGuide({super.key, this.userAgent, this.canPrompt});

  /// For tests.
  final String? userAgent;
  final bool? canPrompt;

  @override
  State<InstallGuide> createState() => _InstallGuideState();
}

class _InstallGuideState extends State<InstallGuide> {
  late browser.DeviceKind _device;
  late browser.BrowserKind _browser;

  @override
  void initState() {
    super.initState();
    final guess = browser.guessPlatform(widget.userAgent ?? browser.userAgent);
    _device = guess.device;
    _browser = guess.browser;
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final canPrompt =
        (widget.canPrompt ?? browser.canPromptInstall) &&
        _device != browser.DeviceKind.iphone;
    final steps = installSteps(t, _device, _browser);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(t.installTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(
            t.installIntro,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text(t.installWhichDevice, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          _Choice<browser.DeviceKind>(
            value: _device,
            options: {
              browser.DeviceKind.iphone: t.deviceIphone,
              browser.DeviceKind.android: t.deviceAndroid,
              browser.DeviceKind.other: t.deviceOther,
            },
            onChanged: (v) => setState(() => _device = v),
          ),
          const SizedBox(height: 12),
          Text(t.installWhichBrowser, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          _Choice<browser.BrowserKind>(
            value: _browser,
            options: {
              browser.BrowserKind.safari: 'Safari',
              browser.BrowserKind.chrome: 'Chrome',
              browser.BrowserKind.other: t.browserOther,
            },
            onChanged: (v) => setState(() => _browser = v),
          ),
          const SizedBox(height: 16),
          if (canPrompt) ...[
            Text(t.androidReady),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: const ButtonStyle(
                minimumSize: WidgetStatePropertyAll(Size.fromHeight(48)),
              ),
              icon: const Icon(Icons.install_mobile),
              label: Text(t.installNow),
              onPressed: () async {
                final accepted = await browser.promptInstall();
                if (!context.mounted) return;
                if (accepted) {
                  context.read<InstallHint>().hide();
                  Navigator.of(context).pop();
                }
              },
            ),
            const SizedBox(height: 16),
          ],
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  border: Border.all(color: theme.dividerColor),
                  borderRadius: kBorderRadius,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (steps.length > 1) ...[
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: kBorderRadius,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Expanded(child: Text(steps[i])),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              TextButton(
                onPressed: () {
                  context.read<InstallHint>().hide();
                  Navigator.of(context).pop();
                },
                child: Text(t.installDontShow),
              ),
              FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t.installDone),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A row of choices that wraps on narrow screens (a segmented button
/// overflows at large text sizes).
class _Choice<T> extends StatelessWidget {
  const _Choice({
    required this.value,
    required this.options,
    required this.onChanged,
  });
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final e in options.entries)
          ChoiceChip(
            label: Text(e.value),
            selected: e.key == value,
            onSelected: (_) => onChanged(e.key),
          ),
      ],
    );
  }
}

/// The Home tab's banner.
class InstallBanner extends StatelessWidget {
  const InstallBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: kBorderRadius,
      ),
      child: Row(
        children: [
          Icon(
            Icons.add_to_home_screen,
            color: theme.colorScheme.onPrimaryContainer,
          ),
          const SizedBox(width: 10),
          // The button goes under the sentence when both don't fit.
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    t.installBannerTitle,
                    style: TextStyle(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => showInstallGuide(context),
                  child: Text(t.installButton),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: t.installHide,
            icon: const Icon(Icons.close),
            onPressed: () => context.read<InstallHint>().hide(),
          ),
        ],
      ),
    );
  }
}
