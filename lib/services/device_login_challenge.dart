/// Challenge QR login PC — modello locale (mock) o Edge Functions.
///
/// QR / payload pubblico: solo [challengeId] opaco.
/// [pcSecret] resta esclusivamente sul browser PC.
enum DeviceLoginChallengeStatus {
  pending,
  approved,
  denied,
  expired,
  consumed,
  cancelled,
}

class DeviceLoginChallenge {
  const DeviceLoginChallenge({
    required this.challengeId,
    required this.pcSecret,
    required this.expiresAt,
    required this.status,
    this.studentUserId,
  });

  final String challengeId;
  final String pcSecret;
  final DateTime expiresAt;
  final DeviceLoginChallengeStatus status;
  final String? studentUserId;

  /// Contenuto QR: solo id opaco (mai secret/token).
  String get qrPayload => challengeId;
}

class DeviceLoginSessionTokens {
  const DeviceLoginSessionTokens({
    required this.accessToken,
    required this.refreshToken,
  });

  final String accessToken;
  final String refreshToken;
}

class DeviceLoginExchangeResult {
  const DeviceLoginExchangeResult({
    required this.status,
    this.session,
    this.error,
    this.pcSessionId,
    this.pcSessionExpiresAt,
    this.sessionMode,
  });

  final DeviceLoginChallengeStatus status;
  final DeviceLoginSessionTokens? session;
  final String? error;
  final String? pcSessionId;
  final DateTime? pcSessionExpiresAt;
  final String? sessionMode;
}

class DeviceLoginChallengePreview {
  const DeviceLoginChallengePreview({
    required this.challengeId,
    required this.status,
    this.requesterLabel,
    this.sessionMode,
    this.expiresAt,
    this.error,
  });

  final String challengeId;
  final DeviceLoginChallengeStatus status;
  final String? requesterLabel;
  final String? sessionMode;
  final DateTime? expiresAt;
  final String? error;
}

abstract class DeviceLoginChallengeService {
  Future<DeviceLoginChallenge> createChallenge({
    String? userAgent,
    String sessionMode = 'standard',
    int? kioskTtlMinutes,
    String? workstationProof,
  });

  Future<DeviceLoginChallengeStatus> approve({
    required String challengeId,
    required String authenticatedStudentUserId,
  });

  Future<DeviceLoginChallengeStatus> deny({
    required String challengeId,
    required String authenticatedStudentUserId,
  });

  Future<DeviceLoginChallengeStatus> cancel({
    required String challengeId,
    required String pcSecret,
  });

  /// Poll / exchange. Restituisce token solo se approved+secret corretto (monouso).
  Future<DeviceLoginExchangeResult> exchange({
    required String challengeId,
    required String pcSecret,
  });

  /// Anteprima autenticata pre-conferma (nessun token).
  Future<DeviceLoginChallengePreview> inspect({
    required String challengeId,
    required String authenticatedStudentUserId,
  });
}
