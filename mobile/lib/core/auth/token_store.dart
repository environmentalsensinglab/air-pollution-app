// Where the login token is kept between page loads.
//
// Web: the tab's sessionStorage, so reloading the page keeps you logged in and
// closing the tab logs you out. Phones and desktop: memory only, so closing
// the app logs you out. Never localStorage or files: a 12-hour token should not
// outlive the window it was created in.

export 'token_store_stub.dart' if (dart.library.js_interop) 'token_store_web.dart';
