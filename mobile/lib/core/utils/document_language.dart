// Keeps the web page's <html lang> and <html dir> in step with the app
// language, so screen readers, browser spell-check, translation prompts and
// text selection treat Hebrew as right-to-left Hebrew. A no-op off the web.

export 'document_language_stub.dart'
    if (dart.library.js_interop) 'document_language_web.dart';
