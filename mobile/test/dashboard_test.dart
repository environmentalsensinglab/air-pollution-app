import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobile/core/providers/home_place.dart';
import 'package:mobile/core/utils/browser_types.dart';
import 'package:mobile/core/utils/color_scales.dart';
import 'package:mobile/core/utils/dashboard.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/aggregate.dart';
import 'package:mobile/models/polling_box.dart';
import 'package:mobile/models/reading.dart';
import 'package:mobile/models/sensor.dart';
import 'package:mobile/screens/graphs_screen.dart';
import 'package:mobile/widgets/install_guide.dart';

Sensor sensor(String id, double lat, double lon, {double pm = 10, String status = 'ok', double? temp, double? rh}) =>
    Sensor(
      id: id,
      providerSensorId: id.hashCode,
      name: 'Sensor $id',
      latitude: lat,
      longitude: lon,
      isActive: true,
      boxIds: const ['box'],
      latestReading: Reading(
        id: 'r$id',
        sensorId: id,
        timestamp: DateTime.now().subtract(const Duration(minutes: 2)),
        pm25: pm,
        aqiValue: aqiFromPm25(pm).round(),
        aqiCategory: 'Good',
        aqiColor: '#00E400',
        temperatureCelsius: temp,
        humidity: rh,
        healthStatus: status,
      ),
    );

const box = PollingBox(id: 'box', name: "Modi'in", north: 31.93, south: 31.87, east: 35.05, west: 34.97);

