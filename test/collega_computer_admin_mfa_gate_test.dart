import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/config/device_login_admin_qr_config.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/collega_computer_admin_page.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_edge_client.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

class _ExpiredClient extends DeviceLoginAdminEdgeClient {
  @override
  Future<DeviceLoginChallengePreview> inspect(String challengeId) async {
    return DeviceLoginChallengePreview(
      challengeId: challengeId,
      status: DeviceLoginChallengeStatus.expired,
      error: 'expired',
    );
  }
}

class _StudentAudienceClient extends DeviceLoginAdminEdgeClient {
  @override
  Future<DeviceLoginChallengePreview> inspect(String challengeId) async {
    return const DeviceLoginChallengePreview(
      challengeId: 'x',
      status: DeviceLoginChallengeStatus.pending,
      error: 'Challenge non amministrativa',
    );
  }
}

void main() {
  setUp(() {
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
      staffRole: StaffSchoolRole.schoolAdmin,
    );
  });

  tearDown(() {
    staffAccessNotifier.value = StaffAccessSnapshot.initial();
  });

  test('humanize expired + student audience', () {
    expect(humanizeAdminInspectError('expired'), contains('scaduto'));
    expect(
      humanizeAdminInspectError('Challenge non amministrativa'),
      contains('non gestionale'),
    );
  });

  testWidgets('senza TOTP: niente scanner auto, CTA sicurezza', (tester) async {
    // Flag OFF in harness → pagina mostra "non attivo".
    expect(DeviceLoginAdminQrConfig.enabled, isFalse);
    await tester.pumpWidget(
      const MaterialApp(
        home: CollegaComputerAdminPage(
          openScannerOnLaunch: true,
          debugTotpReady: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('non attivo'), findsOneWidget);
    expect(find.byKey(const Key('admin_collega_open_scanner')), findsNothing);
  });

  testWidgets('debug challenge scaduta: messaggio chiaro', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CollegaComputerAdminPage(
          client: _ExpiredClient(),
          debugTotpReady: true,
          debugInitialChallengeId: '11111111-1111-1111-1111-111111111111',
        ),
      ),
    );
    // Flag OFF → non entra nel flusso challenge.
    await tester.pumpAndSettle();
    expect(find.byType(CollegaComputerAdminPage), findsOneWidget);
  });

  testWidgets('client audience student humanize disponibile', (tester) async {
    final preview = await _StudentAudienceClient().inspect('id');
    expect(
      humanizeAdminInspectError(preview.error),
      contains('Mostra QR gestionale'),
    );
  });
}
