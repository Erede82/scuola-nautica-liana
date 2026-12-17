import 'package:flutter/foundation.dart';

import 'auth_callback_location.dart';
import 'auth_flow_state.dart';

export 'auth_callback_url.dart' show stripAuthCallbackFromHref;

/// Marker query sui redirect Auth (invito / recovery) verso l’app web.
const String kLianaAuthPasswordSetupQuery = 'liana_auth';
const String kLianaAuthPasswordSetupValue = 'password_setup';

/// Tipi GoTrue che richiedono [SetNewPasswordPage] dopo il click email.
const Set<String> kAuthPasswordSetupTypes = {'recovery', 'invite', 'signup'};

/// True se hash/query contengono token Auth o `type` di setup password.
bool hasAuthSessionPayload({required String hash, required String search}) {
  final blob = '$hash&$search';
  return RegExp(
    r'(?:^|[&#?])(?:access_token|refresh_token|type=recovery|type%3Drecovery|'
    r'type=invite|type%3Dinvite|type=signup|type%3Dsignup|code)=',
    caseSensitive: false,
  ).hasMatch(blob);
}

/// Estrae `type` da fragment stile Supabase o da query.
String? authTypeFromHashAndSearch({
  required String hash,
  required String search,
}) {
  final fromQuery = Uri.splitQueryString(
    search.startsWith('?') ? search.substring(1) : search,
  )['type'];
  if (fromQuery != null && fromQuery.trim().isNotEmpty) {
    return fromQuery.trim().toLowerCase();
  }

  var fragment = hash.startsWith('#') ? hash.substring(1) : hash;
  if (fragment.startsWith('/')) {
    final q = fragment.indexOf('?');
    if (q >= 0) {
      fragment = fragment.substring(q + 1);
    }
  }
  if (fragment.contains('=')) {
    final type = Uri.splitQueryString(fragment)['type'];
    if (type != null && type.trim().isNotEmpty) {
      return type.trim().toLowerCase();
    }
  }
  return null;
}

bool authTypeRequiresPasswordSetup(String? type) {
  if (type == null) return false;
  return kAuthPasswordSetupTypes.contains(type.trim().toLowerCase());
}

bool hasPasswordSetupMarker({required String search}) {
  final q = Uri.splitQueryString(
    search.startsWith('?') ? search.substring(1) : search,
  );
  return q[kLianaAuthPasswordSetupQuery] == kLianaAuthPasswordSetupValue;
}

/// True se l’URI indica invito/recovery/signup (token o type).
bool uriIndicatesPasswordSetup({required String hash, required String search}) {
  if (authTypeRequiresPasswordSetup(
    authTypeFromHashAndSearch(hash: hash, search: search),
  )) {
    return true;
  }
  return hasPasswordSetupMarker(search: search) &&
      hasAuthSessionPayload(hash: hash, search: search);
}

/// Redirect Auth per inviti e reset password (query marker stabile).
String buildPasswordSetupRedirectUrl({required String origin}) {
  final base = Uri.parse(origin);
  final built = base.replace(
    path: base.path.isEmpty ? '/' : base.path,
    queryParameters: <String, String>{
      ...base.queryParameters,
      kLianaAuthPasswordSetupQuery: kLianaAuthPasswordSetupValue,
    },
  );
  return built.removeFragment().toString();
}

/// Produzione web app (fallback storico; non usare nelle email staging).
const String kProductionPasswordSetupRedirectUrl =
    'https://app.autoscuolaliana.it/?liana_auth=password_setup';

/// Redirect obbligatorio per email Auth su staging/RC.
const String kRcPasswordSetupRedirectUrl =
    'https://app-rc.autoscuolaliana.it/?liana_auth=password_setup';

/// Imposta [passwordRecoveryInProgress] se l’URI corrente richiede setup.
void primePasswordSetupFromUri({required String hash, required String search}) {
  if (uriIndicatesPasswordSetup(hash: hash, search: search)) {
    passwordRecoveryInProgress.value = true;
  }
}

/// Link email già consumato in questa scheda: non è un nuovo callback.
///
/// Il valore è il `code` PKCE, non un token. Vuoto se non c’è `code`.
String? authCallbackCode({required String search}) {
  final raw = search.startsWith('?') ? search.substring(1) : search;
  if (raw.isEmpty) return null;
  final code = Uri.splitQueryString(raw)['code']?.trim();
  if (code == null || code.isEmpty) return null;
  return code;
}

/// Esito del cold start web, puro e testabile senza browser.
class PasswordSetupStartup {
  const PasswordSetupStartup({
    required this.enterSetup,
    required this.showIncomplete,
    required this.clearPendingFlag,
    required this.setActiveFlag,
    required this.clearActiveFlag,
    required this.stripCallbackParams,
    required this.handledCode,
  });

  /// Aprire [SetNewPasswordPage] su questa load.
  final bool enterSetup;

  /// Marker senza token e senza sessione: pagina «link non completato».
  final bool showIncomplete;

  /// Il flag storico `liana_password_setup_pending` è residuo. Non riapre il setup.
  final bool clearPendingFlag;

  /// Setup appena aperto o ancora non concluso: sopravvive a un refresh.
  final bool setActiveFlag;

  /// Setup non più in corso (password salvata, oppure sessione assente).
  final bool clearActiveFlag;

