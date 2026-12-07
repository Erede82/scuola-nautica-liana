import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_qr_context.dart';

void main() {
  test('desktop web → no scanner', () {
    expect(
      canOfferAdminQrScanner(
        isDesktopWebOverride: true,
        isArmedQrPcSessionOverride: false,
      ),
      isFalse,
    );
    expect(
      classifyAdminDeviceLoginClient(
        isDesktopWebOverride: true,
        isArmedQrPcSessionOverride: false,
      ),
      AdminDeviceLoginClientKind.desktopComputer,
    );
  });

  test('phone context → scanner ok', () {
    expect(
      canOfferAdminQrScanner(
        isDesktopWebOverride: false,
        isArmedQrPcSessionOverride: false,
      ),
      isTrue,
    );
  });

  test('sessione QR-PC armata → no scanner anche se non desktop override', () {
    expect(
      canOfferAdminQrScanner(
        isDesktopWebOverride: false,
        isArmedQrPcSessionOverride: true,
      ),
      isFalse,
    );
  });

  test('lock PC solo con override sessione armata (audience check runtime)', () {
    // Senza guard armata reale: false.
    expect(canOfferAdminPcSessionLock(isArmedQrPcSessionOverride: false), isFalse);
  });
}
