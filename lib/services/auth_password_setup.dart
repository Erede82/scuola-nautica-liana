import 'package:flutter/foundation.dart';

import 'auth_callback_location.dart';
import 'auth_flow_state.dart';

/// Marker query sui redirect Auth (invito / recovery) verso l’app web.
const String kLianaAuthPasswordSetupQuery = 'liana_auth';
const String kLianaAuthPasswordSetupValue = 'password_setup';

/// Tipi GoTrue che richiedono [SetNewPasswordPage] dopo il click email.
const Set<String> kAuthPasswordSetupTypes = {
  'recovery',
  'invite',
  'signup',
};

/// True se hash/query contengono token Auth o `type` di setup password.
bool hasAuthSessionPayload({
  required String hash,
  required String search,
}) {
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
bool uriIndicatesPasswordSetup({
  required String hash,
  required String search,
}) {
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
void primePasswordSetupFromUri({
  required String hash,
  required String search,
}) {
  if (uriIndicatesPasswordSetup(hash: hash, search: search)) {
    passwordRecoveryInProgress.value = true;
  }
}

/// Cold start web: legge location browser reale (no token stampati).
void primePasswordSetupFromBrowserUri() {
  if (!kIsWeb) return;
  final loc = readBrowserAuthLocation();
  var hash = loc.hash;
  var search = loc.search;
  if (hash.isEmpty && search.isEmpty) {
    final uri = Uri.base;
    hash = uri.fragment.isEmpty ? '' : '#${uri.fragment}';
    search = uri.hasQuery ? '?${uri.query}' : '';
  }
  if (peekPasswordSetupPendingFlag()) {
    passwordRecoveryInProgress.value = true;
  }
  primePasswordSetupFromUri(hash: hash, search: search);
  if (hasPasswordSetupMarker(search: search) ||
      uriIndicatesPasswordSetup(hash: hash, search: search)) {
    stashPasswordSetupPendingFlag();
  }
}

/// Marker presente ma nessun payload sessione: link incompleto/strippato.
bool uriHasIncompletePasswordSetupLink({
  required String hash,
  required String search,
}) {
  return hasPasswordSetupMarker(search: search) &&
      !hasAuthSessionPayload(hash: hash, search: search);
}
