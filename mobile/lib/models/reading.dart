// Reading model - represents a single air quality reading from a sensor.
//
// Tolerates two key styles because the backend serves readings from two
// shapes: the hand-built map serializer uses snake_case ("pm2_5"), while the
// auto-generated ReadingRead schema serializes with dotted aliases ("pm2.5").
// _num looks up whichever key is present.

class Reading {
  final String id;
  final String sensorId;
  final DateTime timestamp;

  // PM2.5: averaged + per channel. pm25 is the latest real-time reading (the
  // "Now" value in PurpleAir's sensor popup); pm25TenMin / aqi10Min are
  // PurpleAir's 10-minute average, shown as a secondary value. pm25Corrected
  // is separate diagnostic-only data.
  final double pm25;
  final double? pm25TenMin;
  final int? aqi10Min;
  final double? pm25A;
  final double? pm25B;
  final double? pm25Atm; // raw, uncorrected atm average (for diagnostics)
  final double? pm25Cf1;
  final double? pm25Corrected;

  // PM10 / PM1
  final double? pm10; // averaged
  final double? pm10A;
  final double? pm10B;
  final double? pm1;

  final int aqiValue; // 0-500 scale
  final String aqiCategory; // "Good", "Moderate", "Unhealthy", etc.
  final String aqiColor; // Hex color code for AQI level

  // Weather: averaged + per channel
  final double? temperatureCelsius;
  final double? temperatureA;
  final double? temperatureB;
  final double? humidity;
  final double? humidityA;
  final double? humidityB;
  final double? pressure;

  final bool channelDisagreement;
  final String channelAStatus; // "healthy", "error", "offline"
  final String channelBStatus;
  final double? confidence;

  // Overall anomaly flag: "ok" | "degraded" | "unreliable" | "stale" | "offline"
  final String healthStatus;
  final String? healthReason;

  /// Structured reasons ({code, ...params}) the app translates itself.
  final List<Map<String, dynamic>> healthReasons;

  /// Measures on which this sensor differs from the sensors around it (worked
  /// out in the app, see `outliers.dart`).
  final Set<SensorParameter> differs;

  Reading({
    required this.id,
    required this.sensorId,
    required this.timestamp,
    required this.pm25,
    this.pm25TenMin,
    this.aqi10Min,
    this.pm25A,
    this.pm25B,
    this.pm25Atm,
    this.pm25Cf1,
    this.pm25Corrected,
    this.pm10,
    this.pm10A,
    this.pm10B,
    this.pm1,
    required this.aqiValue,
    required this.aqiCategory,
    required this.aqiColor,
    this.temperatureCelsius,
    this.temperatureA,
    this.temperatureB,
    this.humidity,
    this.humidityA,
    this.humidityB,
    this.pressure,
    this.channelDisagreement = false,
    this.channelAStatus = 'healthy',
    this.channelBStatus = 'healthy',
    this.confidence,
    this.healthStatus = 'ok',
    this.healthReason,
    this.healthReasons = const [],
    this.differs = const {},
  });

  /// Read a numeric value from the first key present (handles both key styles).
  static double? _num(Map<String, dynamic> json, List<String> keys) {
    for (final k in keys) {
      final v = json[k];
      if (v is num) return v.toDouble();
    }
    return null;
  }

