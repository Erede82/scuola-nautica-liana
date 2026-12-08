import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_qr_context.dart';

void main() {
  test('desktop web → no scanner (shared + admin alias)', () {
    expect(
      canOfferQrScanner(
        isDesktopWebOverride: true,
        isArmedQrPcSessionOverride: false,
      ),
      isFalse,
    );
    expect(
      canOfferAdminQrScanner(
        isDesktopWebOverride: true,
        isArmedQrPcSessionOverride: false,
      ),
      isFalse,
    );
    expect(
      classifyDeviceLoginClient(
        isDesktopWebOverride: true,
        isArmedQrPcSessionOverride: false,
      ),
      DeviceLoginClientKind.desktopComputer,
    );
    expect(
      classifyAdminDeviceLoginClient(
        isDesktopWebOverride: true,
        isArmedQrPcSessionOverride: false,
      ),
      AdminDeviceLoginClientKind.desktopComputer,
    );
  });

  test('phone context → scanner ok (shared + admin alias)', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(
        canOfferQrScanner(
          isDesktopWebOverride: false,
          isArmedQrPcSessionOverride: false,
        ),
        isTrue,
      );
      expect(
        canOfferAdminQrScanner(
          isDesktopWebOverride: false,
          isArmedQrPcSessionOverride: false,
        ),
        isTrue,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('sessione QR-PC armata → no scanner anche se non desktop override', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      expect(
        canOfferQrScanner(
          isDesktopWebOverride: false,
          isArmedQrPcSessionOverride: true,
        ),
        isFalse,
      );
      expect(
        canOfferAdminQrScanner(
          isDesktopWebOverride: false,
          isArmedQrPcSessionOverride: true,
        ),
        isFalse,
      );
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('lock PC solo con override sessione armata (audience check runtime)', () {
    expect(canOfferAdminPcSessionLock(isArmedQrPcSessionOverride: false), isFalse);
  });

  test('admin e shared restano allineati su stesse override', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      for (final desktop in [true, false]) {
        for (final armed in [true, false]) {
          expect(
            canOfferAdminQrScanner(
              isDesktopWebOverride: desktop,
              isArmedQrPcSessionOverride: armed,
            ),
            canOfferQrScanner(
              isDesktopWebOverride: desktop,
              isArmedQrPcSessionOverride: armed,
            ),
          );
        }
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('ridimensionamento finestra irrilevante: desktop web resta no-scanner', () {
    expect(
      canOfferQrScanner(
        isDesktopWebOverride: true,
        isArmedQrPcSessionOverride: false,
      ),
      isFalse,
    );
  });
}
