/// Feature flag QR gestionale amministratore.
///
/// Default OFF. Si attiva SOLO a compile-time con:
/// `--dart-define=DEVICE_LOGIN_ADMIN_QR=true`
/// (build staging dedicata). Non leggibile da URL/query/localStorage.
///
/// Il flag UI non sostituisce i controlli Edge/Hook/RLS.
abstract final class DeviceLoginAdminQrConfig {
  /// Master switch UI + client admin Edge.
  static const bool enabled = bool.fromEnvironment(
    'DEVICE_LOGIN_ADMIN_QR',
    defaultValue: false,
  );

  /// Solo `school_admin` (fonte `school_user_roles`).
  static const Set<String> authorizedDbRoles = {'school_admin'};
}