void main() {
  group('distance and areas', () {
    test('one degree of latitude is about 111 km', () {
      expect(distanceMeters(31, 35, 32, 35), closeTo(111195, 200));
      expect(distanceMeters(31.9, 35.0, 31.9, 35.0), 0);
    });

    test('a point outside every area has no area', () {
      expect(boxContaining([box], 31.90, 35.00), box);
      expect(boxContaining([box], 32.08, 34.78), isNull); // Tel Aviv
    });
  });

  group('the air at a place', () {
    final a = sensor('a', 31.90, 35.00, pm: 10, temp: 20, rh: 50);
    final b = sensor('b', 31.90, 35.02, pm: 30, temp: 24, rh: 60);
    final broken = sensor('x', 31.9001, 35.0001, pm: 400, status: 'unreliable');

    test('on top of a sensor the value is that sensor', () {
      final now = estimateAtPoint([a, b], 31.90, 35.00)!;
      expect(now.pm25, closeTo(10, 0.001));
      expect(now.aqi, aqiFromPm25(10).round());
    });

    test('between two sensors the blend lies between them, and AQI comes from the blend', () {
      final now = estimateAtPoint([a, b], 31.90, 35.01)!;
      expect(now.pm25, inExclusiveRange(10, 30));
      expect(now.aqi, aqiFromPm25(now.pm25).round());
      expect(now.temperature, inExclusiveRange(20, 24));
      expect(now.sensorCount, 2);
    });

    test('unreliable sensors are left out, as on the map', () {
      final now = estimateAtPoint([a, b, broken], 31.9001, 35.0001)!;
      expect(now.pm25, lessThan(30));
      expect(estimateAtPoint([broken], 31.9, 35.0), isNull);
    });

    test('a followed sensor is its own reading, or nothing when it is not trustworthy', () {
      expect(estimateAtSensor(b)!.pm25, 30);
      expect(estimateAtSensor(broken), isNull);
    });

    test('the whole area is the mean of its working sensors', () {
      final now = estimateForArea([a, b, broken])!;
      expect(now.pm25, 20);
      expect(now.sensorCount, 2);
    });

    test('nearest sensors come nearest first', () {
      final near = nearestSensors([b, a], 31.90, 35.001, count: 2);
      expect(near.map((n) => n.sensor.id), ['a', 'b']);
      expect(near.first.meters, lessThan(near.last.meters));
    });
  });

  group('history at the place', () {
    final a = sensor('a', 31.90, 35.00);
    final b = sensor('b', 31.90, 35.02);
    // Two sensors, one hour: 10 and 30. One more hour from sensor a only.
    final h1 = DateTime.utc(2026, 12, 10, 15);
    final h2 = DateTime.utc(2026, 12, 10, 16);
    final result = AggregateResult('1h', {
      'a': AggregateSeries([h1, h2], {'pm2_5': [10, 12]}, [12, 12]),
      'b': AggregateSeries([h1], {'pm2_5': [30]}, [12]),
    });

    test('each hour is blended at the point from the sensors that reported', () {
      final hourly = hourlyAtPlace(result, {'a': a, 'b': b}, lat: 31.90, lon: 35.01);
      expect(hourly[h1], inExclusiveRange(10, 30));
      expect(hourly[h2], 12);
    });

    test('without a point it is the plain mean', () {
      final hourly = hourlyAtPlace(result, {'a': a, 'b': b});
      expect(hourly[h1], 20);
    });

    test('the mean is taken of PM2.5, then turned into AQI', () {
      expect(aqiOfMean([5.0, 35.4]), aqiFromPm25(20.2).round());
      expect(aqiOfMean([]), isNull);
    });

    test('this hour on the past days: oldest first, today left out', () {
      final now = DateTime(2026, 12, 16, 17, 20);
      final hourly = <DateTime, double>{
        for (var d = 1; d <= 7; d++) DateTime(2026, 12, 16 - d, 17).toUtc(): d.toDouble(),
        DateTime(2026, 12, 16, 17).toUtc(): 99, // today: not over yet
      };
      final days = hourOnPastDays(hourly, 17, 7, now);
      expect(days.length, 7);
      expect(days.first.day, DateTime(2026, 12, 9));
      expect(days.last.day, DateTime(2026, 12, 15));
      expect(days.map((d) => d.pm25), [7, 6, 5, 4, 3, 2, 1]);
    });

    test('today so far keeps only today', () {
      final now = DateTime(2026, 12, 16, 10);
      final hourly = {
        DateTime(2026, 12, 16, 8).toUtc(): 5.0,
        DateTime(2026, 12, 15, 23).toUtc(): 50.0,
      };
      expect(todaySoFar(hourly, now), {8: 5.0});
    });
  });

  group('an unusual day', () {
    test('one smoky day among ordinary ones stands out', () {
      expect(unusualDay([10, 11, 9, 12, 10, 60, 11]), 5);
    });

    test('ordinary variation is never called unusual', () {
      expect(unusualDay([10, 14, 9, 12, 16, 11, 13]), isNull);
      // All equal but one a little higher: under the 1 µg/m³ floor.
      expect(unusualDay([10, 10, 10, 10, 10.5]), isNull);
    });

    test('needs at least four days with data, and skips days without', () {
      expect(unusualDay([10, 60, 11]), isNull);
      expect(unusualDay([10, null, 11, 9, null, 80]), 5);
    });
  });

  group('the saved place', () {
    test('is kept on the device and read back', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final p = HomePlaceProvider(prefs);
      expect(p.place, isNull);
      p.save(HomePlace.fromLocation(31.912345678, 35.0098765, 'My location'));
      final again = HomePlaceProvider(prefs);
      expect(again.place!.source, PlaceSource.location);
      // A device location is rounded to about 10 m before it is stored.
      expect(again.place!.lat, 31.9123);
      expect(again.place!.lon, 35.0099);
      expect(jsonDecode(prefs.getString('home_place')!)['lat'], 31.9123);
    });

    test('a followed sensor keeps its id; forgetting removes everything', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final p = HomePlaceProvider(prefs)
        ..save(const HomePlace(source: PlaceSource.sensor, lat: 31.9, lon: 35, label: 'S', sensorId: 'abc'));
      expect(HomePlaceProvider(prefs).place!.sensorId, 'abc');
      p.clear();
      expect(prefs.getString('home_place'), isNull);
      expect(HomePlaceProvider(prefs).place, isNull);
    });

    test('a damaged entry is ignored', () async {
      SharedPreferences.setMockInitialValues({'home_place': '{not json'});
      final prefs = await SharedPreferences.getInstance();
      expect(HomePlaceProvider(prefs).place, isNull);
    });
  });

  group('install guide', () {
    test('the device and browser are guessed from the user agent', () {
      const iphoneSafari =
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1';
      const iphoneChrome =
          'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/131.0 Mobile/15E148 Safari/604.1';
      const androidChrome =
          'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36';
      const samsung =
          'Mozilla/5.0 (Linux; Android 14; SM-S911B) AppleWebKit/537.36 (KHTML, like Gecko) SamsungBrowser/26.0 Chrome/122.0 Mobile Safari/537.36';
      const macSafari =
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15';
      expect(guessPlatform(iphoneSafari), (device: DeviceKind.iphone, browser: BrowserKind.safari));
      expect(guessPlatform(iphoneChrome), (device: DeviceKind.iphone, browser: BrowserKind.chrome));
      expect(guessPlatform(androidChrome), (device: DeviceKind.android, browser: BrowserKind.chrome));
      expect(guessPlatform(samsung), (device: DeviceKind.android, browser: BrowserKind.other));
      expect(guessPlatform(macSafari), (device: DeviceKind.other, browser: BrowserKind.safari));
    });

    test('every device and browser pair has steps in both languages', () {
      for (final lang in ['en', 'he']) {
        final t = AppLocalizations(Locale(lang));
        for (final d in DeviceKind.values) {
          for (final b in BrowserKind.values) {
            final steps = installSteps(t, d, b);
            expect(steps, isNotEmpty);
            expect(steps.every((s) => s.trim().isNotEmpty), isTrue);
          }
        }
      }
      final en = AppLocalizations(const Locale('en'));
      expect(installSteps(en, DeviceKind.iphone, BrowserKind.safari).last, en.iosAdd);
    });

    test('the banner shows only in a browser, not once installed, until hidden', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      expect(InstallHint(prefs, inBrowser: false, installed: false).showBanner, isFalse);
      expect(InstallHint(prefs, inBrowser: true, installed: true).showBanner, isFalse);
      final hint = InstallHint(prefs, inBrowser: true, installed: false);
      expect(hint.showBanner, isTrue);
      hint.hide();
      expect(InstallHint(prefs, inBrowser: true, installed: false).showBanner, isFalse);
    });
  });

  test('the graph values box moves right only while the pointer is under it', () {
    expect(hoverBoxOnRight(pointerX: 100, boxLeft: 62, boxWidth: 200), isTrue);
    expect(hoverBoxOnRight(pointerX: 270, boxLeft: 62, boxWidth: 200), isTrue);
    expect(hoverBoxOnRight(pointerX: 300, boxLeft: 62, boxWidth: 200), isFalse);
  });
}
