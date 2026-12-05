import 'dart:convert';

/// Verifica lato client (UI) che il JWT abbia MFA TOTP recente.
/// L'autorizzazione reale resta sull'Edge (non fidarsi di questo helper solo).
class DeviceLoginAdminMfaStatus {
  const DeviceLoginAdminMfaStatus({
    required this.aal2,
    required this.hasTotpAmr,
    required this.totpFresh,
    this.reason,
  });

  final bool aal2;
  final bool hasTotpAmr;
  final bool totpFresh;
  final String? reason;

  bool get readyForApprove => aal2 && hasTotpAmr && totpFresh;
}

DeviceLoginAdminMfaStatus evaluateAdminMfaJwt(
  String accessToken, {
  DateTime? now,
  int maxAgeSeconds = 5 * 60,
}) {
  final claims = _parseJwtPayload(accessToken);
  if (claims == null) {
    return const DeviceLoginAdminMfaStatus(
      aal2: false,
      hasTotpAmr: false,
      totpFresh: false,
      reason: 'invalid_jwt',
    );
  }
  final aal2 = claims['aal'] == 'aal2';
  final amr = claims['amr'];
  int? totpTs;
  if (amr is List) {
    for (final entry in amr) {
      if (entry is! Map) continue;
      final method = '${entry['method'] ?? ''}';
      if (method == 'totp' || method == 'mfa/totp') {
        final raw = entry['timestamp'];
        final ts = raw is int
            ? raw
            : raw is num
                ? raw.toInt()
                : int.tryParse('$raw');
        if (ts != null) {
          totpTs = totpTs == null ? ts : (ts > totpTs ? ts : totpTs);
        }
      }
    }
  }
  if (!aal2) {
    return DeviceLoginAdminMfaStatus(
      aal2: false,
      hasTotpAmr: totpTs != null,
      totpFresh: false,
      reason: 'aal2_required',
    );
  }
  if (totpTs == null) {
    return const DeviceLoginAdminMfaStatus(
      aal2: true,
      hasTotpAmr: false,
      totpFresh: false,
      reason: 'totp_amr_required',
    );
  }
  final nowSec = (now ?? DateTime.now().toUtc()).millisecondsSinceEpoch ~/ 1000;
  final age = nowSec - totpTs;
  final fresh = age >= 0 && age <= maxAgeSeconds;
  return DeviceLoginAdminMfaStatus(
    aal2: true,
    hasTotpAmr: true,
    totpFresh: fresh,
    reason: fresh ? null : 'totp_stale',
  );
}

Map<String, dynamic>? _parseJwtPayload(String token) {
  try {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    var payload = parts[1].replaceAll('-', '+').replaceAll('_', '/');
    switch (payload.length % 4) {
      case 2:
        payload += '==';
      case 3:
        payload += '=';
    }
    final decoded = utf8.decode(base64.decode(payload));
    final map = jsonDecode(decoded);
    return map is Map<String, dynamic> ? map : null;
  } catch (_) {
    return null;
  }
}
