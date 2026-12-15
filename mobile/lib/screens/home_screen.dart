// Home Screen - Main navigation with tabs for Map, Sensors, Table, Graphs,
// Research (logged-in researchers and administrators), Admin (administrators)
// and About

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/polling_service.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/map_screen.dart';
import 'package:mobile/screens/sensor_list_screen.dart';
import 'package:mobile/screens/table_screen.dart';
import 'package:mobile/screens/graphs_screen.dart';
import 'package:mobile/screens/about_screen.dart';
import 'package:mobile/screens/research_screen.dart';
import 'package:mobile/screens/admin/admin_home_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  late final PollingService _pollingService;

  @override
  void initState() {
    super.initState();
    _pollingService = PollingService(context.read<SensorProvider>());
    WidgetsBinding.instance.addObserver(this);
    // start() fetches immediately, then keeps polling.
    WidgetsBinding.instance.addPostFrameCallback((_) => _pollingService.start());
  }

  /// Don't poll while the app is in the background (saves battery/data on
  /// phones); refresh immediately when the user comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _pollingService.start();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pollingService.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollingService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final role = context.select<AuthProvider, String?>((a) => a.isLoggedIn ? a.account?.role : null);
    final research = role == 'researcher' || role == 'admin';
    final admin = role == 'admin';
    final tabs = <(Widget, BottomNavigationBarItem)>[
      (const MapScreen(), BottomNavigationBarItem(icon: const Icon(Icons.map), label: t.navMap)),
      (const SensorListScreen(),
          BottomNavigationBarItem(icon: const Icon(Icons.sensors), label: t.navList)),
      (const TableScreen(),
          BottomNavigationBarItem(icon: const Icon(Icons.table_chart), label: t.navTable)),
      (const GraphsScreen(),
          BottomNavigationBarItem(icon: const Icon(Icons.show_chart), label: t.navGraphs)),
      if (research)
        (const ResearchScreen(),
            BottomNavigationBarItem(icon: const Icon(Icons.science_outlined), label: t.navResearch)),
      if (admin)
        (const AdminHomeScreen(),
            BottomNavigationBarItem(icon: const Icon(Icons.admin_panel_settings_outlined), label: t.navAdmin)),
      (const AboutScreen(), BottomNavigationBarItem(icon: const Icon(Icons.info), label: t.navAbout)),
    ];
    // After logging out on the Research tab, land on About (now one to the left).
    final index = _selectedIndex.clamp(0, tabs.length - 1);
    return Scaffold(
      body: IndexedStack(
        index: index,
        children: [for (final tab in tabs) tab.$1],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: index,
        type: BottomNavigationBarType.fixed,
        onTap: (i) => setState(() => _selectedIndex = i),
        items: [for (final tab in tabs) tab.$2],
      ),
    );
  }
}
