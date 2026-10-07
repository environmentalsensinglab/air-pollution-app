// Home Screen - Main navigation with tabs for Map, Sensors, Table, Graphs, About

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/polling_service.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/screens/map_screen.dart';
import 'package:mobile/screens/sensor_list_screen.dart';
import 'package:mobile/screens/table_screen.dart';
import 'package:mobile/screens/graphs_screen.dart';
import 'package:mobile/screens/about_screen.dart';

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
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          MapScreen(),
          SensorListScreen(),
          TableScreen(),
          GraphsScreen(),
          AboutScreen(),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        type: BottomNavigationBarType.fixed,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        items: [
          BottomNavigationBarItem(
              icon: const Icon(Icons.map), label: t.navMap),
          BottomNavigationBarItem(
              icon: const Icon(Icons.sensors), label: t.navList),
          BottomNavigationBarItem(
              icon: const Icon(Icons.table_chart), label: t.navTable),
          BottomNavigationBarItem(
              icon: const Icon(Icons.show_chart), label: t.navGraphs),
          BottomNavigationBarItem(
              icon: const Icon(Icons.info), label: t.navAbout),
        ],
      ),
    );
  }
}
