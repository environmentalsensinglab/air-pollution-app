/// Polling Service - Automatically fetches fresh sensor data at intervals

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:mobile/core/config/constants.dart';
import 'package:mobile/core/providers/app_state.dart';

class PollingService {
  PollingService(this.sensorProvider);

  final SensorProvider sensorProvider;
  Timer? _timer;

  bool get isPolling => _timer != null;

  /// Fetch immediately, then every [AppConstants.pollingInterval].
  /// Always fetches ALL sensors (not the current search bbox): searching a
  /// street with no sensors would otherwise clear the map on every poll.
  void start() {
    if (isPolling) return;
    sensorProvider.fetchLatestReadings();
    _timer = Timer.periodic(
      AppConstants.pollingInterval,
      (_) => sensorProvider.fetchLatestReadings(),
    );
    debugPrint('Polling started');
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }
}
