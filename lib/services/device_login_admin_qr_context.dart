import 'package:flutter/foundation.dart';

import 'device_login_pc_session_guard.dart';

/// Classificazione client device-login (allievo e admin).
///
/// Non basata sulla larghezza schermo: piattaforma + sessione QR-PC armata.
///
/// - Cellulare (iOS/Android nativo o web): può offrire lo scanner.
/// - Desktop/web non iOS (es. Mac Safari): computer destinazione, no scanner.
/// - Sessione QR-PC armata: sempre destinazione.
enum DeviceLoginClientKind {
  /// iPhone/Android (nativo o PWA): può offrire lo scanner.
  phone,

  /// Desktop/web non iOS: computer, non scanner.
  desktopComputer,
}

/// Alias storico admin (stesso enum condiviso).
typedef AdminDeviceLoginClientKind = DeviceLoginClientKind;

/// Classificazione contestuale (piattaforma + tipo sessione PC).
DeviceLoginClientKind classifyDeviceLoginClient({
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
}) {
  final desktopWeb = isDesktopWebOverride ??
      DeviceLoginPcSessionGuard.isDesktopWebIdleTarget;
  final armedPc = isArmedQrPcSessionOverride ??
      DeviceLoginPcSessionGuard.instance.isQrPcSession;

  if (armedPc) return DeviceLoginClientKind.desktopComputer;
  if (desktopWeb) return DeviceLoginClientKind.desktopComputer;

  if (!kIsWeb) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.android:
        return DeviceLoginClientKind.phone;
      default:
        return DeviceLoginClientKind.desktopComputer;
    }
  }

  // Web su iPhone/iPad: defaultTargetPlatform == iOS → phone.
  if (defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android) {
    return DeviceLoginClientKind.phone;
  }
  return DeviceLoginClientKind.desktopComputer;
}

/// Alias admin → stessa classificazione condivisa.
AdminDeviceLoginClientKind classifyAdminDeviceLoginClient({
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
}) {
  return classifyDeviceLoginClient(
    isDesktopWebOverride: isDesktopWebOverride,
    isArmedQrPcSessionOverride: isArmedQrPcSessionOverride,
  );
}

/// True solo se ha senso offrire «Apri scanner» (fotocamera).
bool canOfferQrScanner({
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
}) {
  return classifyDeviceLoginClient(
        isDesktopWebOverride: isDesktopWebOverride,
        isArmedQrPcSessionOverride: isArmedQrPcSessionOverride,
      ) ==
      DeviceLoginClientKind.phone;
}

/// Alias admin → stesso gate scanner condiviso.
bool canOfferAdminQrScanner({
  bool? isDesktopWebOverride,
  bool? isArmedQrPcSessionOverride,
}) {
  return canOfferQrScanner(
    isDesktopWebOverride: isDesktopWebOverride,
    isArmedQrPcSessionOverride: isArmedQrPcSessionOverride,
  );
}

/// True se la sessione PC QR admin è armata e può essere revocata server-side.
bool canOfferAdminPcSessionLock({bool? isArmedQrPcSessionOverride}) {
  final armed = isArmedQrPcSessionOverride ??
      DeviceLoginPcSessionGuard.instance.isQrPcSession;
  if (!armed) return false;
  final audience = DeviceLoginPcSessionGuard.instance.audience;
  return audience == 'admin';
}
