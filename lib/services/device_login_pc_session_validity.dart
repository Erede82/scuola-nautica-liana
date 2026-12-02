/// Regola fail-closed allineata alla proposta server 2026-12-02.
///
/// Usata per test locali e filtri UI. **Non** sostituisce Hook/RLS/Edge.
abstract final class DeviceLoginPcSessionValidity {
  /// True solo se revoca assente e entrambe le scadenze esistono e sono future.
  static bool isValidPcSession(
    Map<String, dynamic> session, {
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now().toUtc();
    if (_isSet(session['revoked_at'])) return false;
    final expiresAt = _parseTs(session['expires_at']);
    final idleExpiresAt = _parseTs(session['idle_expires_at']);
    if (expiresAt == null || idleExpiresAt == null) return false;
    if (!expiresAt.isAfter(clock)) return false;
    if (!idleExpiresAt.isAfter(clock)) return false;
    return true;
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