  factory Reading.fromJson(Map<String, dynamic> json) {
    return Reading(
      id: json['id'] as String? ?? 'unknown',
      sensorId: json['sensor_id'] as String? ?? 'unknown',
      timestamp: DateTime.parse(json['timestamp'] as String),
      pm25: _num(json, ['pm2_5', 'pm2.5']) ?? 0,
      pm25TenMin: _num(json, ['pm2_5_10min', 'pm2.5_10minute']),
      aqi10Min: _num(json, ['aqi_10min'])?.toInt(),
      pm25A: _num(json, ['pm2_5_a', 'pm2.5_atm_a']),
      pm25B: _num(json, ['pm2_5_b', 'pm2.5_atm_b']),
      pm25Atm: _num(json, ['pm2_5_atm']),
      pm25Cf1: _num(json, ['pm2_5_cf_1', 'pm2.5_cf_1']),
      pm25Corrected: _num(json, ['pm2_5_corrected']),
      pm10: _num(json, ['pm10_0', 'pm10.0']),
      pm10A: _num(json, ['pm10_0_a', 'pm10.0_atm_a']),
      pm10B: _num(json, ['pm10_0_b', 'pm10.0_atm_b']),
      pm1: _num(json, ['pm1_0', 'pm1.0']),
      aqiValue: (_num(json, ['aqi_value']) ?? 0).toInt(),
      aqiCategory: json['aqi_category'] as String? ?? 'Unknown',
      aqiColor: json['aqi_color'] as String? ?? '#808080',
      temperatureCelsius: _num(json, ['temperature_c']),
      temperatureA: _num(json, ['temperature_a']),
      temperatureB: _num(json, ['temperature_b']),
      humidity: _num(json, ['humidity']),
      humidityA: _num(json, ['humidity_a']),
      humidityB: _num(json, ['humidity_b']),
      pressure: _num(json, ['pressure']),
      channelDisagreement: json['channel_disagreement'] as bool? ?? false,
      channelAStatus: json['channel_a_status'] as String? ?? 'healthy',
      channelBStatus: json['channel_b_status'] as String? ?? 'healthy',
      confidence: _num(json, ['confidence']),
      healthStatus: json['health_status'] as String? ?? 'ok',
      healthReason: json['health_reason'] as String?,
      healthReasons: (json['health_reasons'] as List<dynamic>? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'sensor_id': sensorId,
        'timestamp': timestamp.toIso8601String(),
        'pm2_5': pm25,
        'pm2_5_a': pm25A,
        'pm2_5_b': pm25B,
        'pm10_0': pm10,
        'aqi_value': aqiValue,
        'aqi_category': aqiCategory,
        'aqi_color': aqiColor,
        'temperature_c': temperatureCelsius,
        'humidity': humidity,
        'pressure': pressure,
        'channel_disagreement': channelDisagreement,
        'channel_a_status': channelAStatus,
        'channel_b_status': channelBStatus,
        'health_status': healthStatus,
        'health_reason': healthReason,
      };

  Reading withDiffers(Set<SensorParameter> differs) => Reading(
        id: id,
        sensorId: sensorId,
        timestamp: timestamp,
        pm25: pm25,
        pm25TenMin: pm25TenMin,
        aqi10Min: aqi10Min,
        pm25A: pm25A,
        pm25B: pm25B,
        pm25Atm: pm25Atm,
        pm25Cf1: pm25Cf1,
        pm25Corrected: pm25Corrected,
        pm10: pm10,
        pm10A: pm10A,
        pm10B: pm10B,
        pm1: pm1,
        aqiValue: aqiValue,
        aqiCategory: aqiCategory,
        aqiColor: aqiColor,
        temperatureCelsius: temperatureCelsius,
        temperatureA: temperatureA,
        temperatureB: temperatureB,
        humidity: humidity,
        humidityA: humidityA,
        humidityB: humidityB,
        pressure: pressure,
        channelDisagreement: channelDisagreement,
        channelAStatus: channelAStatus,
        channelBStatus: channelBStatus,
        confidence: confidence,
        healthStatus: healthStatus,
        healthReason: healthReason,
        healthReasons: healthReasons,
        differs: differs,
      );

  /// True when the sensor's data should not be trusted for map coloring.
  bool get isUnhealthy =>
      healthStatus == 'offline' ||
      healthStatus == 'stale' ||
      healthStatus == 'unreliable';

  /// Minutes since this reading was reported.
  int get ageMinutes => DateTime.now().difference(timestamp).inMinutes;

  /// Return the numeric value for a given coloring parameter.
  double? valueFor(SensorParameter p) {
    switch (p) {
      case SensorParameter.aqi:
        return aqiValue.toDouble();
      case SensorParameter.pm25:
        return pm25;
      case SensorParameter.pm10:
        return pm10;
      case SensorParameter.temperature:
        return temperatureCelsius;
      case SensorParameter.humidity:
        return humidity;
    }
  }

  @override
  String toString() =>
      'Reading(sensorId: $sensorId, pm2.5: $pm25, aqi: $aqiValue ($aqiCategory))';
}

/// Parameters the map/graphs can color or plot by.
enum SensorParameter { aqi, pm25, pm10, temperature, humidity }

extension SensorParameterInfo on SensorParameter {
  /// Short label key (English); UI localizes via these stable keys.
  String get key {
    switch (this) {
      case SensorParameter.aqi:
        return 'AQI';
      case SensorParameter.pm25:
        return 'PM2.5';
      case SensorParameter.pm10:
        return 'PM10';
      case SensorParameter.temperature:
        return 'Temp';
      case SensorParameter.humidity:
        return 'Humidity';
    }
  }

  String get unit {
    switch (this) {
      case SensorParameter.aqi:
        return '';
      case SensorParameter.pm25:
      case SensorParameter.pm10:
        return 'µg/m³';
      case SensorParameter.temperature:
        return '°C';
      case SensorParameter.humidity:
        return '%';
    }
  }
}
