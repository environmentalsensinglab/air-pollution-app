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

  // Map Tiles (MapTiler — replaces the raw OpenStreetMap tile server, which
  // is free but explicitly against OSM's usage policy for production apps).
  // Free tier: 100k tile loads/month, no credit card. Restrict this key to
  // your dev/prod domains in the MapTiler dashboard ("Allowed URLs").
  static const String mapTilerApiKey = 'gEOINM5slsZEAU1Zgqz0';
  static const String mapTilerStreetsUrl =
      'https://api.maptiler.com/maps/streets-v2/{z}/{x}/{y}.png?key=$mapTilerApiKey';
  // Not wired in yet — swap mapTilerStreetsUrl for one of these (or add a
  // style picker) when satellite/outdoor views are wanted.
  static const String mapTilerSatelliteUrl =
      'https://api.maptiler.com/maps/satellite/{z}/{x}/{y}.jpg?key=$mapTilerApiKey';
  static const String mapTilerOutdoorUrl =
      'https://api.maptiler.com/maps/outdoor-v2/{z}/{x}/{y}.png?key=$mapTilerApiKey';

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
  // Used by ApiClient._getWithRetry — transient network/5xx errors are
  // retried this many times before giving up.
  static const int apiRetryAttempts = 3;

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
