import 'package:flutter/foundation.dart';

/// Policy history browser per PWA iOS standalone autenticata.
///
/// Quando attiva, le scritture Flutter che richiederebbero `pushState`
/// diventano `replaceState` (niente nuove entry swipeabili).
///
/// Limite documentato: non elimina entry già presenti nello stack WebKit
/// prima dell'attivazione; non disabilita la gesture di sistema.
abstract final class LianaHistoryPolicy {
  static bool _isWeb = false;
  static bool _isIosStandalone = false;
  static bool _authenticatedShell = false;

  /// Ambiente rilevato a configure (web + iOS standalone).
  static void configureEnvironment({
    required bool isWeb,
    required bool isIosStandalone,
  }) {
    _isWeb = isWeb;
    _isIosStandalone = isIosStandalone;
  }

  /// Contesto autenticato (sessione Supabase presente).
  static void setAuthenticatedShell(bool authenticated) {
    _authenticatedShell = authenticated;
  }

  @visibleForTesting
  static void resetForTest() {
    _isWeb = false;
    _isIosStandalone = false;
    _authenticatedShell = false;
  }

  @visibleForTesting
  static bool get isWebForTest => _isWeb;

  @visibleForTesting
  static bool get isIosStandaloneForTest => _isIosStandalone;

  @visibleForTesting
  static bool get authenticatedShellForTest => _authenticatedShell;

  /// True solo su web + iOS PWA standalone + shell autenticata.
  static bool get replaceOnlyActive => shouldUseReplaceOnlyBrowserHistory(
        isWeb: _isWeb,
        isIosStandalone: _isIosStandalone,
        authenticatedShell: _authenticatedShell,
      );
}

/// Pure: usata da strategy e test (nessuna dipendenza browser).
@visibleForTesting
bool shouldUseReplaceOnlyBrowserHistory({
  required bool isWeb,
  required bool isIosStandalone,
  required bool authenticatedShell,
}) {
  return isWeb && isIosStandalone && authenticatedShell;
}

/// Decide se una richiesta di push diventa replace.
bool shouldConvertHistoryPushToReplace({
  required bool replaceOnlyActive,
}) =>
    replaceOnlyActive;

/// Scrive history: in replace-only il push richiesto diventa replace.
void writeLianaBrowserHistory({
  required bool replaceOnlyActive,
  required void Function(Object? state, String title, String url) push,
  required void Function(Object? state, String title, String url) replace,
  Object? state,
  required String title,
  required String url,
}) {
  if (shouldConvertHistoryPushToReplace(replaceOnlyActive: replaceOnlyActive)) {
    replace(state, title, url);
  } else {
    push(state, title, url);
  }
}
