import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/home_screen.dart';
import 'package:mobile/screens/legal_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Addresses like /privacy instead of /#/privacy, so the legal pages can be
  // linked from the stores and from other sites.
  usePathUrlStrategy();
  // On the web the accessibility tree is otherwise built only after the user
  // finds a hidden "enable accessibility" button; screen reader users should
  // not have to.
  if (kIsWeb) SemanticsBinding.instance.ensureSemantics();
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
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.blue,
                brightness: Brightness.light,
              ),
              fontFamilyFallback: const ['NotoSansHebrew'],
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.blue,
                brightness: Brightness.dark,
              ),
              fontFamilyFallback: const ['NotoSansHebrew'],
            ),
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
            routes: {
              '/': (_) => const HomeScreen(),
              '/privacy': (_) => const LegalScreen(page: LegalPage.privacy),
              '/terms': (_) => const LegalScreen(page: LegalPage.terms),
              '/accessibility': (_) =>
                  const LegalScreen(page: LegalPage.accessibility),
              '/licenses': (_) => const LicensesScreen(),
            },
            // Unknown address: show the app instead of an error page.
            onUnknownRoute: (_) =>
                MaterialPageRoute(builder: (_) => const HomeScreen()),
            debugShowCheckedModeBanner: false,
          );
        },
      ),
    );
  }
}
