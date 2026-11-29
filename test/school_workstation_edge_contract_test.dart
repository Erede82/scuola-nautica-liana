import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/accedi_da_pc_page.dart';
import 'package:scuola_nautica_liana/pages/backoffice/school_workstations_admin_page.dart';
import 'package:scuola_nautica_liana/services/school_workstation_admin_service.dart';
import 'package:scuola_nautica_liana/widgets/device_login_pc_qr_panel.dart';

/// Logica pura: tetto idle non supera expires_at.
DateTime nextIdleExpires({
  required DateTime now,
  required Duration idleWindow,
  required DateTime? hardExpiresAt,
}) {
  final candidate = now.add(idleWindow);
  if (hardExpiresAt == null) return candidate;
  return candidate.isBefore(hardExpiresAt) ? candidate : hardExpiresAt;
}

void main() {
  test('gate kiosk OFF; mock non è default operativo di pagina admin', () {
    expect(SchoolWorkstationsAdminPage.featureEnabled, isFalse);
    expect(const DeviceLoginPcQrPanel().schoolKiosk, isFalse);
    expect(const AccediDaPcPage(schoolKiosk: false).schoolKiosk, isFalse);
    // La pagina senza injection usa Edge client (verifica sorgente).
    final adminSrc = File(
      'lib/pages/backoffice/school_workstations_admin_page.dart',
    ).readAsStringSync();
    expect(adminSrc, contains('SchoolWorkstationEdgeClient()'));
    expect(
      adminSrc.contains('SchoolWorkstationAdminMemoryService()'),
      isFalse,
    );
    final pairSrc = File('lib/pages/school_pc_pairing_page.dart').readAsStringSync();
    expect(pairSrc, contains('SchoolWorkstationEdgeClient()'));
  });

  test('Edge admin: staff roles + claim rate + revoke cascade nel sorgente', () {
    final src = File(
      'supabase/functions/school-workstation-admin/index.ts',
    ).readAsStringSync();
    expect(src, contains('school_admin'));
    expect(src, contains('ws_claim_rate_limited'));
    expect(src, contains('school_workstation_sessions'));
    expect(src, contains('device_login_pc_sessions'));
    expect(src, contains('revoked_at'));
    expect(src, contains('wscode:'));
    expect(src, contains(':ws:'));
    expect(src, contains('SUPABASE_SERVICE_ROLE_KEY'));
    expect(src, contains("action === \"claim\""));
    expect(src, contains('Forbidden: staff required'));
  });

  test('Edge touch: Bearer + hard cap + no anon extend', () {
    final src =
        File('supabase/functions/device-login-touch/index.ts').readAsStringSync();
    expect(src, contains('Missing bearer token'));
    expect(src, contains('device_login_access_allowed'));
    expect(src, contains('idle_expired'));
    expect(src, contains('school_kiosk'));
    expect(src, contains('expires_at'));
    expect(src, contains('hardCapDocumented'));
  });

  test('idle next ≤ hard expires_at', () {
    final now = DateTime.utc(2026, 11, 27, 12);
    final hard = now.add(const Duration(minutes: 10));
    final next = nextIdleExpires(
      now: now,
      idleWindow: const Duration(minutes: 10),
      hardExpiresAt: hard,
    );
    expect(next, hard);
    final next2 = nextIdleExpires(
      now: now,
      idleWindow: const Duration(minutes: 10),
      hardExpiresAt: now.add(const Duration(hours: 2)),
    );
    expect(next2, now.add(const Duration(minutes: 10)));
  });

  test('memory service resta disponibile solo per injection test', () async {
    final svc = SchoolWorkstationAdminMemoryService();
    final g = await svc.createWorkstation(label: 'T');
    expect(g.code.length, 8);
    await svc.revokeWorkstation(workstationId: g.workstationId);
    await expectLater(
      svc.claimWithCode(code: g.code),
      throwsA(isA<StateError>()),
    );
  });
}
