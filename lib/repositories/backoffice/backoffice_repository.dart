import '../../domain/backoffice/backoffice.dart';
import '../../models/license_models.dart';

/// Callback dopo una mutazione: passa la scheda già ricaricata per evitare doppia GET.
typedef BackofficeDetailRefresh =
    Future<void> Function([StudentAdmin360View? updated]);

/// Contratto persistenza backoffice scuola — implementazione mock o Supabase.
///
/// La shell backoffice usa [backofficeRepository] (`backoffice_registry.dart`).
/// Le mutazioni passano da questo contratto; il mock aggiorna [BackofficeDemoStore].
abstract class BackofficeRepository {
  /// Anagrafiche ordinate come restituite dal backend (il mock non garantisce sort).
  ///
  /// [accountFilter] è applicato **nella query** (o equivalente mock), così
  /// paginazione futura e UI restano coerenti. Default: soli ordinari.
  Future<List<StudentProfile>> listStudentProfiles({
    StudentListAccountFilter accountFilter = StudentListAccountFilter.ordinary,
  });

  /// Crea un nuovo allievo da backoffice **senza** account Auth né sessione studente.
  ///
  /// Non usa `register_student_app` né `signUp`. Opzionalmente crea la riga `practice_dossiers`.
  Future<BackofficeNewStudentOutcome> createBackofficeStudent({
    required String firstName,
    required String lastName,
    String? phone,
    String? phoneCountryIso2,
    String? email,
    String? fiscalCode,
    DateTime? birthDate,
    String? birthPlace,
    String? gender,
    String? address,
    String? city,
    String? province,
    String? cap,
    String? enrolledCoursePath,
    String? enrolledLicenseCategory,
    String? notes,
    bool createPracticeDossier = true,
    String? practiceType,
    DateTime? registrationDate,

    /// Se `true` (default), dopo aver creato il dossier assegna anche il numero
    /// di registro via RPC. Per rinnovo/duplicato passare `false`: il fascicolo
    /// viene creato ma NON consuma un numero di registro.
    ///
    /// Se [registryAssignMode] è valorizzato, ha priorità su questo flag.
    bool assignRegistryNumber = true,

    /// Modalità esplicita: automatic / manual / none.
    PracticeRegistryAssignMode? registryAssignMode,

    /// Anno registro esplicito (non derivato dalla sola data odierna).
    int? registryYear,

    /// Progressivo manuale (richiesto se mode=manual).
    int? manualRegistryNumber,

    /// Motivazione per assegnazione manuale/storica (audit).
    String? registryAssignReason,

    /// Classificazione gestionale dopo creazione (opzionale, via RPC admin).
    PracticeRegistryConfirmationStatus? registryConfirmationStatus,

    /// Import storico: non implica Auth/acquisti; solo metadati lato UI/repo.
    bool isHistoricalImport = false,
  });

  /// Assegna progressivo registro pratiche per anno (RPC server).
  ///
  /// [registryYear] esplicito ha priorità sull'anno ricavato dalla data.
  Future<PracticeRegistryAssignment> assignPracticeRegistryNumber({
    required PracticeDossierId practiceDossierId,
    required DateTime registrationDate,
    int? registryYear,
  });

  /// Assegnazione manuale/storica (RPC admin-only).
  Future<PracticeRegistryAssignment> assignPracticeRegistryNumberManual({
    required PracticeDossierId practiceDossierId,
    required int registryYear,
    required int registryNumber,
    required String reason,
    DateTime? registrationDate,
    String source = 'manual',
  });

  /// Rettifica numero registro già assegnato (RPC admin-only).
  ///
  /// Non modifica `practice_number`. Non aggiorna registri ufficiali esterni.
  Future<PracticeRegistryRectification> rectifyPracticeRegistryNumber({
    required PracticeDossierId practiceDossierId,
    required int newRegistryNumber,
    required String reason,
    int? registryYear,
  });

  /// Classificazione gestionale pratica (RPC admin-only).
  Future<PracticeRegistryConfirmationStatus> setPracticeRegistryConfirmationStatus({
    required PracticeDossierId practiceDossierId,
    required PracticeRegistryConfirmationStatus status,
    String? reason,
  });

