import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/models/reading.dart';

void main() {
  group('Reading.fromJson', () {
    test('parses the snake_case shape served by /sensors/with-readings', () {
      final r = Reading.fromJson({
        'id': 'r1',
        'sensor_id': 's1',
        'timestamp': '2026-10-06T12:00:00+00:00',
        'pm2_5': 12.8,
        'pm2_5_a': 13.45,
        'pm2_5_b': 12.19,
        'pm2_5_atm': 12.8,
        'pm2_5_cf_1': 12.8,
        'pm2_5_corrected': 7.63,
        'pm10_0': 15.1,
        'aqi_value': 58.0,
        'aqi_category': 'Moderate',
        'aqi_color': '#FFFF00',
        'temperature_c': 28.9,
        'humidity': 56,
        'health_status': 'ok',
      });
      expect(r.pm25, 12.8);
      expect(r.pm25A, 13.45);
      expect(r.pm25Corrected, 7.63);
      expect(r.aqiValue, 58);
      expect(r.aqiCategory, 'Moderate');
      expect(r.humidity, 56.0);
      expect(r.timestamp.isUtc, isTrue);
    });

    test('parses the dotted-alias shape served by the readings endpoints', () {
      final r = Reading.fromJson({
        'id': 'r1',
        'sensor_id': 's1',
        'timestamp': '2026-10-06T12:00:00+00:00',
        'pm2.5': 9.5,
        'pm2.5_atm_a': 9.0,
        'pm10.0': 11.0,
        'aqi_value': 52,
      });
      expect(r.pm25, 9.5);
      expect(r.pm25A, 9.0);
      expect(r.pm10, 11.0);
    });

    test('falls back to safe defaults for missing fields', () {
      final r = Reading.fromJson({'timestamp': '2026-10-06T12:00:00Z'});
      expect(r.pm25, 0);
      expect(r.aqiCategory, 'Unknown');
      expect(r.healthStatus, 'ok');
    });
  });

  group('Reading health', () {
    Reading withStatus(String s) => Reading.fromJson(
        {'timestamp': '2026-10-06T12:00:00Z', 'health_status': s});

    test('stale and offline sensors are excluded from the heatmap', () {
      expect(withStatus('stale').isUnhealthy, isTrue);
      expect(withStatus('offline').isUnhealthy, isTrue);
      expect(withStatus('degraded').isUnhealthy, isFalse);
      expect(withStatus('ok').isUnhealthy, isFalse);
    });
  });

  group('AppLocalizations.updatedAgo', () {
    test('formats English and Hebrew', () {
      final now = DateTime.now();
      final en = AppLocalizations(const Locale('en'));
      final he = AppLocalizations(const Locale('he'));
      expect(en.updatedAgo(now), 'Updated just now');
      expect(en.updatedAgo(now.subtract(const Duration(minutes: 7))),
          'Updated 7 min ago');
      expect(he.updatedAgo(now.subtract(const Duration(minutes: 7))),
          'עודכן לפני 7 דק׳');
    });
  });
}
