// Save a file from a URL with the browser's own download.
//
// Web only: phones and desktop builds return false and the screen says to
// use the website.

export 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart';
