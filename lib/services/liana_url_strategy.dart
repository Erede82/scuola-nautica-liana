import 'liana_url_strategy_stub.dart'
    if (dart.library.html) 'liana_url_strategy_web.dart' as impl;

export '../utils/liana_history_policy.dart';

/// Configura la URL strategy Liana (web: root sempre `/#/`; altrimenti no-op).
///
/// Da chiamare **prima** di [runApp].
/// Su PWA iOS standalone, dopo sessione autenticata, i `pushState` Flutter
/// diventano `replaceState` (vedi [LianaHistoryPolicy]).
void configureLianaUrlStrategy() => impl.configureLianaUrlStrategy();

/// Aggiorna il flag “shell autenticata” per la policy history (no-op non-web).
void syncLianaHistoryAuthenticatedShell(bool authenticated) =>
    impl.syncLianaHistoryAuthenticatedShell(authenticated);

/// Serializzazione hash URL Liana (pura, testabile senza browser).
///
/// Differisce da [HashUrlStrategy] solo per la root:
/// - `""` / `"/"` → `pathname + search + "#/"`
/// - altre route → comportamento hash standard (`#/login`, …)
String prepareLianaHashExternalUrl({
  required String internalUrl,
  required String pathname,
  required String search,
}) {
  if (internalUrl.isEmpty || internalUrl == '/') {
    return '$pathname$search#/';
  }
  return '$pathname$search#$internalUrl';
}