  /// Flag account TEST (RPC admin-only). Non autorizza cancellazioni.
  Future<bool> setStudentTestAccountFlag({
    required StudentId studentId,
    required bool isTestAccount,
    String? reason,
  });

  /// Precheck email per accesso app (staff-only). Nessun invio email, nessun Auth write.
  ///
  /// [studentId] opzionale: omesso nella nuova pratica prima dell’INSERT anagrafica.
  Future<StudentAppAccessEmailPrecheck> precheckStudentAppAccessEmail({
    required String email,
    StudentId? studentId,
  });

  /// Cerca anagrafica per email (staff). Match case-insensitive. Nessun Auth write.
  Future<StudentProfile?> findStudentProfileByEmail(String email);

  /// Crea utente Auth lato server (Edge Function) e collega `students.user_id` via RPC.
  ///
  /// Default: [StudentAppAccessDeliveryMode.emailInvite] (nessuna password in chiaro).
  /// Con [StudentAppAccessDeliveryMode.temporaryPassword] la password resta solo
  /// in memoria HTTP; non viene mai inviata via email.
  ///
  /// Su conflitto email lancia [StudentAppAccessConflictException] (mai “email inviata”).
  Future<StudentAppAccessCredentials> createStudentAppAccess({
    required StudentId studentId,
    required String email,
    StudentAppAccessDeliveryMode deliveryMode =
        StudentAppAccessDeliveryMode.emailInvite,
    String? temporaryPassword,
  });

  /// Reinvia email di attivazione (invito/confirm) per allievo già collegato.
  Future<StudentAuthEmailResult> resendStudentActivationEmail({
    required StudentId studentId,
  });

  /// Invia email di recupero password Auth per allievo già collegato.
  Future<StudentAuthEmailResult> sendStudentRecoveryEmail({
    required StudentId studentId,
  });

  /// Aggiorna cellulare allievo (E.164 + ISO2). Policy staff esistenti.
  Future<void> updateStudentPhone({
    required StudentId studentId,
    required String phoneE164,
    required String phoneCountryIso2,
  });

  /// Aggiorna anagrafica allievo (scope ALLIEVI.P1A). Solo `students` UPDATE.
  ///
  /// Non tocca Auth, pratiche, documenti, grants, notes, onboarding.
  Future<void> updateStudentAnagrafica({
    required StudentId studentId,
    required String firstName,
    required String lastName,
    required String fiscalCode,
    required DateTime birthDate,
    required String birthPlace,
    required String gender,
    required String address,
    required String city,
    required String province,
    required String cap,
    required String phoneE164,
    required String phoneCountryIso2,
    String? email,
  });

  /// Vista aggregata 360° (stesso significato di [StudentAdmin360View] nel dominio).
  Future<StudentAdmin360View?> getStudentAdmin360(StudentId studentId);

  /// Directory pratiche: fascicoli con dati minimi allievo (**solo SELECT** lato Supabase).
  Future<List<PracticeListItem>> listPracticeDossiers();

  /// Directory guide/agenda: appuntamenti con dati minimi allievo (**solo SELECT** lato Supabase).
  Future<List<GuidanceListItem>> listGuidanceAppointments();

  /// Directory contabile: tutti gli incassi con dati minimi allievo (**solo SELECT** lato Supabase).
  Future<List<AccountingPaymentListItem>> listAccountingPayments();

  /// Crea un URL temporaneo read-only per un documento allievo in bucket privato.
  Future<String> createStudentDocumentSignedUrl(String storagePath);

  /// Crea un URL temporaneo read-only per una foto allievo in bucket privato.
  Future<String> createStudentPhotoSignedUrl(String storagePath);

  Future<StudentDocument> uploadStudentDocument({
    required StudentId studentId,
    PracticeDossierId? practiceDossierId,
    required String documentType,
    required String title,
    required String fileName,
    required List<int> bytes,
    String? mimeType,
    DateTime? expiresAt,
    String? notes,
  });

  /// Elimina documento allievo (record DB + file storage se presente).
  Future<void> deleteStudentDocument({
    required String documentId,
    String? storagePath,
  });

