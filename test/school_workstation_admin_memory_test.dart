import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/device_login/school_workstation.dart';
import 'package:scuola_nautica_liana/pages/backoffice/school_workstations_admin_page.dart';
import 'package:scuola_nautica_liana/pages/accedi_da_pc_page.dart';
import 'package:scuola_nautica_liana/services/school_workstation_admin_service.dart';
import 'package:scuola_nautica_liana/widgets/device_login_pc_qr_panel.dart';

void main() {
  late SchoolWorkstationAdminMemoryService svc;

  setUp(() {
    svc = SchoolWorkstationAdminMemoryService();
  });

  test('feature gate e school_kiosk restano OFF', () {
    expect(SchoolWorkstationsAdminPage.featureEnabled, isFalse);
    expect(const DeviceLoginPcQrPanel().schoolKiosk, isFalse);
    expect(const AccediDaPcPage(schoolKiosk: false).schoolKiosk, isFalse);
  });

  test('1-2: create postazione + codice monouso + claim proof', () async {
    final grant = await svc.createWorkstation(label: 'Aula 1');
    expect(grant.code.length, 8);
    expect(grant.workstationId, isNotEmpty);

    final proof = await svc.claimWithCode(code: grant.code);
    expect(proof.proof.startsWith('proof_'), isTrue);
    expect(proof.workstationId, grant.workstationId);
    expect(proof.label, 'Aula 1');

    // Monouso: secondo claim fallisce.
    await expectLater(
      svc.claimWithCode(code: grant.code),
      throwsA(isA<StateError>()),
    );
  });

  test('3: postazione revocata → claim/grant negati', () async {
    final grant = await svc.createWorkstation(label: 'PC-B');
    await svc.revokeWorkstation(workstationId: grant.workstationId);
    final list = await svc.listWorkstations();
    expect(list.single.status, SchoolWorkstationStatus.revoked);
    await expectLater(
      svc.claimWithCode(code: grant.code),
      throwsA(isA<StateError>()),
    );
    await expectLater(
      svc.issueGrant(workstationId: grant.workstationId),
      throwsA(isA<StateError>()),
    );
  });

  test('4-5: riassociazione con nuovo grant su postazione attiva', () async {
    final first = await svc.createWorkstation(label: 'PC-C');
    await svc.claimWithCode(code: first.code);
    final second = await svc.issueGrant(workstationId: first.workstationId);
    expect(second.code, isNot(equals(first.code)));
    final proof = await svc.claimWithCode(code: second.code);
    expect(proof.workstationId, first.workstationId);
  });

  test('lista: etichetta e stato autorizzazione', () async {
    await svc.createWorkstation(label: 'Lab');
    final list = await svc.listWorkstations();
    expect(list, hasLength(1));
    expect(list.first.label, 'Lab');
    expect(list.first.isActive, isTrue);
    expect(list.first.revokedAt, isNull);
  });
}
