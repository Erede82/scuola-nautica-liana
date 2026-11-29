import 'dart:js_interop';

@JS('window')
external _Window get _window;

extension type _Window(JSObject _) implements JSObject {
  external _Navigator get navigator;
  external _MediaQueryList matchMedia(String query);
}

extension type _Navigator(JSObject _) implements JSObject {
  external String get userAgent;
  external String get platform;
  external int? get maxTouchPoints;
  // iOS-only
  external bool? get standalone;
}

extension type _MediaQueryList(JSObject _) implements JSObject {
  external bool get matches;
}

bool iosPwaIsIosWeb() {
  final nav = _window.navigator;
  final ua = nav.userAgent;
  final isiOS = RegExp(r'iPad|iPhone|iPod').hasMatch(ua);
  final isIpadOs = nav.platform == 'MacIntel' && (nav.maxTouchPoints ?? 0) > 1;
  return isiOS || isIpadOs;
}

bool iosPwaIsStandalone() {
  final displayMode = _window.matchMedia('(display-mode: standalone)').matches;
  final standaloneNav = _window.navigator.standalone == true;
  return displayMode || standaloneNav;
}
