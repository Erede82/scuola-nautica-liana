import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/config/device_login_admin_qr_config.dart';

void main() {
  test('DEVICE_LOGIN_ADMIN_QR default OFF (no dart-define)', () {
    expect(DeviceLoginAdminQrConfig.enabled, isFalse);
  });

  test('authorized roles solo school_admin', () {
    expect(DeviceLoginAdminQrConfig.authorizedDbRoles, {'school_admin'});
  });
}
