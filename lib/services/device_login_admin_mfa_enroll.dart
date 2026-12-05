import 'package:supabase_flutter/supabase_flutter.dart';

/// Enrollment / step-up MFA TOTP per QR gestionale (client).
/// L’autorizzazione finale resta sull’Edge approve (aal2 + amr totp).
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
}

Future<List<Factor>> listVerifiedTotpFactors() async {
  final factors = await Supabase.instance.client.auth.mfa.listFactors();
  return factors.totp.where((f) => f.status == FactorStatus.verified).toList();
}

Future<bool> hasVerifiedTotpFactor() async {
  final list = await listVerifiedTotpFactors();
  return list.isNotEmpty;
}

/// Avvia enrollment TOTP (richiede sessione autenticata; tipicamente aal1).
Future<DeviceLoginAdminMfaEnrollResult> beginTotpEnrollment({
  String friendlyName = 'Liana gestionale',
}) async {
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

/// Step-up su fattore già verificati.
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
