/// Reading model - represents a single air quality reading from a sensor

class Reading {
  final String id;
  final String sensorId;
  final DateTime timestamp;
  final double pm25; // PM2.5 value in μg/m³
  final double pm25Avg; // Average of dual channels
  final int aqiValue; // 0-500 scale (or higher)
  final String aqiCategory; // "Good", "Moderate", "Unhealthy", etc.
  final String aqiColor; // Hex color code for AQI level
  final double? temperatureCelsius;
  final double? humidity;
  final double? pressure;
  final bool channelDisagreement;
  final String channelAStatus; // "healthy", "error", "offline"
  final String channelBStatus;

  Reading({
    required this.id,
    required this.sensorId,
    required this.timestamp,
    required this.pm25,
    required this.pm25Avg,
    required this.aqiValue,
    required this.aqiCategory,
    required this.aqiColor,
    this.temperatureCelsius,
    this.humidity,
    this.pressure,
    this.channelDisagreement = false,
    this.channelAStatus = 'healthy',
    this.channelBStatus = 'healthy',
  });

  // Factory constructor to create from JSON API response
  factory Reading.fromJson(Map<String, dynamic> json) {
    return Reading(
      id: json['id'] as String,
      sensorId: json['sensor_id'] as String? ?? 'unknown',
      timestamp: DateTime.parse(json['timestamp'] as String),
      pm25: (json['pm2_5'] as num? ?? 0).toDouble(),
      pm25Avg: (json['pm2_5'] as num? ?? 0).toDouble(),
      aqiValue: (json['aqi_value'] as num? ?? 0).toInt(),
      aqiCategory: json['aqi_category'] as String? ?? 'Unknown',
      aqiColor: json['aqi_color'] as String? ?? '#808080',
      temperatureCelsius: json['temperature_c'] != null
          ? (json['temperature_c'] as num).toDouble()
          : null,
      humidity: json['humidity'] != null
          ? (json['humidity'] as num).toDouble()
          : null,
      pressure: json['pressure'] != null
          ? (json['pressure'] as num).toDouble()
          : null,
      channelDisagreement: json['channel_disagreement'] as bool? ?? false,
      channelAStatus: json['channel_a_status'] as String? ?? 'healthy',
      channelBStatus: json['channel_b_status'] as String? ?? 'healthy',
    );
  }

  // Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sensor_id': sensorId,
      'timestamp': timestamp.toIso8601String(),
      'pm2_5': pm25,
      'pm2_5_avg': pm25Avg,
      'aqi_value': aqiValue,
      'aqi_category': aqiCategory,
      'aqi_color': aqiColor,
      'temperature_c': temperatureCelsius,
      'humidity': humidity,
      'pressure': pressure,
      'channel_disagreement': channelDisagreement,
      'channel_a_status': channelAStatus,
      'channel_b_status': channelBStatus,
    };
  }

  // Get AQI color as a Color object for UI
  String getAqiEmoji() {
    switch (aqiCategory.toLowerCase()) {
      case 'good':
        return '🟢';
      case 'moderate':
        return '🟡';
      case 'unhealthy for sensitive groups':
        return '🟠';
      case 'unhealthy':
        return '🔴';
      case 'very unhealthy':
        return '🟣';
      case 'hazardous':
        return '⚫';
      default:
        return '⚪';
    }
  }

  @override
  String toString() =>
      'Reading(sensorId: $sensorId, pm2.5: $pm25, aqi: $aqiValue ($aqiCategory))';
}
