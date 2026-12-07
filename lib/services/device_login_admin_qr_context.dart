import 'package:flutter/foundation.dart';

import 'device_login_pc_session_guard.dart';

/// Contesto client per QR gestionale (non basato solo sulla larghezza schermo).
///
/// - Cellulare: scanner + MFA.
/// - PC non autenticato: mostra QR (login).
/// - PC già autenticato / sessione QR-PC: niente scanner fotocamera.
enum AdminDeviceLoginClientKind {
  /// iPhone/Android (nativo o PWA): può offrire lo scanner.
  phone,

  /// Desktop/web non iOS: computer, non scanner.
  desktopComputer,
}

/// Classificazione contestuale (piattaforma + tipo sessione PC).
AdminDeviceLoginClientKind classifyAdminDeviceLoginClient({
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
}) {
  final desktopWeb = isDesktopWebOverride ??
      DeviceLoginPcSessionGuard.isDesktopWebIdleTarget;
  final armedPc = isArmedQrPcSessionOverride ??
      DeviceLoginPcSessionGuard.instance.isQrPcSession;

  if (armedPc) return AdminDeviceLoginClientKind.desktopComputer;
  if (desktopWeb) return AdminDeviceLoginClientKind.desktopComputer;

  if (!kIsWeb) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.android:
        return AdminDeviceLoginClientKind.phone;
      default:
        return AdminDeviceLoginClientKind.desktopComputer;
    }
  }

  // Web su iPhone/iPad: defaultTargetPlatform == iOS → phone.
  if (defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android) {
    return AdminDeviceLoginClientKind.phone;
  }
  return AdminDeviceLoginClientKind.desktopComputer;
}

/// True solo se ha senso offrire «Apri scanner» (fotocamera).
bool canOfferAdminQrScanner({
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
}) {
  return classifyAdminDeviceLoginClient(
        isDesktopWebOverride: isDesktopWebOverride,
        isArmedQrPcSessionOverride: isArmedQrPcSessionOverride,
      ) ==
      AdminDeviceLoginClientKind.phone;
}

/// True se la sessione PC QR admin è armata e può essere revocata server-side.
bool canOfferAdminPcSessionLock({bool? isArmedQrPcSessionOverride}) {
  final armed = isArmedQrPcSessionOverride ??
      DeviceLoginPcSessionGuard.instance.isQrPcSession;
  if (!armed) return false;
  final audience = DeviceLoginPcSessionGuard.instance.audience;
  return audience == 'admin';
}
