// The app's tabs: Home, Map, Table, Graphs, Research (logged-in researchers
// and administrators; administrators open the admin pages from it) and About.
// At most six, so they fit a phone's bottom bar; wide screens get a side rail.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/auth/auth_provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/polling_service.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/dashboard_screen.dart';
import 'package:mobile/screens/map_screen.dart';
import 'package:mobile/screens/table_screen.dart';
import 'package:mobile/screens/graphs_screen.dart';
import 'package:mobile/screens/about_screen.dart';
import 'package:mobile/screens/research_screen.dart';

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
    final tabs = <(Widget, IconData, IconData, String)>[
      (const DashboardScreen(), Icons.home_outlined, Icons.home, t.navHome),
      (const MapScreen(), Icons.map_outlined, Icons.map, t.navMap),
      (const TableScreen(), Icons.table_chart_outlined, Icons.table_chart, t.navTable),
      (const GraphsScreen(), Icons.show_chart, Icons.show_chart, t.navGraphs),
      if (research)
        (const ResearchScreen(), Icons.science_outlined, Icons.science, t.navResearch),
      (const AboutScreen(), Icons.info_outline, Icons.info, t.navAbout),
    ];
    // After logging out on the Research tab, land on About (now one to the left).
    final index = _selectedIndex.clamp(0, tabs.length - 1);
    final body = IndexedStack(
      index: index,
      children: [for (final tab in tabs) tab.$1],
    );
    void select(int i) => setState(() => _selectedIndex = i);
    // Tablets in landscape and computers: a rail at the side leaves the
    // height to the content.
    if (MediaQuery.sizeOf(context).width >= 840) {
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              child: NavigationRail(
                selectedIndex: index,
                onDestinationSelected: select,
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (final tab in tabs)
                    NavigationRailDestination(
                      icon: Icon(tab.$2),
                      selectedIcon: Icon(tab.$3),
                      label: Text(tab.$4),
                    ),
                ],
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: index,
        type: BottomNavigationBarType.fixed,
        onTap: select,
        items: [
          for (final tab in tabs)
            BottomNavigationBarItem(
              icon: Icon(tab.$2),
              activeIcon: Icon(tab.$3),
              label: tab.$4,
            ),
        ],
      ),
    );
  }
}
