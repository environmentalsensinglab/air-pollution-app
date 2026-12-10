import 'dart:js_interop';
import 'dart:js_interop_unsafe';

const _key = 'aq_session';

JSObject? get _storage {
  try {
    return globalContext['sessionStorage'] as JSObject?;
  } catch (_) {
    return null; // storage blocked (e.g. some private modes)
  }
}

String? readToken() {
  try {
    final value = _storage?.callMethod<JSAny?>('getItem'.toJS, _key.toJS);
    return (value as JSString?)?.toDart;
  } catch (_) {
    return null;
  }
}

void writeToken(String? token) {
  try {
    if (token == null) {
      _storage?.callMethod<JSAny?>('removeItem'.toJS, _key.toJS);
    } else {
      _storage?.callMethod<JSAny?>('setItem'.toJS, _key.toJS, token.toJS);
    }
  } catch (_) {
    // Not fatal: the login still works until the page is reloaded.
  }
}
