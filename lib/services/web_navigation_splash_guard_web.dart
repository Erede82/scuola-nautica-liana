import 'dart:js_interop';

import 'html_splash_lifecycle.dart';

bool _installed = false;
JSFunction? _popStateListener;
JSFunction? _pageShowListener;
JSFunction? _hashChangeListener;

/// Listener permanenti: evita flash Capri su Indietro Safari/PWA
/// dopo che lo splash è già stato rimosso (ripristino efacbd3 / live 28-11).
void installWebNavigationSplashGuard() {
  if (_installed) return;
  _installed = true;

  _popStateListener = ((JSAny _) {
    HtmlSplashLifecycle.ensureRemovedAfterBrowserNavigation();
  }).toJS;
  _pageShowListener = ((JSAny _) {
    HtmlSplashLifecycle.ensureRemovedAfterBrowserNavigation();
  }).toJS;
  _hashChangeListener = ((JSAny _) {
    HtmlSplashLifecycle.ensureRemovedAfterBrowserNavigation();
  }).toJS;

  final win = _window;
  win.addEventListener('popstate', _popStateListener!);
  win.addEventListener('pageshow', _pageShowListener!);
  win.addEventListener('hashchange', _hashChangeListener!);
}

@JS('window')
external _Win get _window;

extension type _Win(JSObject _) implements JSObject {
  external void addEventListener(String type, JSFunction listener);
}
