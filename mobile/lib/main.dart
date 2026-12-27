import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/providers/home_place.dart';
import 'package:mobile/core/theme/app_theme.dart';
import 'package:mobile/core/utils/stale_touches.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/account/link_password_screen.dart';
import 'package:mobile/screens/home_screen.dart';
import 'package:mobile/screens/legal_screen.dart';
import 'package:mobile/widgets/install_guide.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Addresses like /privacy instead of /#/privacy, so the legal pages can be
  // linked from the stores and from other sites.
  usePathUrlStrategy();
  // On the web the accessibility tree is otherwise built only after the user
  // finds a hidden "enable accessibility" button; screen reader users should
  // not have to.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
  if (kIsWeb) StaleTouchGuard().start();
  registerBundledLicenses(rootBundle.loadString);
  // Loaded before the first frame so a saved language never flashes English.
  final prefs = await SharedPreferences.getInstance();
  runApp(MyApp(prefs: prefs));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SensorProvider()),
        ChangeNotifierProvider(create: (_) => LocationSearchProvider()),
        ChangeNotifierProvider(create: (_) => MapViewProvider()),
        // The Home tab's place and the install banner: both kept on the
        // device only.
        ChangeNotifierProvider(create: (_) => HomePlaceProvider(prefs)),
        ChangeNotifierProvider(create: (_) => InstallHint(prefs)),
        // Staff and researcher login; a login from this browser tab is
        // brought back after a page reload.
        ChangeNotifierProvider(create: (_) => AuthProvider()..restore()),
        ChangeNotifierProvider(
          create: (_) => LocaleProvider(
            prefs,
            deviceLocale: WidgetsBinding.instance.platformDispatcher.locale,
          ),
        ),
      ],
      child: Consumer<LocaleProvider>(
        builder: (context, localeProvider, _) {
          return MaterialApp(
            title: 'Air Quality Monitor',
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: ThemeMode.system,
            locale: localeProvider.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            // Named pages: the browser address decides which one opens first.
            onGenerateRoute: (settings) => MaterialPageRoute(
              settings: settings,
              builder: (_) => pageFor(settings.name),
            ),
            debugShowCheckedModeBanner: false,
          );
        },
      ),
    );
  }
}

/// The page for a web address such as "/privacy" or "/invite?token=...".
/// An unknown address shows the app instead of an error page.
Widget pageFor(String? name) {
  final uri = Uri.tryParse(name ?? '/') ?? Uri(path: '/');
  final token = uri.queryParameters['token'] ?? '';
  switch (uri.path) {
    case '/privacy':
      return const LegalScreen(page: LegalPage.privacy);
    case '/terms':
      return const LegalScreen(page: LegalPage.terms);
    case '/accessibility':
      return const LegalScreen(page: LegalPage.accessibility);
    case '/licenses':
      return const LicensesScreen();
    // Links in invitation and password-reset emails.
    case '/invite':
      return LinkPasswordScreen(purpose: LinkPurpose.invitation, token: token);
    case '/reset-password':
      return LinkPasswordScreen(purpose: LinkPurpose.reset, token: token);
    default:
      return const HomeScreen();
  }
}
