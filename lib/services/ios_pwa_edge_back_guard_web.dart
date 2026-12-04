import 'dart:js_interop';

/// Riarma il guard JS installato da `web/index.html` (idempotente).
///
/// Non collassa lo stack history a una sola entry: la protezione
/// è il pushState/popstate absorber mirato in index.html.
Future<void> installIosPwaEdgeBackGuard() async {
  try {
    _ensureGuard?.callAsFunction();
  } catch (_) {}
}

@JS('window.__lianaEnsureIosPwaEdgeBackGuard')
external JSFunction? get _ensureGuard;
