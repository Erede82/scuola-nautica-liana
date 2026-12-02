import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/accedi_da_pc_page.dart';
import 'package:scuola_nautica_liana/services/device_login_pc_session_guard.dart';
import 'package:scuola_nautica_liana/services/school_pc_collaudo_gate.dart';
import 'package:scuola_nautica_liana/widgets/device_login_pc_qr_panel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    DeviceLoginPcSessionGuard.instance.disarm();
  });

  test('AccediDaPc e pannello default: school_kiosk OFF', () {
    const page = AccediDaPcPage();
    expect(page.schoolKiosk, isFalse);
    const panel = DeviceLoginPcQrPanel();
    expect(panel.schoolKiosk, isFalse);
  });

  test('guard: idle 4/5 anche su session_mode=standard (QR universale)', () {
    final guard = DeviceLoginPcSessionGuard.instance;
    var warnings = 0;
    guard.arm(
      pcSessionId: 'pc-sess-std',
      sessionMode: 'standard',
      inactivityTimeout: const Duration(minutes: 5),
      warningBeforeLogout: const Duration(minutes: 1),
      onInactivityWarning: () => warnings++,
    );
    expect(guard.isArmed, isTrue);
    expect(guard.isQrPcSession, isTrue);
    expect(guard.isSchoolKiosk, isFalse);
    expect(DeviceLoginPcSessionGuard.defaultInactivity, const Duration(minutes: 5));
    expect(
      guard.inactivityTimeout - guard.warningBeforeLogout,
      const Duration(minutes: 4),
    );
    expect(warnings, 0);
  });

  test('senza pcSessionId arm() non arma (serve armLocalDesktopIdle)', () {
    final guard = DeviceLoginPcSessionGuard.instance;
    guard.arm(
      pcSessionId: null,
      sessionMode: 'standard',
    );
    expect(guard.isArmed, isFalse);
    expect(guard.isQrPcSession, isFalse);
  });

  test('contratto: gate collaudo e UI admin OFF', () {
    expect(SchoolPcCollaudoGate.featureEnabled, isFalse);
    expect(SchoolPcCollaudoGate.adminUiVisible, isFalse);
    expect(const DeviceLoginPcQrPanel().schoolKiosk, isFalse);
  });
}
