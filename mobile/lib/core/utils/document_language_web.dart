import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Sets <html lang="..."> and <html dir="rtl|ltr"> for [languageCode].
void setDocumentLanguage(String languageCode) {
  try {
    final document = globalContext['document'] as JSObject;
    final root = document['documentElement'] as JSObject;
    root['lang'] = languageCode.toJS;
    root['dir'] = (languageCode == 'he' ? 'rtl' : 'ltr').toJS;
  } catch (_) {
    // Cosmetic only; never let this break the app.
  }
}
