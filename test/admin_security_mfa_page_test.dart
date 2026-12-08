import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/config/device_login_admin_qr_config.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_security_mfa_page.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_mfa_enroll.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

void main() {
  test('humanize MFA: codice invalido senza secret', () {
    final msg = humanizeAdminMfaAuthError(Exception('Invalid TOTP code'));
    expect(msg.toLowerCase(), contains('codice'));
    expect(msg.toLowerCase(), isNot(contains('secret')));
  });

  test('humanize MFA: rete', () {
    expect(
      humanizeAdminMfaAuthError(Exception('SocketException: network')),
      contains('rete'),
    );
  });

  test('etichette stato A/B/C coerenti con enum', () {
    expect(AdminMfaSetupState.none.name, 'none');
    expect(AdminMfaSetupState.pendingUnverified.name, 'pendingUnverified');
    expect(AdminMfaSetupState.verified.name, 'verified');
  });

  test('humanize MFA: factor già presente senza secret', () {
    final msg = humanizeAdminMfaAuthError(
      Exception('factor already exists / duplicate'),
    );
    expect(msg.toLowerCase(), contains('già'));
    expect(msg.toLowerCase(), isNot(contains('secret')));
  });

  test('humanize MFA: sessione/challenge scaduta', () {
    expect(
      humanizeAdminMfaAuthError(Exception('session expired')),
      contains('Sessione scaduta'),
    );
    expect(
      humanizeAdminMfaAuthError(Exception('MFA challenge expired')),
      contains('Challenge scaduta'),
    );
  });

  testWidgets('pagina MFA: accesso negato se flag OFF o non admin', (
    tester,
  ) async {
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
      staffRole: StaffSchoolRole.staff,
    );
    addTearDown(() {
      staffAccessNotifier.value = StaffAccessSnapshot.initial();
    });

    await tester.pumpWidget(const MaterialApp(home: AdminSecurityMfaPage()));
    await tester.pumpAndSettle();

    // Con flag default OFF o ruolo non admin: messaggio di blocco.
    expect(find.byType(AdminSecurityMfaPage), findsOneWidget);
    expect(DeviceLoginAdminQrConfig.enabled, isFalse);
    expect(find.textContaining('non attiva'), findsOneWidget);
  });
}
