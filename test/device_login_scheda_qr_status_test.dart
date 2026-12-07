import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice_enums.dart';
import 'package:scuola_nautica_liana/services/device_login_scheda_qr_status.dart';

void main() {
  group('computeStudentSchedaQrStatus', () {
    test('pending → non disponibile con motivo iscrizione', () {
      final s = computeStudentSchedaQrStatus(
        registrationStatus: StudentRegistrationStatus.pending,
        isTestAccount: true,
        linkedAuthUserId: 'auth-1',
      );
      expect(s.isAvailable, isFalse);
      expect(s.statusLabel, 'Non disponibile');
      expect(s.unavailableReason, contains('non attiva'));
      expect(s.isTestAccount, isTrue);
      expect(s.activationHint, contains('Attiva percorso'));
    });

    test('active + Auth → disponibile; TEST non blocca', () {
      final s = computeStudentSchedaQrStatus(
        registrationStatus: StudentRegistrationStatus.active,
        isTestAccount: true,
        linkedAuthUserId: 'auth-1',
      );
      expect(s.isAvailable, isTrue);
      expect(s.statusLabel, 'Disponibile');
      expect(s.unavailableReason, isNull);
      expect(s.isTestAccount, isTrue);
    });

    test('active senza Auth → non disponibile', () {
      final s = computeStudentSchedaQrStatus(
        registrationStatus: StudentRegistrationStatus.active,
        isTestAccount: false,
        linkedAuthUserId: null,
      );
      expect(s.isAvailable, isFalse);
      expect(s.unavailableReason, contains('Auth'));
    });

    test('suspended / completed / withdrawn → non idonei', () {
      for (final status in [
        StudentRegistrationStatus.suspended,
        StudentRegistrationStatus.completed,
        StudentRegistrationStatus.withdrawn,
      ]) {
        final s = computeStudentSchedaQrStatus(
          registrationStatus: status,
          isTestAccount: false,
          linkedAuthUserId: 'auth-1',
        );
        expect(s.isAvailable, isFalse, reason: '$status');
        expect(s.unavailableReason, isNotNull);
      }
    });

    test('sessioni staff default unsupported (no escalation)', () {
      final s = computeStudentSchedaQrStatus(
        registrationStatus: StudentRegistrationStatus.active,
        isTestAccount: false,
        linkedAuthUserId: 'auth-1',
      );
      expect(
        s.sessionsCapability,
        StudentSchedaQrSessionsCapability.unsupportedByStaffApi,
      );
      expect(s.canShowStaffSessionControls, isFalse);
    });

    test('capability staff abilitata solo se esplicitamente passata', () {
      final s = computeStudentSchedaQrStatus(
        registrationStatus: StudentRegistrationStatus.active,
        isTestAccount: false,
        linkedAuthUserId: 'auth-1',
        sessionsCapability:
            StudentSchedaQrSessionsCapability.staffListAndRevoke,
      );
      expect(s.canShowStaffSessionControls, isTrue);
    });
  });
}
