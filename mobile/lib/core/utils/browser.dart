// Things only a web browser can do: read the device location once, and the
// "add to home screen" install. Phone and desktop builds get the stub, which
// says none of it is available.

export 'browser_stub.dart' if (dart.library.js_interop) 'browser_web.dart';
