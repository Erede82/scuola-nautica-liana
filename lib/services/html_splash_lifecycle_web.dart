import 'dart:js_interop';

bool _visibleLogged = false;

void logHtmlSplashVisibleIfPresent() {
  if (_visibleLogged) return;
  final el = _document.getElementById('liana-splash');
  if (el == null) return;
  _visibleLogged = true;
}

/// Theme Welcome/app: conferma `#005E83` (root già Navy in CSS critico).
/// Dopo dismiss, `html.liana-splash-dismissed` impone beige sotto swipe.
void applyWelcomeThemeNavy() {
  const navy = '#005E83';
  final metas = _document.querySelectorAll('meta[name="theme-color"]');
  for (var i = 0; i < metas.length; i++) {
    final m = metas.item(i);
    if (m != null) m.setAttribute('content', navy);
  }
  final html = _document.documentElement;
  final body = _document.body;
  html?.style.setProperty('background-color', navy);
  body?.style.setProperty('background-color', navy);
}

void removeSplashDom() {
  _markSplashDismissedPersistent();
  final el = _document.getElementById('liana-splash');
  if (el != null) {
    el.remove();
  }
  _installReinsertGuardIfPresent();
}

/// iOS Safari/PWA: dopo Indietro / bfcache lo snapshot può ripresentare Capri.
void ensureSplashDomRemovedAfterNavigation() {
  _markSplashDismissedPersistent();
  final el = _document.getElementById('liana-splash');
  if (el != null) {
    el.remove();
  }
  _installReinsertGuardIfPresent();
}

void _markSplashDismissedPersistent() {
  try {
    _window.sessionStorage.setItem('liana_splash_dismissed', '1');
  } catch (_) {}
  final html = _document.documentElement;
  html?.classList.add('liana-splash-dismissed');
  // Live 28-11: sotto swipe niente Navy/Capri+logo (beige canvas).
  try {
    html?.style.setProperty('background-color', '#C7B299');
    _document.body?.style.setProperty('background-color', '#C7B299');
  } catch (_) {}
}

void _installReinsertGuardIfPresent() {
  try {
    _lianaInstallSplashReinsertGuard?.callAsFunction();
  } catch (_) {}
}

/// Legacy: eventi custom non rimuovono più lo splash (gate Dart).
void dispatchSplashReadyEvent(String eventName) {
  _window.dispatchEvent(_CustomEvent(eventName));
}

void resetHtmlSplashLifecycleForTest() {
  _visibleLogged = false;
}

bool get welcomeVisualReadyDispatchedForTest => false;

@JS('document')
external _Doc get _document;

@JS('window')
external _Win get _window;

extension type _Doc(JSObject _) implements JSObject {
  external _HtmlEl? getElementById(String id);
  external _HtmlEl? get documentElement;
  external _HtmlEl? get body;
  external _NodeList querySelectorAll(String selectors);
}

extension type _NodeList(JSObject _) implements JSObject {
  external int get length;
  external _HtmlEl? item(int index);
}

extension type _HtmlEl(JSObject _) implements JSObject {
  external void remove();
  external void setAttribute(String name, String value);
  external _CssStyle get style;
  external _DomTokenList get classList;
}

extension type _DomTokenList(JSObject _) implements JSObject {
  external void add(String token);
}

extension type _CssStyle(JSObject _) implements JSObject {
  external void setProperty(String name, String value);
}

extension type _Win(JSObject _) implements JSObject {
  external void dispatchEvent(JSObject event);
  external _Storage get sessionStorage;
}

@JS('window.__lianaInstallSplashReinsertGuard')
external JSFunction? get _lianaInstallSplashReinsertGuard;

extension type _Storage(JSObject _) implements JSObject {
  external void setItem(String key, String value);
}

@JS('CustomEvent')
extension type _CustomEvent._(JSObject _) implements JSObject {
  external factory _CustomEvent(String type);
}
