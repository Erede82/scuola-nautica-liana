import 'package:supabase_flutter/supabase_flutter.dart';

/// Enrollment / step-up MFA TOTP per QR gestionale (client).
/// L’autorizzazione finale resta sull’Edge approve (aal2 + amr totp).
/// Non loggare secret/URI/codici.
class DeviceLoginAdminMfaEnrollResult {
  const DeviceLoginAdminMfaEnrollResult({
    required this.factorId,
    required this.secret,
    this.qrCode,
    this.uri,
  });

  final String factorId;
  final String secret;
  final String? qrCode;
  final String? uri;

  /// Payload sicuro per QrImageView (mai SVG grezzo se non è URI).
  String get qrPayload {
    final u = uri?.trim();
    if (u != null && u.isNotEmpty) return u;
    return secret;
  }
}

/// Stato enrollment lato Auth (senza secret).
enum AdminMfaSetupState {
  /// Nessun TOTP.
  none,

  /// TOTP creato ma non ancora verificato.
  pendingUnverified,

  /// Almeno un TOTP verified.
  verified,
}

/// Classifica fattori TOTP. Usa [all] perché gotrue espone in `.totp`
/// **solo** i verified — gli unverified stanno solo in `.all`.
AdminMfaSetupState classifyAdminMfaSetupFromFactors(Iterable<Factor> factors) {
  var hasVerified = false;
  var hasUnverified = false;
  for (final f in factors) {
    if (f.factorType != FactorType.totp) continue;
    if (f.status == FactorStatus.verified) {
      hasVerified = true;
    } else if (f.status == FactorStatus.unverified) {
      hasUnverified = true;
    }
  }
  if (hasVerified) return AdminMfaSetupState.verified;
  if (hasUnverified) return AdminMfaSetupState.pendingUnverified;
  return AdminMfaSetupState.none;
}

/// Estrae TOTP unverified da una risposta [listFactors].
///
/// **Bug storico:** filtrare `response.totp` non trova mai unverified,
/// perché gotrue popola `.totp` solo con verified.
List<Factor> unverifiedTotpFactorsFromListResponse(
  AuthMFAListFactorsResponse response,
) {
  return response.all
      .where(
        (f) =>
            f.factorType == FactorType.totp &&
            f.status == FactorStatus.unverified,
      )
      .toList();
}

List<Factor> verifiedTotpFactorsFromListResponse(
  AuthMFAListFactorsResponse response,
) {
  // `.totp` è già solo verified; allineiamo comunque il filtro esplicito.
  return response.totp
      .where((f) => f.status == FactorStatus.verified)
      .toList();
}

Future<AuthMFAListFactorsResponse> _listMfaFactors() {
  return Supabase.instance.client.auth.mfa.listFactors();
}

Future<List<Factor>> listVerifiedTotpFactors() async {
  final factors = await _listMfaFactors();
  return verifiedTotpFactorsFromListResponse(factors);
}

Future<List<Factor>> listUnverifiedTotpFactors() async {
  final factors = await _listMfaFactors();
  return unverifiedTotpFactorsFromListResponse(factors);
}

Future<Factor?> firstUnverifiedTotpFactor() async {
  final list = await listUnverifiedTotpFactors();
  return list.isEmpty ? null : list.first;
}

Future<bool> hasVerifiedTotpFactor() async {
  final list = await listVerifiedTotpFactors();
  return list.isNotEmpty;
}

Future<AdminMfaSetupState> readAdminMfaSetupState() async {
  final factors = await _listMfaFactors();
  return classifyAdminMfaSetupFromFactors(factors.all);
}

