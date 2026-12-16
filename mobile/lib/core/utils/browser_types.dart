/// Why the device location could not be read.
enum LocationFailure { denied, unavailable, timeout, unsupported }

class LocationException implements Exception {
  final LocationFailure reason;
  const LocationException(this.reason);
}

/// What kind of phone or computer and browser the page is open in, guessed
/// from the browser's user agent. Only a starting point: the install guide
/// asks the visitor and lets them change both.
enum DeviceKind { iphone, android, other }

enum BrowserKind { safari, chrome, other }

({DeviceKind device, BrowserKind browser}) guessPlatform(String userAgent) {
  final ua = userAgent.toLowerCase();
  // iPadOS reports itself as a Mac; "mobile" in a Mac user agent gives it away.
  final apple = ua.contains('iphone') ||
      ua.contains('ipad') ||
      ua.contains('ipod') ||
      (ua.contains('macintosh') && ua.contains('mobile'));
  final device = apple
      ? DeviceKind.iphone
      : ua.contains('android')
          ? DeviceKind.android
          : DeviceKind.other;
  final BrowserKind browser;
  if (ua.contains('crios') || (ua.contains('chrome') && !ua.contains('edg') && !ua.contains('samsungbrowser') && !ua.contains('opr'))) {
    browser = BrowserKind.chrome;
  } else if (ua.contains('safari') && !ua.contains('android') && !ua.contains('fxios') && !ua.contains('edgios')) {
    browser = BrowserKind.safari;
  } else {
    browser = BrowserKind.other;
  }
  return (device: device, browser: browser);
}
