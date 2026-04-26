/// Home Screen - Main navigation with tabs for Map, List, About

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/polling_service.dart';
import 'package:mobile/screens/map_screen.dart';
import 'package:mobile/screens/sensor_list_screen.dart';
import 'package:mobile/screens/about_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  late PollingService _pollingService;

  @override
  void initState() {
    super.initState();

    // Initialize polling service
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final sensorProvider = context.read<SensorProvider>();
      final locationProvider = context.read<LocationSearchProvider>();
      final mapProvider = context.read<MapViewProvider>();

      _pollingService = PollingService(
        sensorProvider: sensorProvider,
        locationSearchProvider: locationProvider,
        mapViewProvider: mapProvider,
      );

      // Fetch initial data and start polling
      sensorProvider.fetchLatestReadings();
      _pollingService.startPolling();
    });
  }

  @override
  void dispose() {
    _pollingService.stopPolling();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: const [MapScreen(), SensorListScreen(), AboutScreen()],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) {
          setState(() {
            _selectedIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.map), label: 'Map'),
          BottomNavigationBarItem(icon: Icon(Icons.list), label: 'List'),
          BottomNavigationBarItem(icon: Icon(Icons.info), label: 'About'),
        ],
      ),
    );
  }
}
