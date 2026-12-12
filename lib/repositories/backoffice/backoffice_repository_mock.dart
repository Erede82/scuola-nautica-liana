import '../../data/backoffice_mock/backoffice_demo_store.dart';
import '../../domain/backoffice/backoffice.dart';
import '../../models/license_models.dart';
import 'backoffice_repository.dart';
import 'backoffice_supabase_write_helpers.dart';

/// Adattatore [BackofficeRepository] → [BackofficeDemoStore] (memoria / demo).
///
/// Nessuna rete; mantiene allineamento 1:1 con le API dello store mock attuale.
class BackofficeRepositoryMock implements BackofficeRepository {
  BackofficeRepositoryMock({BackofficeDemoStore? store})
    : _store = store ?? backofficeDemoStore;

  final BackofficeDemoStore _store;

  @override
  Future<List<StudentProfile>> listStudentProfiles({
    StudentListAccountFilter accountFilter = StudentListAccountFilter.ordinary,
  }) async {
    return _store.profilesForList
        .where((p) => accountFilter.matches(isTestAccount: p.isTestAccount))
        .toList(growable: false);
  }

  @override
  Future<PracticeRegistryAssignment> assignPracticeRegistryNumber({
    required PracticeDossierId practiceDossierId,
    required DateTime registrationDate,
    int? registryYear,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return _store.assignPracticeRegistryNumber(
      practiceDossierId: practiceDossierId,
      registrationDate: registrationDate,
      registryYear: registryYear,
    );
  }

  @override
  Future<PracticeRegistryAssignment> assignPracticeRegistryNumberManual({
    required PracticeDossierId practiceDossierId,
    required int registryYear,
    required int registryNumber,
    required String reason,
    DateTime? registrationDate,
    String source = 'manual',
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return _store.assignPracticeRegistryNumberManual(
      practiceDossierId: practiceDossierId,
      registryYear: registryYear,
      registryNumber: registryNumber,
      reason: reason,
      registrationDate: registrationDate,
      source: source,
    );
  }

  @override
  Future<PracticeRegistryRectification> rectifyPracticeRegistryNumber({
    required PracticeDossierId practiceDossierId,
    required int newRegistryNumber,
    required String reason,
    int? registryYear,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
    return _store.rectifyPracticeRegistryNumber(
      practiceDossierId: practiceDossierId,
      newRegistryNumber: newRegistryNumber,
      reason: reason,
      registryYear: registryYear,
    );
  }

  @override
  Future<PracticeRegistryConfirmationStatus>
      setPracticeRegistryConfirmationStatus({
    required PracticeDossierId practiceDossierId,
    required PracticeRegistryConfirmationStatus status,
    String? reason,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return _store.setPracticeRegistryConfirmationStatus(
      practiceDossierId: practiceDossierId,
      status: status,
      reason: reason,
    );
  }

  @override
  Future<bool> setStudentTestAccountFlag({
    required StudentId studentId,
    required bool isTestAccount,
    String? reason,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return _store.setStudentTestAccountFlag(
      studentId: studentId,
      isTestAccount: isTestAccount,
      reason: reason,
    );
  }

  @override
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
    bool assignRegistryNumber = true,
    PracticeRegistryAssignMode? registryAssignMode,
    int? registryYear,
    int? manualRegistryNumber,
    String? registryAssignReason,
    PracticeRegistryConfirmationStatus? registryConfirmationStatus,
    bool isHistoricalImport = false,
  }) async {
    try {
      return _store.createBackofficeStudent(
        firstName: firstName,
        lastName: lastName,
        phone: phone,
        phoneCountryIso2: phoneCountryIso2,
        email: email,
        fiscalCode: fiscalCode,
        birthDate: birthDate,
        birthPlace: birthPlace,
        gender: gender,
        address: address,
        city: city,
        province: province,
        cap: cap,
        enrolledCoursePath: enrolledCoursePath,
        enrolledLicenseCategory: enrolledLicenseCategory,
        notes: notes,
        createPracticeDossier: createPracticeDossier,
        practiceType: practiceType,
        registrationDate: registrationDate,
        assignRegistryNumber: assignRegistryNumber,
        registryAssignMode: registryAssignMode,
        registryYear: registryYear,
        manualRegistryNumber: manualRegistryNumber,
        registryAssignReason: registryAssignReason,
        registryConfirmationStatus: registryConfirmationStatus,
        isHistoricalImport: isHistoricalImport,
      );
    } on DuplicateStudentEmailException {
      throw StateError('Esiste già un allievo con questa email.');
    }
  }

  @override
  Future<StudentProfile?> findStudentProfileByEmail(String email) async {
    final em = email.trim().toLowerCase();
    if (em.isEmpty) return null;
    for (final p in _store.profiles) {
      if ((p.email ?? '').trim().toLowerCase() == em) return p;
    }
    return null;
  }

  @override
  Future<StudentAppAccessEmailPrecheck> precheckStudentAppAccessEmail({
    required String email,
    StudentId? studentId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final em = email.trim().toLowerCase();
    if (em.isEmpty || !em.contains('@')) {
      throw ArgumentError('Email non valida.');
    }
    for (final p in _store.profiles) {
      if (studentId != null && p.id == studentId) continue;
      final otherEmail = (p.email ?? '').trim().toLowerCase();
      if (otherEmail.isEmpty || otherEmail != em) continue;
      final linked = p.linkedAuthUserId != null &&
          p.linkedAuthUserId!.trim().isNotEmpty;
      if (linked) {
        return StudentAppAccessEmailPrecheck(
          available: false,
          email: em,
          code: StudentAppAccessConflictCode.emailLinkedStudent,
          message:
              'Questa email è già collegata a un’altra anagrafica. '
              'Nessuna email di attivazione è stata inviata.',
          linkedStudentId: p.id,
          linkedStudentName: '${p.firstName} ${p.lastName}'.trim(),
          authUserPresent: true,
        );
      }
      return StudentAppAccessEmailPrecheck(
        available: false,
        email: em,
        code: StudentAppAccessConflictCode.emailOrphanAnagrafica,
        message:
            'Esiste già un’anagrafica con questa email senza accesso app.',
        orphanStudentId: p.id,
        linkedStudentId: p.id,
        linkedStudentName: '${p.firstName} ${p.lastName}'.trim(),
      );
    }
    if (studentId != null) {
      final i = _store.profiles.indexWhere((p) => p.id == studentId);
      if (i >= 0) {
        final existing = _store.profiles[i];
        if (existing.linkedAuthUserId != null &&
            existing.linkedAuthUserId!.trim().isNotEmpty) {
          return StudentAppAccessEmailPrecheck(
            available: false,
            email: em,
            code: StudentAppAccessConflictCode.studentAlreadyLinked,
            message: 'Questa anagrafica ha già un accesso app attivo.',
            linkedStudentId: existing.id,
          );
        }
      }
    }
    return StudentAppAccessEmailPrecheck(available: true, email: em);
  }

  @override
  Future<StudentAppAccessCredentials> createStudentAppAccess({
    required StudentId studentId,
    required String email,
    StudentAppAccessDeliveryMode deliveryMode =
        StudentAppAccessDeliveryMode.emailInvite,
    String? temporaryPassword,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final em = email.trim().toLowerCase();
    if (em.isEmpty || !em.contains('@')) {
      throw ArgumentError('Email non valida.');
    }
    if (deliveryMode == StudentAppAccessDeliveryMode.temporaryPassword) {
      final pw = temporaryPassword?.trim() ?? '';
      if (pw.length < 8) {
        throw ArgumentError(
          'La password temporanea deve avere almeno 8 caratteri.',
        );
      }
    }
    final pre = await precheckStudentAppAccessEmail(
      email: em,
      studentId: studentId,
    );
    if (!pre.available) {
      throw StudentAppAccessConflictException(
        code: pre.code ?? StudentAppAccessConflictCode.emailLinkedStudent,
        message: pre.message ??
            'Email non disponibile per nuovo accesso app.',
        linkedStudentId: pre.linkedStudentId,
        orphanStudentId: pre.orphanStudentId,
        linkedStudentName: pre.linkedStudentName,
        emailSent: false,
      );
    }
    final i = _store.profiles.indexWhere((p) => p.id == studentId);
    if (i >= 0) {
      final existing = _store.profiles[i];
      if (existing.linkedAuthUserId != null &&
          existing.linkedAuthUserId!.trim().isNotEmpty) {
        throw StudentAppAccessConflictException(
          code: StudentAppAccessConflictCode.studentAlreadyLinked,
          message: 'Questa anagrafica ha già un accesso app attivo.',
          linkedStudentId: existing.id,
          emailSent: false,
        );
      }
    }
    const userId = '00000000-0000-4000-8000-00000000c001';
    _store.linkStudentAppAccess(
      studentId: studentId,
      userId: userId,
      email: em,
    );
    return StudentAppAccessCredentials(
      studentId: studentId,
      userId: userId,
      email: em,
      deliveryMode: deliveryMode,
      emailSent: deliveryMode == StudentAppAccessDeliveryMode.emailInvite,
      temporaryPassword:
          deliveryMode == StudentAppAccessDeliveryMode.temporaryPassword
          ? temporaryPassword!.trim()
          : null,
    );
  }

  @override
  Future<StudentAuthEmailResult> resendStudentActivationEmail({
    required StudentId studentId,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final p = _store.profiles.cast<StudentProfile?>().firstWhere(
      (x) => x?.id == studentId,
      orElse: () => null,
    );
    if (p == null ||
        p.linkedAuthUserId == null ||
        p.linkedAuthUserId!.trim().isEmpty) {
      throw StateError('Nessun accesso app collegato a questa anagrafica.');
    }
    final em = (p.email ?? '').trim().toLowerCase();
    if (em.isEmpty) {
      throw StateError('Email assente.');
    }
    return StudentAuthEmailResult(email: em, emailSent: true);
  }

  @override
  Future<StudentAuthEmailResult> sendStudentRecoveryEmail({
    required StudentId studentId,
  }) async {
    return resendStudentActivationEmail(studentId: studentId);
  }

  @override
  Future<StudentAdmin360View?> getStudentAdmin360(StudentId studentId) async {
    return _store.aggregateFor(studentId);
  }

  @override
  Future<List<PracticeListItem>> listPracticeDossiers() async {
    final out = <PracticeListItem>[];
    for (final p in _store.profiles) {
      final view = _store.aggregateFor(p.id);
      final d = view?.practiceDossier;
      if (d == null) continue;
      final checklist = evaluatePracticeDocumentChecklist(
        practiceType: d.practiceType,
        documents: view?.documents ?? const [],
        photos: view?.photos ?? const [],
        waivers: view?.documentWaivers ?? const [],
      );
      final summary = PracticeDocumentChecklistSummary.fromChecklist(checklist);
      out.add(
        PracticeListItem(
          practiceDossierId: d.id,
          studentId: d.studentId,
          studentFullName: '${p.firstName} ${p.lastName}'.trim(),
          studentEmail: p.email,
          studentPhone: p.phone,
          practiceType: d.practiceType,
          registrationDate: d.registrationDate,
          registryYear: d.registryYear,
          registryNumber: d.registryNumber,
          registryCode: d.registryCode,
          practiceNumber: d.practiceNumber,
          documentStatus: d.documentStatus,
          practiceStatus: d.practiceStatus,
          documentChecklistSummary: summary,
          financialSummary: view?.financialSummary,
        ),
      );
    }
    out.sort((a, b) {
      final da = a.registrationDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db = b.registrationDate ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });
    return out;
  }

  @override
  Future<List<GuidanceListItem>> listGuidanceAppointments() async {
    final out = <GuidanceListItem>[];
    for (final p in _store.profiles) {
      final view = _store.aggregateFor(p.id);
      if (view == null) continue;
      for (final a in view.appointments) {
        out.add(
          GuidanceListItem.fromGuidanceAppointment(
            a,
            studentFullName: '${p.firstName} ${p.lastName}'.trim(),
            studentEmail: p.email,
            studentPhone: p.phone,
          ),
        );
      }
    }
    out.sort((a, b) {
      return b.effectiveSortKey.compareTo(a.effectiveSortKey);
    });
    return out;
  }

  @override
  Future<List<AccountingPaymentListItem>> listAccountingPayments() async {
    return List<AccountingPaymentListItem>.from(
      _store.listAccountingPaymentDirectoryItems(),
    );
  }

  @override
  Future<String> createStudentDocumentSignedUrl(String storagePath) async {
    return '';
  }

  @override
  Future<String> createStudentPhotoSignedUrl(String storagePath) async {
    return '';
  }

  @override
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
  }) async {
    return _store.uploadStudentDocument(
      studentId: studentId,
      practiceDossierId: practiceDossierId,
      documentType: documentType,
      title: title,
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      expiresAt: expiresAt,
      notes: notes,
    );
  }

  @override
  Future<void> deleteStudentDocument({
    required String documentId,
    String? storagePath,
  }) async {
    _store.deleteStudentDocument(
      documentId: documentId,
      storagePath: storagePath,
    );
  }

  @override
  Future<StudentPhoto> uploadStudentPhoto({
    required StudentId studentId,
    required String photoKind,
    required String fileName,
    required List<int> bytes,
    String? mimeType,
    String? notes,
  }) async {
    return _store.uploadStudentPhoto(
      studentId: studentId,
      photoKind: photoKind,
      fileName: fileName,
      bytes: bytes,
      mimeType: mimeType,
      notes: notes,
    );
  }

  @override
  Future<void> setLessonSheetUnlocked({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
    required bool unlocked,
  }) async {
    _store.setLessonSheetUnlocked(
      studentId: studentId,
      categoryId: categoryId,
      lessonNumber: lessonNumber,
      sheetNumber: sheetNumber,
      unlocked: unlocked,
    );
  }

  @override
  Future<void> setLessonSheetsUnlockedForLesson({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetCount,
    required bool unlocked,
  }) async {
    _store.setLessonSheetsUnlockedForLesson(
      studentId: studentId,
      categoryId: categoryId,
      lessonNumber: lessonNumber,
      sheetCount: sheetCount,
      unlocked: unlocked,
    );
  }

  @override
  Future<void> setExamQuizAccessForCategory({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required bool examUnlocked,
  }) async {
    _store.setExamQuizAccessForCategory(
      studentId: studentId,
      categoryId: categoryId,
      examUnlocked: examUnlocked,
    );
  }

  @override
  Future<void> setErrorReviewTopicAssignment({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required bool topicUnlocked,
    String? didacticNote,
  }) async {
    _store.setErrorReviewTopicAssignment(
      studentId: studentId,
      categoryId: categoryId,
      lessonNumber: lessonNumber,
      topicUnlocked: topicUnlocked,
      didacticNote: didacticNote,
    );
  }

  @override
  Future<void> addPayment({
    required StudentId studentId,
    required int amountCents,
    required PaymentMethod method,
    required DateTime receivedAt,
    String? notes,
    String? receiptReference,
    String? idempotencyKey,
  }) async {
    _store.addPayment(
      studentId: studentId,
      amountCents: amountCents,
      method: method,
      receivedAt: receivedAt,
      notes: notes,
      receiptReference: receiptReference,
    );
  }

  @override
  Future<void> addGuidanceAppointment({
    required StudentId studentId,
    required DateTime lessonDate,
    DateTime? startTime,
    DateTime? endTime,
    String? instructorName,
    required GuidanceLessonType lessonType,
    String? notes,
  }) async {
    _store.addGuidanceAppointment(
      studentId: studentId,
      lessonDate: lessonDate,
      startTime: startTime,
      endTime: endTime,
      instructorName: instructorName,
      lessonType: lessonType,
      notes: notes,
    );
  }

  @override
  Future<void> updateGuidanceAppointmentOutcome({
    required AppointmentId appointmentId,
    required AppointmentCompletionOutcome outcome,
  }) async {
    _store.updateGuidanceAppointmentOutcome(
      appointmentId: appointmentId,
      outcome: outcome,
    );
  }

  @override
  Future<void> updateGuidanceAppointment({
    required AppointmentId appointmentId,
    required StudentId studentId,
    required DateTime lessonDate,
    DateTime? startTime,
    DateTime? endTime,
    String? instructorName,
    String? notes,
  }) async {
    _store.updateGuidanceAppointment(
      appointmentId: appointmentId,
      studentId: studentId,
      lessonDate: lessonDate,
      startTime: startTime,
      endTime: endTime,
      instructorName: instructorName,
      notes: notes,
    );
  }

  @override
  Future<void> deleteGuidanceAppointment({
    required AppointmentId appointmentId,
  }) async {
    _store.deleteGuidanceAppointment(appointmentId: appointmentId);
  }

  @override
  Future<void> addInternalNote({
    required StudentId studentId,
    required String body,
    String? authorStaffName,
    StaffNoteCategory category = StaffNoteCategory.general,
  }) async {
    _store.addInternalNote(
      studentId: studentId,
      body: body,
      authorStaffName: authorStaffName,
      category: category,
    );
  }

  @override
  Future<void> updateStudentPhone({
    required StudentId studentId,
    required String phoneE164,
    required String phoneCountryIso2,
  }) async {
    _store.updateStudentPhone(
      studentId: studentId,
      phoneE164: phoneE164,
      phoneCountryIso2: phoneCountryIso2,
    );
  }

  @override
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
  }) async {
    _store.updateStudentAnagrafica(
      studentId: studentId,
      firstName: firstName,
      lastName: lastName,
      fiscalCode: fiscalCode,
      birthDate: birthDate,
      birthPlace: birthPlace,
      gender: gender,
      address: address,
      city: city,
      province: province,
      cap: cap,
      phoneE164: phoneE164,
      phoneCountryIso2: phoneCountryIso2,
      email: email,
    );
  }

  @override
  Future<void> updateProfileLegacyInternalNote({
    required StudentId studentId,
    String? internalNotes,
  }) async {
    _store.updateProfileLegacyInternalNote(
      studentId: studentId,
      internalNotes: internalNotes,
    );
  }

  @override
  Future<void> addExamAttemptRecord({
    required StudentId studentId,
    required ExamAttemptType examType,
    required ExamAttemptResult result,
    DateTime? examDate,
    String? scoreOrLabel,
    String? notes,
  }) async {
    _store.addExamAttemptRecord(
      studentId: studentId,
      examType: examType,
      result: result,
      examDate: examDate,
      scoreOrLabel: scoreOrLabel,
      notes: notes,
    );
  }

  @override
  Future<void> updatePracticeDossier({
    required StudentId studentId,
    String? practiceNumber,
    String? licenseNumber,
    DateTime? issueDate,
    DateTime? expirationDate,
    LicenseDocumentStatus? documentStatus,
    PracticeFileStatus? practiceStatus,
    String? authorityNotes,
  }) async {
    _store.updatePracticeDossier(
      studentId: studentId,
      practiceNumber: practiceNumber,
      licenseNumber: licenseNumber,
      issueDate: issueDate,
      expirationDate: expirationDate,
      documentStatus: documentStatus,
      practiceStatus: practiceStatus,
      authorityNotes: authorityNotes,
    );
  }

  @override
  Future<void> appendActivityEvent(BackofficeActivityEvent event) async {
    _store.appendActivityEvent(event);
  }

  @override
  Future<void> updateStudentOnboardingStatus({
    required StudentId studentId,
    required StudentOnboardingStatus status,
    String? onboardingNotes,
    String? activityTitle,
    String? activityDescription,
  }) async {
    _store.updateStudentOnboardingStatus(
      studentId: studentId,
      status: status,
      onboardingNotes: onboardingNotes,
      activityTitle: activityTitle,
      activityDescription: activityDescription,
    );
  }

  @override
  Future<void> markStudentFirstContacted(StudentId studentId) async {
    _store.markStudentFirstContacted(studentId);
  }

  @override
  Future<void> setStudentRegistrationFeeCents({
    required StudentId studentId,
    required int registrationFeeCents,
  }) async {
    _store.setStudentRegistrationFeeCents(
      studentId: studentId,
      registrationFeeCents: registrationFeeCents,
    );
  }

  @override
  Future<void> activateStudentCourse(StudentId studentId) async {
    _store.activateStudentCourse(studentId);
  }

  @override
  Future<void> setPracticeDocumentRequirementWaived({
    required StudentId studentId,
    required PracticeDossierId practiceDossierId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
    String? note,
  }) async {
    _store.setPracticeDocumentRequirementWaived(
      practiceDossierId: practiceDossierId,
      requirementId: requirementId,
      note: note,
    );
    _appendPracticeDocumentWaiverActivity(
      studentId: studentId,
      requirementId: requirementId,
      practiceType: practiceType,
      waived: true,
      note: note,
    );
  }

  @override
  Future<void> clearPracticeDocumentRequirementWaiver({
    required StudentId studentId,
    required PracticeDossierId practiceDossierId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
  }) async {
    _store.clearPracticeDocumentRequirementWaiver(
      practiceDossierId: practiceDossierId,
      requirementId: requirementId,
    );
    _appendPracticeDocumentWaiverActivity(
      studentId: studentId,
      requirementId: requirementId,
      practiceType: practiceType,
      waived: false,
    );
  }

  void _appendPracticeDocumentWaiverActivity({
    required StudentId studentId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
    required bool waived,
    String? note,
  }) {
    final label = practiceDocumentRequirementLabel(
      requirementId,
      practiceType: practiceType,
    );
    _store.appendActivityEvent(
      BackofficeActivityEvent(
        id: 'act-waiver-${DateTime.now().microsecondsSinceEpoch}',
        studentId: studentId,
        occurredAt: DateTime.now(),
        type: BackofficeActivityType.practiceDossierUpdated,
        title: waived
            ? 'Documento segnato non necessario'
            : 'Documento ripristinato come richiesto',
        description: waived
            ? practiceDocumentWaiverActivityDescription(
                requirementLabel: label,
                note: note,
              )
            : label,
      ),
    );
  }
}