/// Messaggio UI da errori Auth MFA (senza secret/codici).
String humanizeAdminMfaAuthError(Object error) {
  final raw = error.toString();
  final lower = raw.toLowerCase();
  if (lower.contains('invalid') && lower.contains('code')) {
    return 'Codice TOTP non valido. Riprova con il codice attuale.';
  }
  if (lower.contains('challenge') &&
      (lower.contains('expired') || lower.contains('not found'))) {
    return 'Challenge scaduta. Inserisci di nuovo il codice attuale e conferma.';
  }
  if (lower.contains('session') &&
      (lower.contains('expired') || lower.contains('not found'))) {
    return 'Sessione scaduta. Accedi di nuovo e ripeti la verifica MFA.';
  }
  if (lower.contains('timeout')) {
    return 'Operazione scaduta. Riprova con il codice attuale.';
  }
  if (lower.contains('expired')) {
    return 'Sessione MFA scaduta. Ripeti la verifica.';
  }
  if (lower.contains('network') ||
      lower.contains('socket') ||
      lower.contains('failed host lookup') ||
      lower.contains('connection')) {
    return 'Errore di rete durante la verifica MFA. Riprova.';
  }
  if (lower.contains('already') && lower.contains('enroll')) {
    return 'Configurazione MFA già in corso. Completa il codice a 6 cifre '
        'oppure annulla la configurazione incompleta.';
  }
  if (lower.contains('enrollment_missing_secret')) {
    return 'Impossibile avviare la configurazione MFA. Riprova.';
  }
  if (lower.contains('factor') &&
      (lower.contains('exists') ||
          lower.contains('already') ||
          lower.contains('unique') ||
          lower.contains('duplicate'))) {
    return 'Esiste già una configurazione MFA in corso. '
        'Conferma il codice oppure annulla la configurazione incompleta.';
  }
  if (lower.contains('aal') ||
      lower.contains('insufficient') ||
      lower.contains('mfa challenge')) {
    return 'Serve una sessione valida per completare la verifica. '
        'Esci e rientra nell’account, poi riprova.';
  }
  // Evita di mostrare payload grezzi Auth.
  return 'Operazione MFA non riuscita. Riprova.';
}

/// Rimuove fattori TOTP non verificati (enrollment interrotto).
Future<int> cancelPendingTotpEnrollment() async {
  final pending = await listUnverifiedTotpFactors();
  var n = 0;
  for (final f in pending) {
    try {
      await Supabase.instance.client.auth.mfa.unenroll(f.id);
      n++;
    } catch (_) {
      // Continua: non lasciare l’UI bloccata su un fattore orfano.
    }
  }
  return n;
}

/// Avvia enrollment TOTP (richiede sessione autenticata; tipicamente aal1).
/// Pulisce prima eventuali enrollment incompleti per evitare crash/stalli iOS.
Future<DeviceLoginAdminMfaEnrollResult> beginTotpEnrollment({
  String friendlyName = 'Liana gestionale',
}) async {
  await cancelPendingTotpEnrollment();
  final res = await Supabase.instance.client.auth.mfa.enroll(
    factorType: FactorType.totp,
    friendlyName: friendlyName,
    issuer: 'Scuola Nautica Liana',
  );
  final totp = res.totp;
  if (totp == null || totp.secret.isEmpty) {
    throw StateError('enrollment_missing_secret');
  }
  return DeviceLoginAdminMfaEnrollResult(
    factorId: res.id,
    secret: totp.secret,
    qrCode: totp.qrCode,
    uri: totp.uri,
  );
}

/// Completa enrollment con codice a 6 cifre → sessione tipicamente aal2.
Future<AuthMFAVerifyResponse> verifyTotpEnrollment({
  required String factorId,
  required String code,
}) async {
  final challenge = await Supabase.instance.client.auth.mfa.challenge(
    factorId: factorId,
  );
  return Supabase.instance.client.auth.mfa.verify(
    factorId: factorId,
    challengeId: challenge.id,
    code: code.trim(),
  );
}

/// Step-up su fattori già verificati.
Future<AuthMFAVerifyResponse> verifyExistingTotp({
  required String factorId,
  required String code,
}) async {
  final challenge = await Supabase.instance.client.auth.mfa.challenge(
    factorId: factorId,
  );
  return Supabase.instance.client.auth.mfa.verify(
    factorId: factorId,
    challengeId: challenge.id,
    code: code.trim(),
  );
}
