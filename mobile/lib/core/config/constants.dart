/// Application constants and configuration

class AppConstants {
  // API Configuration
  static const String apiBaseUrl = 'http://localhost:8000';
  static const String apiVersion = '/api/v1';

  // API Endpoints
  static const String sensorsEndpoint = '/sensors';
  static const String readingsEndpoint = '/readings';
  static const String latestReadingsEndpoint = '/readings/latest';
  static const String mapBoundsEndpoint = '/map/bounds';
  static const String mapSensorsEndpoint = '/map/sensors-in-bounds';

  // Polling Configuration
  static const Duration pollingInterval = Duration(minutes: 5);
  static const Duration shortPollingInterval = Duration(seconds: 30);

  // Map Configuration
  static const double defaultMapZoom = 13.0;
  static const double defaultMapLatitude = 31.8969; // Modi'in, Israel
  static const double defaultMapLongitude = 35.0088;

  // AQI Color Codes (from backend)
  static const Map<String, String> aqiColorMap = {
    'Good': '#00E400',
    'Moderate': '#FFFF00',
    'Unhealthy for Sensitive Groups': '#FF7E00',
    'Unhealthy': '#FF0000',
    'Very Unhealthy': '#8F3F97',
    'Hazardous': '#7E0023',
  };

  // UI Configuration
  static const double mapDefaultZoom = 13.0;
  static const double mapMaxZoom = 19.0;
  static const double mapMinZoom = 3.0;

  // Timeouts (milliseconds)
  static const int httpTimeoutMs = 15000;
  static const int apiRetryAttempts = 3;

  // Cache Configuration
  static const Duration cacheDuration = Duration(minutes: 5);

  // Error Messages
  static const String networkErrorMessage =
      'Network error. Please check your connection.';
  static const String apiErrorMessage = 'API error. Please try again later.';
  static const String locationNotFoundMessage =
      'Location not found. Try another search.';
  static const String noSensorsFoundMessage = 'No sensors found in this area.';

  // Map Markers
  static const double markerWidth = 40.0;
  static const double markerHeight = 40.0;
}
