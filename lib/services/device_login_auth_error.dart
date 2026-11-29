/// Classifica errori Auth/refresh per sessioni PC senza indebolire il fail-closed.
enum DeviceLoginAuthFailureKind {
  /// Sessione revocata / Hook ha negato l’emissione (anche se HTTP 500 opaco).
  revokedOrDenied,

  /// Errore di rete o Auth non classificabile: trattare come logout difensivo.
  transientOrUnknown,

  /// Nessun fallimento rilevante.
  none,
}

/// Diagnosi refresh PC revocato: GoTrue può restituire HTTP 500 quando l’Auth Hook
/// risponde 403 (`device_login_session_denied`). Non è un “permesso”: non emette token.
DeviceLoginAuthFailureKind classifyDeviceLoginAuthError(Object error) {
  final s = error.toString().toLowerCase();
  if (s.contains('device_login_session_denied') ||
      s.contains('session_denied') ||
      s.contains('refresh_token_not_found') ||
      s.contains('invalid refresh') ||
      s.contains('invalid_grant')) {
    return DeviceLoginAuthFailureKind.revokedOrDenied;
  }
  // GoTrue a volte mappa il deny Hook in 500 generico.
  if (s.contains('500') ||
      s.contains('status code: 500') ||
      s.contains('internal server error')) {
    return DeviceLoginAuthFailureKind.revokedOrDenied;
  }
  return DeviceLoginAuthFailureKind.transientOrUnknown;
}

bool shouldForceLogoutOnAuthError(Object error) {
  final kind = classifyDeviceLoginAuthError(error);
  return kind == DeviceLoginAuthFailureKind.revokedOrDenied ||
      kind == DeviceLoginAuthFailureKind.transientOrUnknown;
}
