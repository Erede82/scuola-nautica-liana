import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/accedi_da_pc_page.dart';
import 'package:scuola_nautica_liana/pages/backoffice/school_workstations_admin_page.dart';
import 'package:scuola_nautica_liana/widgets/device_login_pc_qr_panel.dart';

/// Specifica eseguibile del predicato CORRECTED (logica pura, no DB remoto).
bool deviceLoginAccessAllowed({
  required bool lianaPcClaim,
  String? sessionId,
  String? lianaPcSessionId,
  PcSessionRow? rowForSessionId,
}) {
  if (lianaPcClaim) {
    if (sessionId == null || sessionId.isEmpty) return false;
    final row = rowForSessionId;
    if (row == null) return false;
    if (lianaPcSessionId != null && row.id != lianaPcSessionId) return false;
    return row.isActive;
  }
  if (sessionId != null && sessionId.isNotEmpty && rowForSessionId != null) {
    return rowForSessionId.isActive;
  }
  // Personale/iPhone: solo se nessuna riga (tombstone policy: mai hard-delete).
  return true;
}

class PcSessionRow {
  const PcSessionRow({
    required this.id,
    required this.revoked,
    required this.expired,
    required this.idleExpired,
    required this.schoolKiosk,
    required this.workstationOk,
  });

  final String id;
  final bool revoked;
  final bool expired;
  final bool idleExpired;
  final bool schoolKiosk;
  final bool workstationOk;

  bool get isActive {
    if (revoked || expired || idleExpired) return false;
    if (schoolKiosk && !workstationOk) return false;
    return true;
  }
}

void main() {
  test('school_kiosk e admin postazioni restano OFF/non collegati', () {
    expect(const DeviceLoginPcQrPanel().schoolKiosk, isFalse);
    expect(SchoolWorkstationsAdminPage.featureEnabled, isFalse);
    expect(const AccediDaPcPage(), isA<AccediDaPcPage>());
  });

  test('claim PC senza riga → DENY (non iPhone)', () {
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: true,
        sessionId: 'sid-1',
        rowForSessionId: null,
      ),
      isFalse,
    );
  });

  test('claim PC + riga revocata/scaduta/idle/postazione → DENY', () {
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: true,
        sessionId: 'sid-1',
        lianaPcSessionId: 'pc-1',
        rowForSessionId: const PcSessionRow(
          id: 'pc-1',
          revoked: true,
          expired: false,
          idleExpired: false,
          schoolKiosk: true,
          workstationOk: true,
        ),
      ),
      isFalse,
    );
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: true,
        sessionId: 'sid-1',
        rowForSessionId: const PcSessionRow(
          id: 'pc-1',
          revoked: false,
          expired: true,
          idleExpired: false,
          schoolKiosk: false,
          workstationOk: true,
        ),
      ),
      isFalse,
    );
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: true,
        sessionId: 'sid-1',
        rowForSessionId: const PcSessionRow(
          id: 'pc-1',
          revoked: false,
          expired: false,
          idleExpired: true,
          schoolKiosk: true,
          workstationOk: true,
        ),
      ),
      isFalse,
    );
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: true,
        sessionId: 'sid-1',
        rowForSessionId: const PcSessionRow(
          id: 'pc-1',
          revoked: false,
          expired: false,
          idleExpired: false,
          schoolKiosk: true,
          workstationOk: false,
        ),
      ),
      isFalse,
    );
  });

  test('QR standard senza postazione → ALLOW se non revoked/expired/idle', () {
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: true,
        sessionId: 'sid-home',
        lianaPcSessionId: 'pc-home',
        rowForSessionId: const PcSessionRow(
          id: 'pc-home',
          revoked: false,
          expired: false,
          idleExpired: false,
          schoolKiosk: false,
          workstationOk: false,
        ),
      ),
      isTrue,
    );
  });

  test('PC attivo → ALLOW; iPhone senza riga → ALLOW; tombstone revocato senza claim → DENY', () {
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: true,
        sessionId: 'sid-1',
        lianaPcSessionId: 'pc-1',
        rowForSessionId: const PcSessionRow(
          id: 'pc-1',
          revoked: false,
          expired: false,
          idleExpired: false,
          schoolKiosk: true,
          workstationOk: true,
        ),
      ),
      isTrue,
    );
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: false,
        sessionId: 'sid-phone',
        rowForSessionId: null,
      ),
      isTrue,
    );
    expect(
      deviceLoginAccessAllowed(
        lianaPcClaim: false,
        sessionId: 'sid-old-pc',
        rowForSessionId: const PcSessionRow(
          id: 'pc-old',
          revoked: true,
          expired: false,
          idleExpired: false,
          schoolKiosk: false,
          workstationOk: true,
        ),
      ),
      isFalse,
    );
  });
}
