import 'dart:js_interop';

@JS('window')
external JSObject get _window;

extension type _Window(JSObject _) implements JSObject {
  external JSFunction? get __lianaStartupPush;
}

void pushStartupDiagnostic(String line) {
  final push = (_window as _Window).__lianaStartupPush;
  if (push == null) return;
  try {
    push.callAsFunction(_window, line.toJS);
  } catch (_) {}
}
