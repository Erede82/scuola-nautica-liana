import 'dart:js_interop';

final Set<void Function()> _onVisible = <void Function()>{};
JSFunction? _listener;

void installAppUpdateVisibilityListener(void Function() onVisible) {
  _onVisible.add(onVisible);
  if (_listener != null) return;
  _listener = _handleVisibilityChange.toJS;
  _document.addEventListener('visibilitychange', _listener!);
}

void uninstallAppUpdateVisibilityListener([void Function()? onVisible]) {
  if (onVisible != null) {
    _onVisible.remove(onVisible);
  } else {
    _onVisible.clear();
  }
  if (_onVisible.isNotEmpty) return;
  if (_listener != null) {
    _document.removeEventListener('visibilitychange', _listener!);
  }
  _listener = null;
}

void _handleVisibilityChange() {
  if (_document.visibilityState == 'visible') {
    for (final cb in List<void Function()>.from(_onVisible)) {
      cb();
    }
  }
}

@JS('document')
external _JsDocument get _document;

extension type _JsDocument._(JSObject _) implements JSObject {
  external String get visibilityState;
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}
