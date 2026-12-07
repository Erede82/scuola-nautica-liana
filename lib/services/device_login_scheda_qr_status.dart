import '../domain/backoffice/backoffice_enums.dart';

/// Stato «Accesso QR computer» per Scheda 360 (allineato a Edge approve/exchange).
///
/// Gate unico: `registration_status == active` + Auth collegato.
/// `is_test_account` non blocca il QR (solo etichetta gestionale).
enum StudentSchedaQrAvailability {
  available,
  unavailable,
}

/// Capacità staff sulla Scheda 360 per sessioni PC allievo.
///
/// Oggi manca un’Edge staff scoped su `student_user_id` altrui:
/// list/revoke restano sul JWT dell’allievo (`device-login-revoke`).
enum StudentSchedaQrSessionsCapability {
  /// Nessuna lettura/revoca staff dalla Scheda 360.
  unsupportedByStaffApi,

  /// Riservato a future Edge staff (non abilitato senza deploy autorizzato).
  staffListAndRevoke,
}

class StudentSchedaQrStatus {
  const StudentSchedaQrStatus({
    required this.availability,
    required this.statusLabel,
    required this.registrationStatus,
    required this.isTestAccount,
    required this.hasLinkedAuth,
    required this.sessionsCapability,
    this.unavailableReason,
    this.activationHint,
  });

  final StudentSchedaQrAvailability availability;
  final String statusLabel;
  final StudentRegistrationStatus registrationStatus;
  final bool isTestAccount;
  final bool hasLinkedAuth;
  final StudentSchedaQrSessionsCapability sessionsCapability;

  /// Motivo effettivo se [availability] è [StudentSchedaQrAvailability.unavailable].
  final String? unavailableReason;

  /// Punta al flusso iscrizione esistente (Attiva percorso), senza bypass Edge.
  final String? activationHint;

  bool get isAvailable =>
      availability == StudentSchedaQrAvailability.available;

  bool get canShowStaffSessionControls =>
      sessionsCapability ==
      StudentSchedaQrSessionsCapability.staffListAndRevoke;
}

/// Calcolo puro dello stato QR Scheda 360.
StudentSchedaQrStatus computeStudentSchedaQrStatus({
  required StudentRegistrationStatus registrationStatus,
  required bool isTestAccount,
  String? linkedAuthUserId,
  StudentSchedaQrSessionsCapability sessionsCapability =
      StudentSchedaQrSessionsCapability.unsupportedByStaffApi,
}) {
  final hasAuth =
      linkedAuthUserId != null && linkedAuthUserId.trim().isNotEmpty;

  if (!hasAuth) {
    return StudentSchedaQrStatus(
      availability: StudentSchedaQrAvailability.unavailable,
      statusLabel: 'Non disponibile',
      registrationStatus: registrationStatus,
      isTestAccount: isTestAccount,
      hasLinkedAuth: false,
      sessionsCapability: sessionsCapability,
      unavailableReason: 'Account app non collegato (Auth assente).',
      activationHint:
          'Collegare l’account Auth allievo prima di attivare l’iscrizione.',
    );
  }

  switch (registrationStatus) {
    case StudentRegistrationStatus.active:
      return StudentSchedaQrStatus(
        availability: StudentSchedaQrAvailability.available,
        statusLabel: 'Disponibile',
        registrationStatus: registrationStatus,
        isTestAccount: isTestAccount,
        hasLinkedAuth: true,
        sessionsCapability: sessionsCapability,
      );
    case StudentRegistrationStatus.pending:
      return StudentSchedaQrStatus(
        availability: StudentSchedaQrAvailability.unavailable,
        statusLabel: 'Non disponibile',
        registrationStatus: registrationStatus,
        isTestAccount: isTestAccount,
        hasLinkedAuth: true,
        sessionsCapability: sessionsCapability,
        unavailableReason:
            'Iscrizione non attiva (in attesa). Il QR richiede stato Attivo.',
        activationHint:
            'Usare «Attiva percorso» nelle azioni iscrizione (stesso flusso esistente).',
      );
    case StudentRegistrationStatus.suspended:
      return StudentSchedaQrStatus(
        availability: StudentSchedaQrAvailability.unavailable,
        statusLabel: 'Non disponibile',
        registrationStatus: registrationStatus,
        isTestAccount: isTestAccount,
        hasLinkedAuth: true,
        sessionsCapability: sessionsCapability,
        unavailableReason: 'Iscrizione sospesa: QR bloccato da Edge e UI.',
      );
    case StudentRegistrationStatus.completed:
      return StudentSchedaQrStatus(
        availability: StudentSchedaQrAvailability.unavailable,
        statusLabel: 'Non disponibile',
        registrationStatus: registrationStatus,
        isTestAccount: isTestAccount,
        hasLinkedAuth: true,
        sessionsCapability: sessionsCapability,
        unavailableReason:
            'Percorso completato: Edge approve accetta solo iscrizione attiva.',
      );
    case StudentRegistrationStatus.withdrawn:
      return StudentSchedaQrStatus(
        availability: StudentSchedaQrAvailability.unavailable,
        statusLabel: 'Non disponibile',
        registrationStatus: registrationStatus,
        isTestAccount: isTestAccount,
        hasLinkedAuth: true,
        sessionsCapability: sessionsCapability,
        unavailableReason: 'Iscrizione ritirata: QR non disponibile.',
      );
  }
}