  /// Togliere `code` / token / `liana_auth` dall’URL dopo la decisione.
  final bool stripCallbackParams;

  /// `code` PKCE da ricordare perché la sessione è già stata scambiata.
  final String? handledCode;
}

/// Hint letto da [AppAuthGate] prima che lo strip dell’URL lo cancelli.
bool passwordSetupIncompleteHint = false;

/// Decide se questa load è un callback password oppure un URL rimasto appeso.
///
/// Flutter conserva la query (`?liana_auth=password_setup` e, in PKCE, `code`)
/// a ogni `replaceState`. Il flag `liana_password_setup_pending` veniva
/// riletto al refresh successivo e riapriva la schermata password sopra una
/// sessione normale, senza pulsante indietro.
PasswordSetupStartup resolvePasswordSetupStartup({
  required String hash,
  required String search,
  required bool pendingFlag,
  required bool activeFlag,
  required String? previouslyHandledCode,
  required bool hasSession,
}) {
  final code = authCallbackCode(search: search);
  final indicates = uriIndicatesPasswordSetup(hash: hash, search: search);
  final payload = hasAuthSessionPayload(hash: hash, search: search);
  final marker = hasPasswordSetupMarker(search: search);
  final residue = marker || payload;
  final codeAlreadyHandled =
      code != null &&
      previouslyHandledCode != null &&
      code == previouslyHandledCode;
  // Il flag storico non conta come callback fresco: restava acceso dopo
  // «Salva password» e, insieme al code rimasto in query, riapriva il form.
  final freshCallback =
      indicates && !pendingFlag && !codeAlreadyHandled && hasSession;
  // Refresh a metà compilazione, dopo che abbiamo già tolto token e code.
  final resumeUnfinished = activeFlag && hasSession && !payload;
  final enter = freshCallback || resumeUnfinished;

  if (enter) {
    return PasswordSetupStartup(
      enterSetup: true,
      showIncomplete: false,
      clearPendingFlag: pendingFlag,
      setActiveFlag: true,
      clearActiveFlag: false,
      stripCallbackParams: residue,
      handledCode: hasSession ? code : null,
    );
  }

  // Senza sessione e con ancora un payload: non cancellare il code, il
  // refresh può ritentare lo scambio. Con sessione, o con solo il marker,
  // il query va tolto altrimenti ogni reload sembra un nuovo callback.
  final keepPayloadForRetry = !hasSession && payload;
  return PasswordSetupStartup(
    enterSetup: false,
    showIncomplete: !hasSession && marker && !payload,
    clearPendingFlag: pendingFlag,
    setActiveFlag: false,
    clearActiveFlag: activeFlag,
    stripCallbackParams: residue && !keepPayloadForRetry,
    handledCode: hasSession ? code : null,
  );
}

/// True se l’URL è ancora un callback non già scambiato in questa scheda.
bool uriIndicatesFreshPasswordSetup({
  required String hash,
  required String search,
}) {
  final code = authCallbackCode(search: search);
  final handled = readHandledAuthCode();
  if (code != null && handled != null && code == handled) {
    return false;
  }
  return uriIndicatesPasswordSetup(hash: hash, search: search);
}

/// Cold start web: legge location browser reale (no token stampati).
///
/// [hasSession] arriva da dopo `Supabase.initialize`: il callback è già
/// stato scambiato, se i token erano validi.
void primePasswordSetupFromBrowserUri({required bool hasSession}) {
  if (!kIsWeb) return;
  final loc = readBrowserAuthLocation();
  var hash = loc.hash;
  var search = loc.search;
  if (hash.isEmpty && search.isEmpty) {
    final uri = Uri.base;
    hash = uri.fragment.isEmpty ? '' : '#${uri.fragment}';
    search = uri.hasQuery ? '?${uri.query}' : '';
  }
  final decision = resolvePasswordSetupStartup(
    hash: hash,
    search: search,
    pendingFlag: peekPasswordSetupPendingFlag(),
    activeFlag: peekPasswordSetupActiveFlag(),
    previouslyHandledCode: readHandledAuthCode(),
    hasSession: hasSession,
  );
  passwordSetupIncompleteHint = decision.showIncomplete;
  if (decision.clearPendingFlag) {
    consumePasswordSetupPendingFlag();
  }
  if (decision.clearActiveFlag) {
    consumePasswordSetupActiveFlag();
  }
  if (decision.setActiveFlag) {
    stashPasswordSetupActiveFlag();
  }
  if (decision.handledCode != null) {
    rememberHandledAuthCode(decision.handledCode!);
  }
  if (decision.enterSetup) {
    passwordRecoveryInProgress.value = true;
  }
  if (decision.stripCallbackParams) {
    stripAuthCallbackInBrowser();
  }
}

/// Chiamata dopo un salvataggio password riuscito: il prossimo avvio è normale.
void completePasswordSetup() {
  passwordRecoveryInProgress.value = false;
  consumePasswordSetupActiveFlag();
  consumePasswordSetupPendingFlag();
}

/// Marker presente ma nessun payload sessione: link incompleto/strippato.
bool uriHasIncompletePasswordSetupLink({
  required String hash,
  required String search,
}) {
  return hasPasswordSetupMarker(search: search) &&
      !hasAuthSessionPayload(hash: hash, search: search);
}
