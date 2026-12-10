import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Follow [url] with a temporary link. The server marks the answer as an
/// attachment, so the browser saves it and the app stays open.
bool startDownload(String url) {
  try {
    final document = globalContext['document'] as JSObject;
    final body = document['body'] as JSObject;
    final a = document.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
    a['href'] = url.toJS;
    a['rel'] = 'noopener'.toJS;
    body.callMethod<JSAny?>('appendChild'.toJS, a);
    a.callMethod<JSAny?>('click'.toJS);
    body.callMethod<JSAny?>('removeChild'.toJS, a);
    return true;
  } catch (_) {
    return false;
  }
}
