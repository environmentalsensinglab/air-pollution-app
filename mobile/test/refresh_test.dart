import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/core/providers/app_state.dart';
import 'package:mobile/core/services/api_client.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/sensor.dart';

/// Counts what the app asks the server for.
class CountingApi implements ApiClient {
  int sensorCalls = 0;
  int boxCalls = 0;

  @override
  Future<List<Sensor>> fetchLatestReadings() async {
    sensorCalls++;
    return [];
  }

  @override
  Future<List<PollingBox>> fetchBoxes() async {
    boxCalls++;
    return PollingBox.fallback;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('every refresh asks for the sensors, but the areas only on the first one', () async {
    final api = CountingApi();
    final provider = SensorProvider(apiClient: api);
    for (var i = 0; i < 5; i++) {
      await provider.fetchLatestReadings();
    }
    expect(api.sensorCalls, 5);
    expect(api.boxCalls, 1);
    expect(SensorProvider.boxesMaxAge, const Duration(minutes: 30));
  });
}
