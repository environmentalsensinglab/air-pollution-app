/// Application constants and configuration

class AppConstants {
  // API Configuration — set per build, e.g.:
  //   flutter run -d chrome                                   (localhost default)
  //   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000   (phone on your Wi-Fi)
  //   flutter build apk --dart-define=API_BASE_URL=https://api.example.com
  // A phone can't reach "localhost" — that would be the phone itself.
  // Default is 127.0.0.1, not "localhost": on Windows, "localhost" tries IPv6
  // first and the dev server only listens on IPv4, which added ~215 ms to
  // every request (7 ms vs 222 ms measured).
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );
  static const String apiVersion = '/api/v1';

  // API Endpoints
  static const String readingsEndpoint = '/readings';

  // Polling Configuration — the backend polls PurpleAir every 5 min and serves
  // a Redis-cached response, so checking every minute is cheap and shows new
  // data within ~1 min of it landing (instead of up to 5).
  static const Duration pollingInterval = Duration(minutes: 1);

  // Map Configuration
  static const double defaultMapZoom = 13.0;
  static const double defaultMapLatitude = 31.8969; // Modi'in, Israel
  static const double defaultMapLongitude = 35.0088;

  // The monitored area (polling box) until the app reads boxes from the server.
  static const double boxNorth = 31.934687;
  static const double boxSouth = 31.866191;
  static const double boxWest = 34.970291;
  static const double boxEast = 35.056475;

  // Map Tiles (MapTiler — replaces the raw OpenStreetMap tile server, which
  // is free but explicitly against OSM's usage policy for production apps).
  // The key comes from the build, never from the code (the repository is
  // public): --dart-define=MAPTILER_KEY=... or, for development, the
  // git-ignored mobile/dart_defines.json (see README). Every visitor's browser
  // sees this key, so restrict it to your domains in the MapTiler dashboard
  // ("Allowed HTTP origins"). Without it the map background stays blank.
  static const String mapTilerApiKey = String.fromEnvironment('MAPTILER_KEY');
  static const String mapTilerStreetsUrl =
      'https://api.maptiler.com/maps/streets-v2/{z}/{x}/{y}.png?key=$mapTilerApiKey';
  // Dark map style, used when the app is in dark mode.
  static const String mapTilerDarkUrl =
      'https://api.maptiler.com/maps/streets-v2-dark/{z}/{x}/{y}.png?key=$mapTilerApiKey';
  // Not wired in yet — swap mapTilerStreetsUrl for one of these (or add a
  // style picker) when satellite/outdoor views are wanted.
  static const String mapTilerSatelliteUrl =
      'https://api.maptiler.com/maps/satellite/{z}/{x}/{y}.jpg?key=$mapTilerApiKey';
  static const String mapTilerOutdoorUrl =
      'https://api.maptiler.com/maps/outdoor-v2/{z}/{x}/{y}.png?key=$mapTilerApiKey';

  static const double mapMaxZoom = 19.0;
  static const double mapMinZoom = 3.0;

  // Timeouts (milliseconds)
  static const int httpTimeoutMs = 15000;
  // Used by ApiClient._getWithRetry — transient network/5xx errors are
  // retried this many times before giving up.
  static const int apiRetryAttempts = 3;
}