  /// Segna un requisito checklist come non necessario per il fascicolo pratica.
  Future<void> setPracticeDocumentRequirementWaived({
    required StudentId studentId,
    required PracticeDossierId practiceDossierId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
    String? note,
  });

  /// Rimuove l'esenzione "non necessario" per un requisito checklist.
  Future<void> clearPracticeDocumentRequirementWaiver({
    required StudentId studentId,
    required PracticeDossierId practiceDossierId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
  });

  Future<StudentPhoto> uploadStudentPhoto({
    required StudentId studentId,
    required String photoKind,
    required String fileName,
    required List<int> bytes,
    String? mimeType,
    String? notes,
  });

  Future<void> setLessonSheetUnlocked({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
    required bool unlocked,
  });

  /// Sblocca o blocca tutte le schede quiz di una lezione (scrittura bulk).
  Future<void> setLessonSheetsUnlockedForLesson({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetCount,
    required bool unlocked,
  });

  Future<void> setExamQuizAccessForCategory({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required bool examUnlocked,
  });

  Future<void> setErrorReviewTopicAssignment({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required bool topicUnlocked,
    String? didacticNote,
  });

  Future<void> addPayment({
    required StudentId studentId,
    required int amountCents,
    required PaymentMethod method,
    required DateTime receivedAt,
    String? notes,
    String? receiptReference,
    String? idempotencyKey,
  });

  Future<void> addGuidanceAppointment({
    required StudentId studentId,
    required DateTime lessonDate,
    DateTime? startTime,
    DateTime? endTime,
    String? instructorName,
    required GuidanceLessonType lessonType,
    String? notes,
  });

  /// Aggiorna solo l’esito operativo di un appuntamento guida (staff).
  Future<void> updateGuidanceAppointmentOutcome({
    required AppointmentId appointmentId,
    required AppointmentCompletionOutcome outcome,
  });

  /// Aggiorna data/orari/istruttore/note di una guida esistente.
  Future<void> updateGuidanceAppointment({
    required AppointmentId appointmentId,
    required StudentId studentId,
    required DateTime lessonDate,
    DateTime? startTime,
    DateTime? endTime,
    String? instructorName,
    String? notes,
  });

  /// Elimina una guida dall’agenda (hard delete controllato lato repository).
  Future<void> deleteGuidanceAppointment({
    required AppointmentId appointmentId,
  });

  Future<void> addInternalNote({
    required StudentId studentId,
    required String body,
    String? authorStaffName,
    StaffNoteCategory category = StaffNoteCategory.general,
  });

  Future<void> updateProfileLegacyInternalNote({
    required StudentId studentId,
    String? internalNotes,
  });

  Future<void> addExamAttemptRecord({
    required StudentId studentId,
    required ExamAttemptType examType,
    required ExamAttemptResult result,
    DateTime? examDate,
    String? scoreOrLabel,
    String? notes,
  });

  Future<void> updatePracticeDossier({
    required StudentId studentId,
    String? practiceNumber,
    String? licenseNumber,
    DateTime? issueDate,
    DateTime? expirationDate,
    LicenseDocumentStatus? documentStatus,
    PracticeFileStatus? practiceStatus,
    String? authorityNotes,
  });

  /// Inserimento manuale evento audit (opzionale; la mutazione può loggare lato server).
  Future<void> appendActivityEvent(BackofficeActivityEvent event);

  /// Stato operativo onboarding (segreteria).
  Future<void> updateStudentOnboardingStatus({
    required StudentId studentId,
    required StudentOnboardingStatus status,
    String? onboardingNotes,
    String? activityTitle,
    String? activityDescription,
  });

  /// Registra primo contatto con l’allievo.
  Future<void> markStudentFirstContacted(StudentId studentId);

  /// Imposta la quota iscrizione attesa (ricalcola residuo con incassi esistenti).
  Future<void> setStudentRegistrationFeeCents({
    required StudentId studentId,
    required int registrationFeeCents,
  });

  /// Attiva il percorso (iscrizione attiva + onboarding in corso).
  Future<void> activateStudentCourse(StudentId studentId);
}
