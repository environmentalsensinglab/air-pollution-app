import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:mobile/core/utils/browser_types.dart';

export 'package:mobile/core/utils/browser_types.dart';

const bool isBrowser = true;

JSObject get _window => globalContext;
JSObject get _navigator => _window['navigator'] as JSObject;

/// The device location, read once when the visitor asks for it. The browser
/// asks for permission the first time. Nothing keeps watching the location
/// afterwards, and the app never sends it anywhere.
Future<({double lat, double lon})> currentPosition() {
  final done = Completer<({double lat, double lon})>();
  final geo = _navigator['geolocation'];
  // Browsers offer the location only on secure (https or localhost) pages.
  final secure = (_window['isSecureContext'] as JSBoolean?)?.toDart ?? false;
  if (geo == null || !secure) {
    return Future.error(const LocationException(LocationFailure.unsupported));
  }
  void ok(JSObject position) {
    final c = position['coords'] as JSObject;
    if (!done.isCompleted) {
      done.complete((
        lat: (c['latitude'] as JSNumber).toDartDouble,
        lon: (c['longitude'] as JSNumber).toDartDouble,
      ));
    }
  }

  void fail(JSObject error) {
    final code = (error['code'] as JSNumber?)?.toDartInt ?? 2;
    final reason = switch (code) {
      1 => LocationFailure.denied,
      3 => LocationFailure.timeout,
      _ => LocationFailure.unavailable,
    };
    if (!done.isCompleted) done.completeError(LocationException(reason));
  }

  final options = JSObject()
    ..['enableHighAccuracy'] = false.toJS
    ..['timeout'] = 15000.toJS
    ..['maximumAge'] = 60000.toJS;
  try {
    (geo as JSObject).callMethod<JSAny?>(
      'getCurrentPosition'.toJS,
      ok.toJS,
      fail.toJS,
      options,
    );
  } catch (_) {
    return Future.error(const LocationException(LocationFailure.unsupported));
  }
  return done.future;
}

/// True when the page runs as an installed home-screen app.
bool get isInstalledApp {
  try {
    final standalone = _window.callMethod<JSObject>(
        'matchMedia'.toJS, '(display-mode: standalone)'.toJS);
    if ((standalone['matches'] as JSBoolean).toDart) return true;
    // iPhone Safari's own flag.
    return (_navigator['standalone'] as JSBoolean?)?.toDart ?? false;
  } catch (_) {
    return false;
  }
}

/// Chrome and Edge on Android (and desktop) offer their own install dialog;
/// index.html keeps the browser's offer until the app asks for it.
bool get canPromptInstall => _window['airInstallPrompt'] != null;

/// Opens the browser's install dialog. True when the visitor accepted.
Future<bool> promptInstall() async {
  final prompt = _window['airInstallPrompt'] as JSObject?;
  if (prompt == null) return false;
  try {
    prompt.callMethod<JSAny?>('prompt'.toJS);
    final choice = await (prompt['userChoice'] as JSPromise<JSObject>).toDart;
    _window['airInstallPrompt'] = null;
    return (choice['outcome'] as JSString).toDart == 'accepted';
  } catch (_) {
    return false;
  }
}

String get userAgent => (_navigator['userAgent'] as JSString?)?.toDart ?? '';

/// Calls [report] with the number of fingers on the screen at each new touch,
/// as the browser counts them.
void onFingersDown(void Function(int fingers) report) {
  void listener(JSObject event) {
    final touches = event['touches'] as JSObject?;
    if (touches != null) report((touches['length'] as JSNumber).toDartInt);
  }

  _window.callMethod<JSAny?>(
    'addEventListener'.toJS,
    'touchstart'.toJS,
    listener.toJS,
    JSObject()
      ..['capture'] = true.toJS
      ..['passive'] = true.toJS,
  );
}
