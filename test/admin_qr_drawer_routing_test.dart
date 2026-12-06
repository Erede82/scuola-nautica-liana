import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/config/device_login_admin_qr_config.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';
import 'package:scuola_nautica_liana/pages/collega_computer_admin_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

/// Con flag OFF (default test) le voci admin QR non compaiono.
/// Verifica che la voce allievi non si chiami più in modo confondibile.
void main() {
  test('flag default OFF nel harness test', () {
    expect(DeviceLoginAdminQrConfig.enabled, isFalse);
  });

  testWidgets('drawer admin: QR allievi sul PC; senza Collega admin se flag OFF', (
    tester,
  ) async {
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
      staffRole: StaffSchoolRole.schoolAdmin,
    );
    addTearDown(() {
      staffAccessNotifier.value = StaffAccessSnapshot.initial();
    });

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: AdminHomePage()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Apri il menu'));
    await tester.pumpAndSettle();

    expect(find.text('QR allievi sul PC'), findsOneWidget);
    // Con DEVICE_LOGIN_ADMIN_QR=false le voci admin non sono nel drawer.
    expect(find.text('Mostra QR gestionale sul PC'), findsNothing);
    // "Collega un computer" admin non deve essere la pagina PC allievi.
    expect(find.byType(CollegaComputerAdminPage), findsNothing);
  });
}
