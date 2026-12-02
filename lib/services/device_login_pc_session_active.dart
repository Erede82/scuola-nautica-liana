/// Filtro client delle sessioni PC QR **effettivamente attive**.
///
/// L’Edge `device-login-revoke` action=`list` restituisce ancora le righe con
/// solo `revoked_at IS NULL` (non tocca i record storici). L’UI non deve
/// mostrare sessioni già scadute per `expires_at` / `idle_expires_at`.
///
/// Righe legacy senza `expires_at` non sono considerate attive in UI
/// (difesa igienica; non sostituisce Hook/Edge/RLS).
///
/// Non cancella nulla sul server. Non altera timeout idle 5m / absolute 12h.
abstract final class DeviceLoginPcSessionActive {
  /// True se la sessione è ancora utilizzabile ora.
  static bool isEffectivelyActive(
    Map<String, dynamic> session, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now().toUtc();
    if (_isSet(session['revoked_at'])) return false;
    final expiresAt = _parseTs(session['expires_at']);
    final idleExpiresAt = _parseTs(session['idle_expires_at']);
    // Fail-closed UI: entrambe le scadenze obbligatorie e future.
    if (expiresAt == null || idleExpiresAt == null) return false;
    if (!expiresAt.isAfter(clock)) return false;
    if (!idleExpiresAt.isAfter(clock)) return false;
    return true;
  }

  /// Filtra l’elenco Edge mantenendo solo sessioni valide.
  static List<Map<String, dynamic>> filterActive(
    Iterable<Map<String, dynamic>> sessions, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now().toUtc();
    return [
      for (final s in sessions)
        if (isEffectivelyActive(s, now: clock)) s,
    ];
  }

  static bool _isSet(Object? value) {
    if (value == null) return false;
    final t = value.toString().trim();
    return t.isNotEmpty && t.toLowerCase() != 'null';
  }

  static DateTime? _parseTs(Object? raw) {
    if (raw == null) return null;
    final t = raw.toString().trim();
    if (t.isEmpty) return null;
    return DateTime.tryParse(t)?.toUtc();
  }
}
