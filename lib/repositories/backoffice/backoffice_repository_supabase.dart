import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/supabase_config.dart';
import '../../data/supabase/dto/backoffice_rows.dart';
import '../../data/supabase/mappers/backoffice_row_mappers.dart';
import '../../data/supabase/mappers/study_progress_row_mappers.dart';
import '../../domain/anagrafica/codice_fiscale.dart';
import '../../domain/backoffice/backoffice.dart';
import '../../domain/course_taxonomy.dart';
import '../../domain/enrollment_content_mapping.dart';
import '../../models/license_models.dart';
import '../../repositories/study_access_repository.dart';
import '../../services/demo_student_enrollment.dart';
import 'backoffice_repository.dart';
import 'backoffice_supabase_write_helpers.dart';
import 'student_fiscal_code_write_error.dart';

/// Lettura e **scrittura** backoffice su Supabase (PostgREST).
///
/// Richiede JWT con `is_school_staff()` = true per INSERT/UPDATE sulle tabelle operative.
class BackofficeRepositorySupabase implements BackofficeRepository {
  BackofficeRepositorySupabase._();

  static final BackofficeRepositorySupabase instance =
      BackofficeRepositorySupabase._();

  SupabaseClient get _client {
    if (!SupabaseConfig.isConfigured) {
      throw StateError('Supabase non configurato.');
    }
    return Supabase.instance.client;
  }

  String? get _staffUserId => _client.auth.currentUser?.id;

  /// Log temporaneo collaudo Scheda 360 — rimuovere dopo chiusura bug Agenda/Contabilità.
  static const bool _kDebugStudentAdmin360 = true;

  Future<T> _load360SectionSafe<T>({
    required StudentId studentId,
    required String section,
    required Future<T> Function() load,
    required T fallback,
  }) async {
    try {
      final result = await load();
      if (_kDebugStudentAdmin360) {
        debugPrint('getStudentAdmin360 DEBUG [$section] OK');
      }
      return result;
    } catch (e, st) {
      debugPrint(
        'getStudentAdmin360 WARNING $section load failed for studentId=$studentId: $e\n$st',
      );
      if (_kDebugStudentAdmin360) {
        debugPrint('getStudentAdmin360 DEBUG [$section] FAIL: $e');
      }
      return fallback;
    }
  }

  void _debug360Summary({
    required StudentId studentId,
    required StudentProfile profile,
    required List<dynamic> guidanceRaw,
    required List<dynamic> paymentsRaw,
    required Object? finRaw,
    required List<GuidanceAppointment> appointments,
    required List<PaymentReceived> payments,
    required StudentFinancialSummary financial,
    required bool usedFinancialFallback,
  }) {
    if (!_kDebugStudentAdmin360) return;
    final guidanceIds = guidanceRaw
        .map((e) => (e as Map)['id']?.toString())
        .whereType<String>()
        .toList();
    final paymentIds = paymentsRaw
        .map((e) => (e as Map)['id']?.toString())
        .whereType<String>()
        .toList();
    final finMap = finRaw is Map ? Map<String, dynamic>.from(finRaw) : null;
    final paymentTotalCents = payments.fold<int>(
      0,
      (s, p) => s + p.amountCents,
    );
    debugPrint(
      'getStudentAdmin360 DEBUG studentId=$studentId '
      'profile=${profile.firstName} ${profile.lastName} <${profile.email ?? 'no-email'}>',
    );
    debugPrint(
      'getStudentAdmin360 DEBUG guidance raw rows count=${guidanceRaw.length}',
    );
    debugPrint(
      'getStudentAdmin360 DEBUG guidance mapped count=${appointments.length}',
    );
    debugPrint('getStudentAdmin360 DEBUG guidance ids=$guidanceIds');
    debugPrint(
      'getStudentAdmin360 DEBUG payments raw rows count=${paymentsRaw.length}',
    );
    debugPrint(
      'getStudentAdmin360 DEBUG payments mapped count=${payments.length}',
    );
    debugPrint('getStudentAdmin360 DEBUG payment ids=$paymentIds');
    debugPrint(
      'getStudentAdmin360 DEBUG payment total cents=$paymentTotalCents',
    );
    debugPrint(
      'getStudentAdmin360 DEBUG summary totalPaidCents=${finMap?['total_paid_cents']} '
      '(view financial.totalPaidCents=${financial.totalPaidCents} fallbackUsed=$usedFinancialFallback)',
    );
    if (guidanceRaw.length != appointments.length) {
      debugPrint(
        'getStudentAdmin360 DEBUG ATTENZIONE: mapping guide ha perso '
        '${guidanceRaw.length - appointments.length} righe (vedi log "riga non mappabile")',
      );
    }
    if (paymentsRaw.length != payments.length) {
      debugPrint(
        'getStudentAdmin360 DEBUG ATTENZIONE: mapping pagamenti ha perso '
        '${paymentsRaw.length - payments.length} righe (vedi log "riga non mappabile")',
      );
    }
  }

  /// Evita che una riga malformata faccia fallire l’intera Scheda 360.
  List<T> _mapRowsSafe<T>(
    List<dynamic> raw,
    T Function(Map<String, dynamic>) parse,
    String label,
  ) {
    final out = <T>[];
    for (final item in raw) {
      try {
        out.add(parse(Map<String, dynamic>.from(item as Map)));
      } catch (e, st) {
        debugPrint('$label: riga non mappabile: $e\n$st');
      }
    }
    return out;
  }

  /// Se la segreteria modifica lo stesso allievo attualmente loggato nell’app studente,
  /// aggiorna subito il repository in memoria (D1, motore, vela con righe DB).
  void _syncStudyAccessIfCurrentStudent({
    required StudentId studentId,
    required void Function() apply,
  }) {
    final current = studentSession.value?.studentId;
    if (current != null && current == studentId) {
      apply();
    }
  }

  Future<void> _insertActivity({
    required StudentId studentId,
    required BackofficeActivityType type,
    required String title,
    String? description,
    DateTime? occurredAt,
  }) async {
    if (!isActivityEventTypePersisted(type)) return;
    await _client.from('backoffice_activity_events').insert({
      'student_id': studentId,
      'event_type': type.name,
      'title': title,
      'description': description,
      'occurred_at': (occurredAt ?? DateTime.now()).toUtc().toIso8601String(),
      'actor_staff_id': _staffUserId,
    });
  }

  @override
  Future<List<StudentProfile>> listStudentProfiles({
    StudentListAccountFilter accountFilter = StudentListAccountFilter.ordinary,
  }) async {
    var query = _client
        .from('students')
        .select('*, practice_dossiers(practice_type)');
    switch (accountFilter) {
      case StudentListAccountFilter.ordinary:
        query = query.eq('is_test_account', false);
      case StudentListAccountFilter.test:
        query = query.eq('is_test_account', true);
      case StudentListAccountFilter.all:
        break;
    }
    final res = await query.order('last_name', ascending: true);

    final list = res as List<dynamic>;
    final out = <StudentProfile>[];
    for (final e in list) {
      try {
        final profile = mapStudentRowToProfile(
          StudentRow.fromJson(Map<String, dynamic>.from(e as Map)),
        );
        // Difesa: allinea eventuale drift client/server sul filtro account.
        if (!accountFilter.matches(isTestAccount: profile.isTestAccount)) {
          continue;
        }
        out.add(profile);
      } catch (err, st) {
        debugPrint(
          'listStudentProfiles: saltata riga non mappabile: $err\n$st',
        );
      }
    }
    return out;
  }

  String _formatCreateStudentError(Object e) {
    final friendly = friendlyStudentWriteError(e);
    if (friendly != null) {
      return friendly;
    }
    if (e is PostgrestException) {
      final code = e.code?.toString() ?? '';
      final msg = e.message;
      if (code == '23505' ||
          msg.toLowerCase().contains('unique') ||
          msg.toLowerCase().contains('duplicate')) {
        return 'Esiste già un allievo con gli stessi dati univoci (es. email).';
      }
      // Evita dettagli PostgREST grezzi nell'UI ordinaria.
      debugPrint('createBackofficeStudent PostgrestException: $code $msg');
      return 'Operazione non riuscita. Controlla i campi e riprova.';
    }
    debugPrint('createBackofficeStudent error: $e');
    return 'Operazione non riuscita. Controlla i campi e riprova.';
  }

  @override
  Future<PracticeRegistryAssignment> assignPracticeRegistryNumber({
    required PracticeDossierId practiceDossierId,
    required DateTime registrationDate,
    int? registryYear,
  }) async {
    final iso = dateOnlyIso(registrationDate);
    if (iso == null) {
      throw ArgumentError('Data iscrizione non valida.');
    }
    try {
      final raw = await _client.rpc(
        'assign_practice_registry_number',
        params: <String, dynamic>{
          'p_practice_dossier_id': practiceDossierId,
          'p_registration_date': iso,
          'p_registry_year': registryYear,
        },
      );
      return PracticeRegistryAssignment.fromRpc(raw);
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }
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
    if (!isValidPracticeRegistryNumberInput(registryNumber)) {
      throw ArgumentError('Numero registro non valido.');
    }
    if (registryYear < 2000 || registryYear > 2100) {
      throw ArgumentError('Anno registro non valido.');
    }
    final trimmed = reason.trim();
    if (trimmed.length < 5) {
      throw ArgumentError('Motivazione obbligatoria (minimo 5 caratteri).');
    }
    try {
      final raw = await _client.rpc(
        'assign_practice_registry_number_manual',
        params: <String, dynamic>{
          'p_practice_dossier_id': practiceDossierId,
          'p_registry_year': registryYear,
          'p_registry_number': registryNumber,
          'p_reason': trimmed,
          'p_registration_date': dateOnlyIso(registrationDate),
          'p_source': source,
        },
      );
      return PracticeRegistryAssignment.fromRpc(raw);
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }
  }

  @override
  Future<PracticeRegistryRectification> rectifyPracticeRegistryNumber({
    required PracticeDossierId practiceDossierId,
    required int newRegistryNumber,
    required String reason,
    int? registryYear,
  }) async {
    if (!isValidPracticeRegistryNumberInput(newRegistryNumber)) {
      throw ArgumentError('Numero registro non valido.');
    }
    final trimmed = reason.trim();
    if (trimmed.length < 5) {
      throw ArgumentError('Motivazione obbligatoria (minimo 5 caratteri).');
    }
    try {
      final raw = await _client.rpc(
        'rectify_practice_registry_number',
        params: <String, dynamic>{
          'p_practice_dossier_id': practiceDossierId,
          'p_new_registry_number': newRegistryNumber,
          'p_reason': trimmed,
          'p_registry_year': registryYear,
        },
      );
      return PracticeRegistryRectification.fromRpc(raw);
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }
  }

  @override
  Future<PracticeRegistryConfirmationStatus>
      setPracticeRegistryConfirmationStatus({
    required PracticeDossierId practiceDossierId,
    required PracticeRegistryConfirmationStatus status,
    String? reason,
  }) async {
    try {
      final raw = await _client.rpc(
        'set_practice_registry_confirmation_status',
        params: <String, dynamic>{
          'p_practice_dossier_id': practiceDossierId,
          'p_status': status.dbValue,
          'p_reason': reason?.trim(),
        },
      );
      if (raw is! Map) {
        throw StateError('Risposta classificazione pratica non valida.');
      }
      final m = Map<String, dynamic>.from(raw);
      return PracticeRegistryConfirmationStatusCodec.fromDb(
        m['registry_confirmation_status'] as String?,
      );
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }
  }

  @override
  Future<bool> setStudentTestAccountFlag({
    required StudentId studentId,
    required bool isTestAccount,
    String? reason,
  }) async {
    try {
      final raw = await _client.rpc(
        'set_student_test_account_flag',
        params: <String, dynamic>{
          'p_student_id': studentId,
          'p_is_test_account': isTestAccount,
          'p_reason': reason?.trim(),
        },
      );
      if (raw is! Map) {
        throw StateError('Risposta flag TEST non valida.');
      }
      return Map<String, dynamic>.from(raw)['is_test_account'] == true;
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }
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
    final fn = firstName.trim();
    final ln = lastName.trim();
    if (fn.isEmpty || ln.isEmpty) {
      throw ArgumentError('Nome e cognome sono obbligatori.');
    }

    final pathRaw = enrolledCoursePath?.trim();
    EnrollmentCoursePath? pathEnum;
    if (pathRaw != null && pathRaw.isNotEmpty) {
      pathEnum = EnrollmentCoursePathStorage.tryParse(pathRaw);
      if (pathEnum == null) {
        throw ArgumentError('Percorso iscrizione non riconosciuto.');
      }
    }

    final licRaw = enrolledLicenseCategory?.trim();
    String? licenseCat;
    if (licRaw != null && licRaw.isNotEmpty) {
      final valid = LicenseCategoryId.values.any((e) => e.name == licRaw);
      if (!valid) {
        throw ArgumentError('Categoria patente non riconosciuta.');
      }
      licenseCat = licRaw;
    } else if (pathEnum != null) {
      licenseCat = EnrollmentContentMapping.primaryLicenseCategory(
        pathEnum,
      ).name;
    }

    void putNonEmpty(Map<String, dynamic> map, String key, String? v) {
      final t = v?.trim();
      if (t != null && t.isNotEmpty) {
        map[key] = t;
      }
    }

    final insertPayload = <String, dynamic>{
      'first_name': fn,
      'last_name': ln,
      'registration_status': 'pending',
      'onboarding_status': studentOnboardingStatusDbValue(
        StudentOnboardingStatus.pendingReview,
      ),
    };
    if (pathEnum != null) {
      insertPayload['enrolled_course_path'] =
          EnrollmentCoursePathStorage.toStorage(pathEnum);
    }
    if (licenseCat != null) {
      insertPayload['enrolled_license_category'] = licenseCat;
    }
    putNonEmpty(insertPayload, 'phone', phone);
    putNonEmpty(insertPayload, 'phone_country_iso2', phoneCountryIso2);
    // Normalizza email in minuscolo (allineata ad Auth / UNIQUE K.12B.13).
    final emailNorm = email?.trim().toLowerCase();
    putNonEmpty(insertPayload, 'email', emailNorm);
    if (emailNorm != null && emailNorm.isNotEmpty && emailNorm.contains('@')) {
      final existing = await findStudentProfileByEmail(emailNorm);
      if (existing != null) {
        throw StateError(StudentEmailWriteError.userMessage);
      }
    }
    final normalizedFiscal = fiscalCode == null
        ? null
        : CodiceFiscale.normalizza(fiscalCode);
    putNonEmpty(
      insertPayload,
      'fiscal_code',
      (normalizedFiscal == null || normalizedFiscal.isEmpty)
          ? null
          : normalizedFiscal,
    );
    putNonEmpty(insertPayload, 'notes', notes);
    putNonEmpty(insertPayload, 'birth_place', birthPlace);
    putNonEmpty(insertPayload, 'gender', gender);
    putNonEmpty(insertPayload, 'address', address);
    putNonEmpty(insertPayload, 'city', city);
    putNonEmpty(insertPayload, 'province', province);
    putNonEmpty(insertPayload, 'cap', cap);
    final bd = dateOnlyIso(birthDate);
    if (bd != null) {
      insertPayload['birth_date'] = bd;
    }

    if (createPracticeDossier) {
      const allowed = {'new_license', 'renewal', 'duplicate'};
      final pt = practiceType?.trim();
      if (pt == null || !allowed.contains(pt)) {
        throw ArgumentError('Tipo pratica registro obbligatorio e non valido.');
      }
      if (registrationDate == null) {
        throw ArgumentError('Data iscrizione al registro obbligatoria.');
      }
    }

    // Data effettiva iscrizione: stessa scelta della pratica, non created_at.
    // Solo su nuova anagrafica (questo INSERT). Non sovrascrive iscritti esistenti.
    final enrollmentIso = dateOnlyIso(registrationDate);
    if (enrollmentIso != null) {
      insertPayload['enrollment_date'] = enrollmentIso;
    }

    late final Map<String, dynamic> row;
    try {
      // Dopo migrazione enrollment_date: nessun retry silenzioso se la scrittura fallisce.
      row = await _client
          .from('students')
          .insert(insertPayload)
          .select()
          .single();
    } catch (e) {
      throw StateError(_formatCreateStudentError(e));
    }

    final studentId = row['id'] as String;

    String? assignedRegistryCode;
    String? registryAssignmentNote;

    if (createPracticeDossier) {
      final regIso = dateOnlyIso(registrationDate);
      final pt = practiceType!.trim();
      try {
        final inserted = await _client
            .from('practice_dossiers')
            .insert(<String, dynamic>{
              'student_id': studentId,
              'practice_type': pt,
              'registration_date': regIso,
            })
            .select('id')
            .single();
        final dossierId = inserted['id'] as String;
        final mode =
            registryAssignMode ??
            (assignRegistryNumber
                ? PracticeRegistryAssignMode.automatic
                : PracticeRegistryAssignMode.none);
        final effectiveYear =
            registryYear ??
            practiceRegistryYearFromRegistrationDate(registrationDate);
        try {
          switch (mode) {
            case PracticeRegistryAssignMode.none:
              break;
            case PracticeRegistryAssignMode.automatic:
              final assign = await assignPracticeRegistryNumber(
                practiceDossierId: dossierId,
                registrationDate: registrationDate!,
                registryYear: effectiveYear,
              );
              assignedRegistryCode = assign.registryCode;
            case PracticeRegistryAssignMode.manual:
              final n = manualRegistryNumber;
              if (n == null || !isValidPracticeRegistryNumberInput(n)) {
                throw ArgumentError('Numero registro manuale non valido.');
              }
              if (effectiveYear == null) {
                throw ArgumentError('Anno registro obbligatorio.');
              }
              final assign = await assignPracticeRegistryNumberManual(
                practiceDossierId: dossierId,
                registryYear: effectiveYear,
                registryNumber: n,
                reason:
                    (registryAssignReason?.trim().isNotEmpty ?? false)
                    ? registryAssignReason!.trim()
                    : (isHistoricalImport
                          ? 'Inserimento pratica storica'
                          : 'Assegnazione manuale registro'),
                registrationDate: registrationDate,
                source: isHistoricalImport ? 'historical' : 'manual',
              );
              assignedRegistryCode = assign.registryCode;
          }
          if (registryConfirmationStatus != null) {
            await setPracticeRegistryConfirmationStatus(
              practiceDossierId: dossierId,
              status: registryConfirmationStatus,
              reason: isHistoricalImport
                  ? 'Classificazione pratica storica'
                  : 'Classificazione alla creazione',
            );
          }
        } catch (e) {
          registryAssignmentNote = e is StateError
              ? e.message
              : e is ArgumentError
              ? (e.message?.toString() ?? e.toString())
              : e.toString();
          if (mode == PracticeRegistryAssignMode.manual) {
            try {
              await _client
                  .from('practice_dossiers')
                  .delete()
                  .eq('id', dossierId);
            } catch (_) {}
            try {
              await _client.from('students').delete().eq('id', studentId);
            } catch (_) {}
            throw StateError(
              'Assegnazione manuale registro fallita: $registryAssignmentNote',
            );
          }
        }
      } on StateError {
        rethrow;
      } catch (e) {
        try {
          await _client.from('students').delete().eq('id', studentId);
        } catch (_) {}
        throw StateError(
          'Impossibile creare il fascicolo pratica per il nuovo allievo. '
          'Nessuna anagrafica è stata lasciata a metà: riprova o crea senza dossier.',
        );
      }
    }

    return BackofficeNewStudentOutcome(
      profile: mapStudentRowToProfile(
        StudentRow.fromJson(Map<String, dynamic>.from(row)),
      ),
      assignedRegistryCode: assignedRegistryCode,
      registryAssignmentNote: registryAssignmentNote,
    );
  }

  String _humanizeAppAccessError(String raw, int status, {String? code}) {
    final mapped = _messageForAppAccessConflictCode(code);
    if (mapped != null) return mapped;
    final low = raw.toLowerCase();
    if (status == 429 ||
        low.contains('over_email_send_rate_limit') ||
        low.contains('troppe richieste email') ||
        low.contains('only request this after')) {
      return 'Troppe richieste email. Attendi circa un minuto e riprova.';
    }
    if (low.contains('already') ||
        low.contains('registered') ||
        low.contains('exists') ||
        low.contains('duplicate') ||
        low.contains('unique')) {
      return 'Questa email è già registrata. Nessuna email di attivazione '
          'è stata inviata. Usa un indirizzo diverso o apri l’anagrafica esistente.';
    }
    if (low.contains('password') &&
        (low.contains('8') ||
            low.contains('short') ||
            low.contains('length'))) {
      return 'Password non accettata: serve almeno 8 caratteri.';
    }
    if (low.contains('missing bearer') || low.contains('invalid token')) {
      return 'Sessione non valida. Effettua di nuovo l’accesso al pannello.';
    }
    if (low.contains('forbidden') || low.contains('staff')) {
      return 'Non hai i permessi per creare accessi app (ruolo staff richiesto).';
    }
    if (status == 401) {
      return 'Sessione non valida. Effettua di nuovo l’accesso al pannello.';
    }
    if (status == 403) {
      return 'Non hai i permessi per creare accessi app.';
    }
    if (status == 404) {
      return 'Servizio accesso app non disponibile (funzione non trovata o non deployata).';
    }
    if (raw.trim().isEmpty) {
      return 'Impossibile creare l’accesso app. Riprova più tardi.';
    }
    return raw;
  }

  String? _messageForAppAccessConflictCode(String? code) {
    switch (code) {
      case StudentAppAccessConflictCode.studentAlreadyLinked:
        return 'Questa anagrafica ha già un accesso app attivo. '
            'Nessuna email è stata inviata.';
      case StudentAppAccessConflictCode.emailLinkedStudent:
        return 'Questa email è già collegata a un’altra anagrafica. '
            'Apri quella scheda. Nessuna email di attivazione è stata inviata.';
      case StudentAppAccessConflictCode.emailSelfRegistered:
        return 'Questa email appartiene a un privatista già registrato in app. '
            'Apri quella anagrafica. Nessuna email di attivazione è stata inviata.';
      case StudentAppAccessConflictCode.emailAuthUnlinked:
        return 'Esiste già un account Auth con questa email, non collegato. '
            'Nessun invito inviato e nessun collegamento automatico.';
      case StudentAppAccessConflictCode.emailStaffConflict:
        return 'Questa email appartiene a un account staff/scuola. '
            'Usa un indirizzo diverso per l’allievo.';
      case StudentAppAccessConflictCode.emailOrphanAnagrafica:
        return 'Esiste già un’anagrafica con questa email senza accesso app. '
            'Aprila invece di crearne una duplicata.';
      case StudentAppAccessConflictCode.emailLookupFailed:
        return 'Verifica email non disponibile al momento. Riprova tra poco.';
      case StudentAppAccessConflictCode.linkFailedAfterInvite:
        return 'L’invito risulta inviato, ma il collegamento anagrafica non è riuscito. '
            'Non ripetere subito: verifica manualmente.';
      default:
        return null;
    }
  }

  Map<String, dynamic>? _functionExceptionPayload(FunctionException e) {
    final details = e.details;
    if (details is Map) {
      return Map<String, dynamic>.from(details);
    }
    if (details is String && details.isNotEmpty) {
      try {
        final decoded = jsonDecode(details);
        if (decoded is Map) {
          return Map<String, dynamic>.from(decoded);
        }
      } catch (_) {}
    }
    return null;
  }

  Never _throwFromAppAccessFailureMap(Map<String, dynamic> map, int status) {
    final code = map['code']?.toString();
    final raw =
        map['error']?.toString() ?? 'Creazione accesso app non riuscita.';
    final message = _humanizeAppAccessError(raw, status, code: code);
    final linked = map['linkedStudentId']?.toString();
    final orphan = map['orphanStudentId']?.toString();
    if (code != null &&
        code.isNotEmpty &&
        code != 'null' &&
        (status == 409 ||
            status == 422 ||
            status == 503 ||
            map['available'] == false)) {
      throw StudentAppAccessConflictException(
        code: code,
        message: message,
        linkedStudentId: (linked != null && linked.isNotEmpty) ? linked : null,
        orphanStudentId: (orphan != null && orphan.isNotEmpty) ? orphan : null,
        linkedStudentName: map['linkedStudentName']?.toString(),
        emailSent: map['emailSent'] == true,
      );
    }
    throw StateError(message);
  }

  String _parseFunctionExceptionToAppAccessMessage(FunctionException e) {
    final map = _functionExceptionPayload(e);
    if (map != null) {
      final err = map['error']?.toString() ?? '';
      return _humanizeAppAccessError(
        err,
        e.status,
        code: map['code']?.toString(),
      );
    }
    return _humanizeAppAccessError('', e.status);
  }

  @override
  Future<StudentProfile?> findStudentProfileByEmail(String email) async {
    final em = email.trim().toLowerCase();
    if (em.isEmpty || !em.contains('@')) return null;
    try {
      final rows = await _client
          .from('students')
          .select()
          .ilike('email', em)
          .limit(10);
      if (rows is! List || rows.isEmpty) return null;
      for (final raw in rows) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final rowEmail = (map['email']?.toString() ?? '').trim().toLowerCase();
        if (rowEmail != em) continue;
        try {
          return mapStudentRowToProfile(StudentRow.fromJson(map));
        } catch (_) {
          continue;
        }
      }
      return null;
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }
  }

  @override
  Future<StudentAppAccessEmailPrecheck> precheckStudentAppAccessEmail({
    required String email,
    StudentId? studentId,
  }) async {
    final em = email.trim().toLowerCase();
    if (em.isEmpty || !em.contains('@')) {
      throw ArgumentError('Email non valida.');
    }
    try {
      final body = <String, dynamic>{
        'action': 'precheck',
        'email': em,
      };
      if (studentId != null && studentId.trim().isNotEmpty) {
        body['studentId'] = studentId;
      }
      final res = await _client.functions.invoke(
        'create-student-app-access',
        body: body,
      );
      final data = res.data;
      if (data is! Map) {
        throw StateError('Risposta precheck accesso app non valida.');
      }
      final map = Map<String, dynamic>.from(data);
      if (map['available'] == true && map['success'] == true) {
        return StudentAppAccessEmailPrecheck.fromEdgeJson(
          map,
          fallbackEmail: em,
        );
      }
      // 409 nel body anche con status 200 in alcuni client: normalizza.
      if (map['available'] == false || map['success'] == false) {
        return StudentAppAccessEmailPrecheck.fromEdgeJson(
          map,
          fallbackEmail: em,
        );
      }
      return StudentAppAccessEmailPrecheck.fromEdgeJson(
        map,
        fallbackEmail: em,
      );
    } on FunctionException catch (e) {
      final map = _functionExceptionPayload(e);
      if (map != null) {
        return StudentAppAccessEmailPrecheck.fromEdgeJson(
          map,
          fallbackEmail: em,
        );
      }
      throw StateError(_parseFunctionExceptionToAppAccessMessage(e));
    } catch (e, st) {
      if (e is StateError || e is ArgumentError) rethrow;
      debugPrint('precheckStudentAppAccessEmail: $e\n$st');
      throw StateError(
        'Impossibile verificare l’email accesso app. Verifica la rete.',
      );
    }
  }

  @override
  Future<StudentAppAccessCredentials> createStudentAppAccess({
    required StudentId studentId,
    required String email,
    StudentAppAccessDeliveryMode deliveryMode =
        StudentAppAccessDeliveryMode.emailInvite,
    String? temporaryPassword,
  }) async {
    final em = email.trim().toLowerCase();
    if (em.isEmpty || !em.contains('@')) {
      throw ArgumentError('Email non valida.');
    }
    final modeKey = deliveryMode == StudentAppAccessDeliveryMode.temporaryPassword
        ? 'temporary_password'
        : 'email_invite';
    if (deliveryMode == StudentAppAccessDeliveryMode.temporaryPassword) {
      final pw = temporaryPassword?.trim() ?? '';
      if (pw.length < 8) {
        throw ArgumentError(
          'La password temporanea deve avere almeno 8 caratteri.',
        );
      }
    }
    try {
      final body = <String, dynamic>{
        'action': 'create',
        'studentId': studentId,
        'email': em,
        'deliveryMode': modeKey,
        'redirectTo': SupabaseConfig.passwordSetupRedirectUrl,
      };
      if (deliveryMode == StudentAppAccessDeliveryMode.temporaryPassword) {
        body['password'] = temporaryPassword!.trim();
      }
      final res = await _client.functions.invoke(
        'create-student-app-access',
        body: body,
      );
      final data = res.data;
      if (data is! Map) {
        throw StateError('Risposta accesso app non valida.');
      }
      final map = Map<String, dynamic>.from(data);
      if (map['success'] != true) {
        _throwFromAppAccessFailureMap(map, res.status);
      }
      if (deliveryMode == StudentAppAccessDeliveryMode.emailInvite &&
          map['emailSent'] != true) {
        throw StateError(
          'L’invito non risulta inviato dal provider email. '
          'Nessuna conferma di consegna: non considerare l’account attivato.',
        );
      }
      return StudentAppAccessCredentials.fromEdgeJson(map);
    } on FunctionException catch (e) {
      final map = _functionExceptionPayload(e);
      if (map != null) {
        _throwFromAppAccessFailureMap(map, e.status);
      }
      throw StateError(_parseFunctionExceptionToAppAccessMessage(e));
    } on StudentAppAccessConflictException {
      rethrow;
    } catch (e, st) {
      if (e is StateError || e is ArgumentError) rethrow;
      debugPrint('createStudentAppAccess: $e\n$st');
      throw StateError(
        'Impossibile contattare il servizio accesso app. Verifica la rete e che la funzione sia deployata.',
      );
    }
  }

  @override
  Future<StudentAuthEmailResult> resendStudentActivationEmail({
    required StudentId studentId,
  }) {
    return _invokeStudentAuthEmail(
      action: 'resend_activation',
      studentId: studentId,
    );
  }

  @override
  Future<StudentAuthEmailResult> sendStudentRecoveryEmail({
    required StudentId studentId,
  }) {
    return _invokeStudentAuthEmail(
      action: 'send_recovery',
      studentId: studentId,
    );
  }

  Future<StudentAuthEmailResult> _invokeStudentAuthEmail({
    required String action,
    required StudentId studentId,
  }) async {
    try {
      final res = await _client.functions.invoke(
        'student-auth-email',
        body: <String, dynamic>{
          'action': action,
          'studentId': studentId,
          'redirectTo': SupabaseConfig.passwordSetupRedirectUrl,
        },
      );
      final data = res.data;
      if (data is! Map) {
        throw StateError('Risposta email Auth non valida.');
      }
      final map = Map<String, dynamic>.from(data);
      if (map['success'] != true || map['emailSent'] != true) {
        final err = map['error']?.toString() ??
            'Invio email non riuscito (provider non ha confermato).';
        throw StateError(err);
      }
      return StudentAuthEmailResult.fromEdgeJson(map);
    } on FunctionException catch (e) {
      throw StateError(_parseFunctionExceptionToAppAccessMessage(e));
    } catch (e, st) {
      if (e is StateError || e is ArgumentError) rethrow;
      debugPrint('studentAuthEmail($action): $e\n$st');
      throw StateError(
        'Impossibile contattare il servizio email Auth. Verifica la rete.',
      );
    }
  }

  @override
  Future<StudentAdmin360View?> getStudentAdmin360(StudentId studentId) async {
    final profileRow = await _client
        .from('students')
        .select()
        .eq('id', studentId)
        .maybeSingle();

    if (profileRow == null) return null;

    final profile = mapStudentRowToProfile(
      StudentRow.fromJson(Map<String, dynamic>.from(profileRow)),
    );

    if (_kDebugStudentAdmin360) {
      debugPrint(
        'getStudentAdmin360 DEBUG start studentId=$studentId '
        'profile=${profile.firstName} ${profile.lastName}',
      );
    }

    return _loadStudentAdmin360Detail(studentId, profile);
  }

  @override
  Future<List<PracticeListItem>> listPracticeDossiers() async {
    final dossiersRes = await _client
        .from('practice_dossiers')
        .select(
          'id, student_id, practice_type, registration_date, registry_year, '
          'registry_number, registry_code, practice_number, document_status, practice_status',
        )
        .order('registration_date', ascending: false);

    final rawList = dossiersRes as List<dynamic>;
    if (rawList.isEmpty) return [];

    final dossierRows = <PracticeDossierRow>[];
    for (final e in rawList) {
      try {
        dossierRows.add(
          PracticeDossierRow.fromJson(Map<String, dynamic>.from(e as Map)),
        );
      } catch (err, st) {
        debugPrint(
          'listPracticeDossiers: riga dossier non mappabile: $err\n$st',
        );
      }
    }

    final studentIds = dossierRows
        .map((d) => d.studentId)
        .toSet()
        .toList(growable: false);
    final studentById = <String, StudentRow>{};
    if (studentIds.isNotEmpty) {
      final studentsRes = await _client
          .from('students')
          .select('id, first_name, last_name, email, phone')
          .inFilter('id', studentIds);
      final sList = studentsRes as List<dynamic>;
      for (final e in sList) {
        try {
          final r = StudentRow.fromJson(Map<String, dynamic>.from(e as Map));
          studentById[r.id] = r;
        } catch (err, st) {
          debugPrint(
            'listPracticeDossiers: riga studente non mappabile: $err\n$st',
          );
        }
      }
    }

    final out = <PracticeListItem>[];
    final documentsByStudent = await _loadStudentDocumentsByStudentIds(
      studentIds,
    );
    final photosByStudent = await _loadStudentPhotosByStudentIds(studentIds);
    final dossierIds = dossierRows.map((d) => d.id).toList(growable: false);
    final waiversByDossier = await _loadDocumentWaiversByDossierIds(dossierIds);
    final financialByStudent = await _loadFinancialSummariesByStudentIds(
      studentIds,
    );

    for (final d in dossierRows) {
      try {
        final docs =
            documentsByStudent[d.studentId] ?? const <StudentDocument>[];
        final photos = photosByStudent[d.studentId] ?? const <StudentPhoto>[];
        final waivers =
            waiversByDossier[d.id] ?? const <PracticeDocumentWaiver>[];
        final checklist = evaluatePracticeDocumentChecklist(
          practiceType: d.practiceType,
          documents: docs,
          photos: photos,
          waivers: waivers,
        );
        final summary = PracticeDocumentChecklistSummary.fromChecklist(
          checklist,
        );
        out.add(
          mapPracticeListItemFromRows(
            d,
            studentById[d.studentId],
            documentChecklistSummary: summary,
            financialSummary: financialByStudent[d.studentId],
          ),
        );
      } catch (err, st) {
        debugPrint('listPracticeDossiers: voce lista non mappabile: $err\n$st');
      }
    }
    return out;
  }

  /// Batch `student_financial_summaries` per Directory (PRATICHE.8E). +1 SELECT.
  Future<Map<String, StudentFinancialSummary>>
  _loadFinancialSummariesByStudentIds(List<String> studentIds) async {
    if (studentIds.isEmpty) return {};
    try {
      final res = await _client
          .from('student_financial_summaries')
          .select(
            'student_id, registration_fee_cents, total_paid_cents, '
            'remaining_balance_cents, currency_code',
          )
          .inFilter('student_id', studentIds);
      final out = <String, StudentFinancialSummary>{};
      for (final e in res as List<dynamic>) {
        try {
          final row = StudentFinancialSummaryRow.fromJson(
            Map<String, dynamic>.from(e as Map),
          );
          out[row.studentId] = mapFinancialRowToSummary(row);
        } catch (err, st) {
          debugPrint(
            'listPracticeDossiers student_financial_summaries: '
            'riga non mappabile: $err\n$st',
          );
        }
      }
      return out;
    } catch (e, st) {
      debugPrint(
        'listPracticeDossiers: student_financial_summaries non disponibile: '
        '$e\n$st',
      );
      return {};
    }
  }

  Future<Map<String, List<PracticeDocumentWaiver>>>
  _loadDocumentWaiversByDossierIds(List<String> dossierIds) async {
    if (dossierIds.isEmpty) return {};
    try {
      final res = await _client
          .from('practice_document_waivers')
          .select(
            'id, practice_dossier_id, requirement_id, note, '
            'waived_by_staff_id, created_at, updated_at',
          )
          .inFilter('practice_dossier_id', dossierIds);

      final out = <String, List<PracticeDocumentWaiver>>{};
      for (final item in res as List<dynamic>) {
        try {
          final mapped = mapPracticeDocumentWaiverRowToDomain(
            PracticeDocumentWaiverRow.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          );
          if (mapped == null) continue;
          out.putIfAbsent(mapped.practiceDossierId, () => []).add(mapped);
        } catch (e, st) {
          debugPrint(
            'listPracticeDossiers practice_document_waivers: riga non mappabile: '
            '$e\n$st',
          );
        }
      }
      return out;
    } catch (e, st) {
      debugPrint(
        'listPracticeDossiers: practice_document_waivers non disponibile '
        '(migration non applicata?): $e\n$st',
      );
      return {};
    }
  }

  Future<List<PracticeDocumentWaiver>> _loadDocumentWaiversForDossier(
    PracticeDossierId practiceDossierId,
  ) async {
    final map = await _loadDocumentWaiversByDossierIds([practiceDossierId]);
    return map[practiceDossierId] ?? const [];
  }

  Future<Map<String, List<StudentDocument>>> _loadStudentDocumentsByStudentIds(
    List<String> studentIds,
  ) async {
    if (studentIds.isEmpty) return {};
    final res = await _client
        .from('student_documents')
        .select(
          'id, student_id, practice_dossier_id, document_type, title, '
          'storage_path, file_name, mime_type, status, expires_at, notes, '
          'uploaded_by_staff_id, created_at, updated_at',
        )
        .inFilter('student_id', studentIds);

    final out = <String, List<StudentDocument>>{};
    for (final row in _mapRowsSafe(
      res as List<dynamic>,
      (j) => mapStudentDocumentRowToDomain(StudentDocumentRow.fromJson(j)),
      'listPracticeDossiers student_documents',
    )) {
      out.putIfAbsent(row.studentId, () => []).add(row);
    }
    return out;
  }

  Future<Map<String, List<StudentPhoto>>> _loadStudentPhotosByStudentIds(
    List<String> studentIds,
  ) async {
    if (studentIds.isEmpty) return {};
    final res = await _client
        .from('student_photos')
        .select(
          'id, student_id, photo_kind, storage_path, file_name, mime_type, '
          'notes, uploaded_by_staff_id, created_at, updated_at',
        )
        .inFilter('student_id', studentIds);

    final out = <String, List<StudentPhoto>>{};
    for (final row in _mapRowsSafe(
      res as List<dynamic>,
      (j) => mapStudentPhotoRowToDomain(StudentPhotoRow.fromJson(j)),
      'listPracticeDossiers student_photos',
    )) {
      out.putIfAbsent(row.studentId, () => []).add(row);
    }
    return out;
  }

  @override
  Future<List<GuidanceListItem>> listGuidanceAppointments() async {
    final res = await _client
        .from('guidance_appointments')
        .select(
          'id, student_id, lesson_date, start_time, end_time, instructor_name, '
          'instructor_staff_id, lesson_type, reminder_status, completion_outcome, notes',
        )
        .order('lesson_date', ascending: false)
        .order('start_time', ascending: false);

    final rawList = res as List<dynamic>;
    if (rawList.isEmpty) return [];

    final rows = <GuidanceAppointmentRow>[];
    for (final e in rawList) {
      try {
        rows.add(
          GuidanceAppointmentRow.fromJson(Map<String, dynamic>.from(e as Map)),
        );
      } catch (err, st) {
        debugPrint('listGuidanceAppointments: riga non mappabile: $err\n$st');
      }
    }

    final studentIds = rows
        .map((d) => d.studentId)
        .toSet()
        .toList(growable: false);
    final studentById = <String, StudentRow>{};
    if (studentIds.isNotEmpty) {
      final studentsRes = await _client
          .from('students')
          .select('id, first_name, last_name, email, phone')
          .inFilter('id', studentIds);
      final sList = studentsRes as List<dynamic>;
      for (final e in sList) {
        try {
          final r = StudentRow.fromJson(Map<String, dynamic>.from(e as Map));
          studentById[r.id] = r;
        } catch (err, st) {
          debugPrint(
            'listGuidanceAppointments: riga studente non mappabile: $err\n$st',
          );
        }
      }
    }

    final out = <GuidanceListItem>[];
    for (final d in rows) {
      try {
        out.add(mapGuidanceListItemFromRows(d, studentById[d.studentId]));
      } catch (err, st) {
        debugPrint(
          'listGuidanceAppointments: voce lista non mappabile: $err\n$st',
        );
      }
    }
    return out;
  }

  @override
  Future<List<AccountingPaymentListItem>> listAccountingPayments() async {
    final payRes = await _client
        .from('payments')
        .select(
          'id, student_id, amount_cents, currency_code, received_at, method, '
          'receipt_reference, fiscal_receipt_number, notes, recorded_by_staff_id',
        )
        .order('received_at', ascending: false);

    final rawList = payRes as List<dynamic>;
    if (rawList.isEmpty) return [];

    final payRows = <PaymentRow>[];
    for (final e in rawList) {
      try {
        payRows.add(PaymentRow.fromJson(Map<String, dynamic>.from(e as Map)));
      } catch (err, st) {
        debugPrint(
          'listAccountingPayments: riga pagamento non mappabile: $err\n$st',
        );
      }
    }
    if (payRows.isEmpty) return [];

    final studentIds = payRows
        .map((p) => p.studentId)
        .toSet()
        .toList(growable: false);
    final studentById = <String, StudentRow>{};
    if (studentIds.isNotEmpty) {
      final studentsRes = await _client
          .from('students')
          .select('id, first_name, last_name, email, phone')
          .inFilter('id', studentIds);
      final sList = studentsRes as List<dynamic>;
      for (final e in sList) {
        try {
          final r = StudentRow.fromJson(Map<String, dynamic>.from(e as Map));
          studentById[r.id] = r;
        } catch (err, st) {
          debugPrint(
            'listAccountingPayments: riga studente non mappabile: $err\n$st',
          );
        }
      }
    }

    final out = <AccountingPaymentListItem>[];
    for (final p in payRows) {
      try {
        out.add(
          mapPaymentAndStudentToAccountingListItem(p, studentById[p.studentId]),
        );
      } catch (err, st) {
        debugPrint(
          'listAccountingPayments: voce lista non mappabile: $err\n$st',
        );
      }
    }
    return out;
  }

  Future<StudentAdmin360View> _loadStudentAdmin360Detail(
    StudentId studentId,
    StudentProfile profile,
  ) async {
    // Ogni sezione è isolata: un errore su documenti/esami/studio non svuota guide/pagamenti.
    final finRaw = await _load360SectionSafe<Object?>(
      studentId: studentId,
      section: 'student_financial_summaries',
      fallback: null,
      load: () => _client
          .from('student_financial_summaries')
          .select()
          .eq('student_id', studentId)
          .maybeSingle(),
    );

    final paymentsRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'payments',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('payments')
            .select(
              'id, student_id, amount_cents, currency_code, received_at, method, '
              'receipt_reference, fiscal_receipt_number, notes, recorded_by_staff_id',
            )
            .eq('student_id', studentId)
            .order('received_at', ascending: false);
        return res as List<dynamic>;
      },
    );

    final guidanceRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'guidance_appointments',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('guidance_appointments')
            .select(
              'id, student_id, lesson_date, start_time, end_time, instructor_name, '
              'instructor_staff_id, lesson_type, reminder_status, completion_outcome, '
              'notes, created_at, updated_at',
            )
            .eq('student_id', studentId)
            .order('lesson_date', ascending: true);
        return res as List<dynamic>;
      },
    );

    final examsRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'exam_attempts',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('exam_attempts')
            .select()
            .eq('student_id', studentId);
        return res as List<dynamic>;
      },
    );

    final practiceRaw = await _load360SectionSafe<Object?>(
      studentId: studentId,
      section: 'practice_dossiers',
      fallback: null,
      load: () => _client
          .from('practice_dossiers')
          .select()
          .eq('student_id', studentId)
          .maybeSingle(),
    );

    final documentsRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'student_documents',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('student_documents')
            .select(
              'id, student_id, practice_dossier_id, document_type, title, '
              'storage_path, file_name, mime_type, status, expires_at, notes, '
              'uploaded_by_staff_id, created_at, updated_at',
            )
            .eq('student_id', studentId)
            .order('created_at', ascending: false);
        return res as List<dynamic>;
      },
    );

    final photosRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'student_photos',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('student_photos')
            .select(
              'id, student_id, photo_kind, storage_path, file_name, mime_type, '
              'notes, uploaded_by_staff_id, created_at, updated_at',
            )
            .eq('student_id', studentId)
            .order('created_at', ascending: false);
        return res as List<dynamic>;
      },
    );

    final staffNotesRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'staff_internal_notes',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('staff_internal_notes')
            .select()
            .eq('student_id', studentId)
            .order('created_at', ascending: false);
        return res as List<dynamic>;
      },
    );

    final activityRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'backoffice_activity_events',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('backoffice_activity_events')
            .select()
            .eq('student_id', studentId)
            .order('occurred_at', ascending: false);
        return res as List<dynamic>;
      },
    );

    final sheetUnlocksRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'lesson_quiz_sheet_unlocks',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('lesson_quiz_sheet_unlocks')
            .select()
            .eq('student_id', studentId);
        return res as List<dynamic>;
      },
    );

    final examAccessRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'exam_quiz_access',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('exam_quiz_access')
            .select()
            .eq('student_id', studentId);
        return res as List<dynamic>;
      },
    );

    final errorReviewRaw = await _load360SectionSafe<List<dynamic>>(
      studentId: studentId,
      section: 'error_review_topic_assignments',
      fallback: const [],
      load: () async {
        final res = await _client
            .from('error_review_topic_assignments')
            .select()
            .eq('student_id', studentId);
        return res as List<dynamic>;
      },
    );

    StudentFinancialSummary financial;
    if (finRaw == null) {
      financial = StudentFinancialSummary(
        studentId: studentId,
        registrationFeeCents: 0,
        currencyCode: 'EUR',
        totalPaidCents: 0,
        remainingBalanceCents: 0,
      );
    } else {
      try {
        financial = mapFinancialRowToSummary(
          StudentFinancialSummaryRow.fromJson(
            Map<String, dynamic>.from(finRaw as Map<dynamic, dynamic>),
          ),
        );
      } catch (e, st) {
        debugPrint(
          'getStudentAdmin360: riepilogo finanziario non mappabile: $e\n$st',
        );
        financial = StudentFinancialSummary(
          studentId: studentId,
          registrationFeeCents: 0,
          currencyCode: 'EUR',
          totalPaidCents: 0,
          remainingBalanceCents: 0,
        );
      }
    }

    final payments = _mapRowsSafe(
      paymentsRaw,
      (j) => mapPaymentRowToDomain(PaymentRow.fromJson(j)),
      'getStudentAdmin360 payments',
    );

    var usedFinancialFallback = false;
    if (payments.isNotEmpty) {
      final paidSum = payments.fold<int>(0, (s, p) => s + p.amountCents);
      if (paidSum != financial.totalPaidCents) {
        usedFinancialFallback = true;
        debugPrint(
          'getStudentAdmin360: fallback client-side riepilogo contabilità '
          '(studentId=$studentId, summary.totalPaidCents=${financial.totalPaidCents}, '
          'paidSumFromPayments=$paidSum) — uso somma incassi da lista payments.',
        );
        financial = StudentFinancialSummary(
          studentId: financial.studentId,
          registrationFeeCents: financial.registrationFeeCents,
          currencyCode: financial.currencyCode,
          totalPaidCents: paidSum,
          remainingBalanceCents: (financial.registrationFeeCents - paidSum)
              .clamp(0, 1 << 31),
          accountingNotes: financial.accountingNotes,
          lastUpdatedAt: financial.lastUpdatedAt,
        );
      }
    }

    final appointments = _mapRowsSafe(
      guidanceRaw,
      (j) => mapGuidanceRowToDomain(GuidanceAppointmentRow.fromJson(j)),
      'getStudentAdmin360 guidance',
    );

    _debug360Summary(
      studentId: studentId,
      profile: profile,
      guidanceRaw: guidanceRaw,
      paymentsRaw: paymentsRaw,
      finRaw: finRaw,
      appointments: appointments,
      payments: payments,
      financial: financial,
      usedFinancialFallback: usedFinancialFallback,
    );

    final exams = _mapRowsSafe(
      examsRaw,
      (j) => mapExamAttemptRowToDomain(ExamAttemptRow.fromJson(j)),
      'getStudentAdmin360 exams',
    );

    final theory = exams
        .where((e) => e.examType == ExamAttemptType.theory)
        .toList();
    final pract = exams
        .where((e) => e.examType == ExamAttemptType.practical)
        .toList();

    final practiceRawValue = practiceRaw;
    PracticeLicenseDossier? practice;
    if (practiceRawValue != null) {
      try {
        practice = mapPracticeRowToDomain(
          PracticeDossierRow.fromJson(
            Map<String, dynamic>.from(practiceRawValue as Map),
          ),
        );
      } catch (e, st) {
        debugPrint(
          'getStudentAdmin360 WARNING practice_dossiers mapping failed for '
          'studentId=$studentId: $e\n$st',
        );
        practice = null;
      }
    }

    final documents = _mapRowsSafe(
      documentsRaw,
      (j) => mapStudentDocumentRowToDomain(StudentDocumentRow.fromJson(j)),
      'getStudentAdmin360 documents',
    );

    final photos = _mapRowsSafe(
      photosRaw,
      (j) => mapStudentPhotoRowToDomain(StudentPhotoRow.fromJson(j)),
      'getStudentAdmin360 photos',
    );

    final staffNotes = _mapRowsSafe(
      staffNotesRaw,
      (j) => mapStaffNoteRowToDomain(StaffInternalNoteRow.fromJson(j)),
      'getStudentAdmin360 staff_notes',
    );

    final activityLog = _mapRowsSafe(
      activityRaw,
      (j) => mapActivityRowToDomain(BackofficeActivityEventRow.fromJson(j)),
      'getStudentAdmin360 activity',
    );

    final sheetUnlocks = _mapRowsSafe(
      sheetUnlocksRaw,
      mapLessonQuizSheetUnlockFromJson,
      'getStudentAdmin360 sheet_unlocks',
    );

    final examAccessByCategory = _mapRowsSafe(
      examAccessRaw,
      mapExamQuizAccessFromJson,
      'getStudentAdmin360 exam_access',
    );

    final errorReviewAssignments = _mapRowsSafe(
      errorReviewRaw,
      mapErrorReviewTopicFromJson,
      'getStudentAdmin360 error_review',
    );

    final studyProgress = StudentStudyProgressBundle(
      studentId: studentId,
      assignedLessons: const [],
      sheetUnlocks: sheetUnlocks,
      examAccessByCategory: examAccessByCategory,
      errorReviewAssignments: errorReviewAssignments,
    );

    final documentWaivers = practice == null
        ? const <PracticeDocumentWaiver>[]
        : await _load360SectionSafe<List<PracticeDocumentWaiver>>(
            studentId: studentId,
            section: 'practice_document_waivers',
            fallback: const [],
            load: () => _loadDocumentWaiversForDossier(practice!.id),
          );

    return StudentAdmin360View(
      profile: profile,
      studyProgress: studyProgress,
      appointments: appointments,
      examSummary: StudentExamSummary(
        studentId: studentId,
        theoryAttempts: theory,
        practicalAttempts: pract,
      ),
      financialSummary: financial,
      payments: payments,
      practiceDossier: practice,
      documents: documents,
      photos: photos,
      documentWaivers: documentWaivers,
      staffNotes: staffNotes,
      activityLog: activityLog,
    );
  }

  @override
  Future<String> createStudentDocumentSignedUrl(String storagePath) {
    return _createPrivateFileSignedUrl(
      bucket: 'student-documents',
      storagePath: storagePath,
    );
  }

  @override
  Future<String> createStudentPhotoSignedUrl(String storagePath) {
    return _createPrivateFileSignedUrl(
      bucket: 'student-photos',
      storagePath: storagePath,
    );
  }

  Future<String> _createPrivateFileSignedUrl({
    required String bucket,
    required String storagePath,
  }) {
    return _client.storage.from(bucket).createSignedUrl(storagePath, 60);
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
    final safeFileName = _sanitizeFileName(fileName);
    final storagePath =
        'students/$studentId/documents/${DateTime.now().microsecondsSinceEpoch}_$safeFileName';

    await _client.storage
        .from('student-documents')
        .uploadBinary(
          storagePath,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );

    final metadata = <String, dynamic>{
      'student_id': studentId,
      'document_type': StudentDocumentTypes.documentTypeToDb(documentType),
      'title': title.trim().isEmpty ? fileName : title.trim(),
      'storage_path': storagePath,
      'file_name': fileName,
      'status': 'pending',
    };
    if (practiceDossierId != null) {
      metadata['practice_dossier_id'] = practiceDossierId;
    }
    if (mimeType != null && mimeType.isNotEmpty) {
      metadata['mime_type'] = mimeType;
    }
    if (expiresAt != null) {
      metadata['expires_at'] = _dateOnlyIso(expiresAt);
    }
    if (notes != null && notes.trim().isNotEmpty) {
      metadata['notes'] = notes.trim();
    }
    if (_staffUserId != null) {
      metadata['uploaded_by_staff_id'] = _staffUserId;
    }

    final row = await _client
        .from('student_documents')
        .insert(metadata)
        .select()
        .single();

    return mapStudentDocumentRowToDomain(
      StudentDocumentRow.fromJson(Map<String, dynamic>.from(row)),
    );
  }

  @override
  Future<void> deleteStudentDocument({
    required String documentId,
    String? storagePath,
  }) async {
    final path = storagePath?.trim();
    if (path != null && path.isNotEmpty) {
      try {
        await _client.storage.from('student-documents').remove([path]);
      } catch (e, st) {
        debugPrint(
          'deleteStudentDocument: rimozione storage non riuscita '
          '(path=$path): $e\n$st',
        );
      }
    }

    await _client.from('student_documents').delete().eq('id', documentId);
  }

  @override
  Future<void> setPracticeDocumentRequirementWaived({
    required StudentId studentId,
    required PracticeDossierId practiceDossierId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
    String? note,
  }) async {
    final trimmedNote = note?.trim();
    final payload = <String, dynamic>{
      'practice_dossier_id': practiceDossierId,
      'requirement_id': requirementId.name,
      'note': (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
      'waived_by_staff_id': _staffUserId,
    };
    await _client
        .from('practice_document_waivers')
        .upsert(payload, onConflict: 'practice_dossier_id,requirement_id');

    await _insertPracticeDocumentWaiverActivity(
      studentId: studentId,
      practiceDossierId: practiceDossierId,
      requirementId: requirementId,
      practiceType: practiceType,
      waived: true,
      note: trimmedNote,
    );
  }

  @override
  Future<void> clearPracticeDocumentRequirementWaiver({
    required StudentId studentId,
    required PracticeDossierId practiceDossierId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
  }) async {
    await _client
        .from('practice_document_waivers')
        .delete()
        .eq('practice_dossier_id', practiceDossierId)
        .eq('requirement_id', requirementId.name);

    await _insertPracticeDocumentWaiverActivity(
      studentId: studentId,
      practiceDossierId: practiceDossierId,
      requirementId: requirementId,
      practiceType: practiceType,
      waived: false,
    );
  }

  /// Stesso helper di [updatePracticeDossier]: [_insertActivity] con studentId noto.
  Future<void> _insertPracticeDocumentWaiverActivity({
    required StudentId studentId,
    required PracticeDossierId practiceDossierId,
    required PracticeDocumentRequirementId requirementId,
    String? practiceType,
    required bool waived,
    String? note,
  }) async {
    final label = practiceDocumentRequirementLabel(
      requirementId,
      practiceType: practiceType,
    );
    final title = waived
        ? 'Documento segnato non necessario'
        : 'Documento ripristinato come richiesto';
    final description = waived
        ? practiceDocumentWaiverActivityDescription(
            requirementLabel: label,
            note: note,
          )
        : label;

    try {
      await _insertActivity(
        studentId: studentId,
        type: BackofficeActivityType.practiceDossierUpdated,
        title: title,
        description: description,
      );
    } catch (e, st) {
      debugPrint(
        '[Backoffice] activity log waiver FALLITO: title="$title" '
        'studentId=$studentId dossierId=$practiceDossierId '
        'requirement=${requirementId.name} staffId=$_staffUserId',
      );
      debugPrint('[Backoffice] activity log waiver errore: $e\n$st');
    }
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
    final safeFileName = _sanitizeFileName(fileName);
    final storagePath =
        'students/$studentId/photos/${DateTime.now().microsecondsSinceEpoch}_$safeFileName';

    await _client.storage
        .from('student-photos')
        .uploadBinary(
          storagePath,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: mimeType, upsert: false),
        );

    final metadata = <String, dynamic>{
      'student_id': studentId,
      'photo_kind': StudentDocumentTypes.photoKindToDb(photoKind),
      'storage_path': storagePath,
      'file_name': fileName,
    };
    if (mimeType != null && mimeType.isNotEmpty) {
      metadata['mime_type'] = mimeType;
    }
    if (notes != null && notes.trim().isNotEmpty) {
      metadata['notes'] = notes.trim();
    }
    if (_staffUserId != null) {
      metadata['uploaded_by_staff_id'] = _staffUserId;
    }

    final row = await _client
        .from('student_photos')
        .insert(metadata)
        .select()
        .single();

    return mapStudentPhotoRowToDomain(
      StudentPhotoRow.fromJson(Map<String, dynamic>.from(row)),
    );
  }

  String _sanitizeFileName(String fileName) {
    final withoutPath = fileName.split(RegExp(r'[/\\]+')).last.trim();
    final normalized = withoutPath
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final cleaned = normalized.replaceAll(RegExp(r'^[._-]+|[._-]+$'), '');
    return cleaned.isEmpty ? 'file' : cleaned;
  }

  String _dateOnlyIso(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Future<void> setLessonSheetUnlocked({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
    required bool unlocked,
  }) async {
    final now = DateTime.now().toUtc();
    final cat = licenseCategoryColumn(categoryId);
    await _client.from('lesson_quiz_sheet_unlocks').upsert({
      'student_id': studentId,
      'license_category': cat,
      'lesson_number': lessonNumber,
      'sheet_number': sheetNumber,
      'unlocked': unlocked,
      'unlocked_at': unlocked ? now.toIso8601String() : null,
      'revoked_at': unlocked ? null : now.toIso8601String(),
      'unlocked_by_staff_id': unlocked ? _staffUserId : null,
    }, onConflict: 'student_id,license_category,lesson_number,sheet_number');

    _syncStudyAccessIfCurrentStudent(
      studentId: studentId,
      apply: () => studyAccessWritableRepository.applyLessonQuizSheetUnlock(
        categoryId: categoryId,
        lessonNumber: lessonNumber,
        sheetNumber: sheetNumber,
        unlocked: unlocked,
      ),
    );

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.studyAccessChanged,
      title: 'Accesso studio: scheda quiz',
      description:
          'Lezione $lessonNumber · scheda $sheetNumber · ${unlocked ? 'sbloccata' : 'revocata'}',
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
    if (sheetCount <= 0) return;
    final now = DateTime.now().toUtc();
    final cat = licenseCategoryColumn(categoryId);
    final rows = <Map<String, dynamic>>[];
    for (var s = 1; s <= sheetCount; s++) {
      rows.add({
        'student_id': studentId,
        'license_category': cat,
        'lesson_number': lessonNumber,
        'sheet_number': s,
        'unlocked': unlocked,
        'unlocked_at': unlocked ? now.toIso8601String() : null,
        'revoked_at': unlocked ? null : now.toIso8601String(),
        'unlocked_by_staff_id': unlocked ? _staffUserId : null,
      });
    }
    await _client
        .from('lesson_quiz_sheet_unlocks')
        .upsert(
          rows,
          onConflict: 'student_id,license_category,lesson_number,sheet_number',
        );

    _syncStudyAccessIfCurrentStudent(
      studentId: studentId,
      apply: () {
        for (var s = 1; s <= sheetCount; s++) {
          studyAccessWritableRepository.applyLessonQuizSheetUnlock(
            categoryId: categoryId,
            lessonNumber: lessonNumber,
            sheetNumber: s,
            unlocked: unlocked,
          );
        }
      },
    );

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.studyAccessChanged,
      title: 'Accesso studio: scheda quiz',
      description:
          'Lezione $lessonNumber · tutte le schede · ${unlocked ? 'sbloccate' : 'revocate'}',
    );
  }

  @override
  Future<void> setExamQuizAccessForCategory({
    required StudentId studentId,
    required LicenseCategoryId categoryId,
    required bool examUnlocked,
  }) async {
    final now = DateTime.now().toUtc();
    final cat = licenseCategoryColumn(categoryId);
    await _client.from('exam_quiz_access').upsert({
      'student_id': studentId,
      'license_category': cat,
      'exam_unlocked': examUnlocked,
      'updated_at': now.toIso8601String(),
      'updated_by_staff_id': _staffUserId,
    }, onConflict: 'student_id,license_category');

    _syncStudyAccessIfCurrentStudent(
      studentId: studentId,
      apply: () => studyAccessWritableRepository.applyExamQuizUnlock(
        categoryId: categoryId,
        unlocked: examUnlocked,
      ),
    );

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.studyAccessChanged,
      title: 'Accesso studio: quiz esame',
      description: examUnlocked ? 'Abilitato' : 'Disabilitato',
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
    final now = DateTime.now().toUtc();
    final cat = licenseCategoryColumn(categoryId);

    final existing = await _client
        .from('error_review_topic_assignments')
        .select()
        .eq('student_id', studentId)
        .eq('license_category', cat)
        .eq('lesson_number', lessonNumber)
        .maybeSingle();

    final mergedNote =
        didacticNote ??
        (existing != null ? existing['didactic_note'] as String? : null);

    await _client.from('error_review_topic_assignments').upsert({
      'student_id': studentId,
      'license_category': cat,
      'lesson_number': lessonNumber,
      'topic_unlocked': topicUnlocked,
      'didactic_note': mergedNote,
      'updated_at': now.toIso8601String(),
      'updated_by_staff_id': _staffUserId,
    }, onConflict: 'student_id,license_category,lesson_number');

    _syncStudyAccessIfCurrentStudent(
      studentId: studentId,
      apply: () => studyAccessWritableRepository.applyErrorReviewTopicUnlock(
        categoryId: categoryId,
        lessonNumber: lessonNumber,
        unlocked: topicUnlocked,
      ),
    );

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.studyAccessChanged,
      title: 'Accesso studio: ripasso errori',
      description:
          'Lezione $lessonNumber · ${topicUnlocked ? 'assegnato' : 'revocato'}',
    );
  }

  Future<StudentFinancialSummaryRow> _ensureFinancialRow(
    StudentId studentId,
  ) async {
    final finRaw = await _client
        .from('student_financial_summaries')
        .select()
        .eq('student_id', studentId)
        .maybeSingle();

    if (finRaw != null) {
      return StudentFinancialSummaryRow.fromJson(
        Map<String, dynamic>.from(finRaw as Map),
      );
    }

    await _client.from('student_financial_summaries').insert({
      'student_id': studentId,
      'registration_fee_cents': 0,
      'currency_code': 'EUR',
      'total_paid_cents': 0,
      'remaining_balance_cents': 0,
    });

    final again = await _client
        .from('student_financial_summaries')
        .select()
        .eq('student_id', studentId)
        .single();

    return StudentFinancialSummaryRow.fromJson(
      Map<String, dynamic>.from(again as Map),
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
    if (amountCents <= 0) {
      throw ArgumentError.value(amountCents, 'amountCents', 'must be > 0');
    }

    await _client.rpc(
      'record_payment',
      params: {
        'p_student_id': studentId,
        'p_amount_cents': amountCents,
        'p_method': method.name,
        'p_received_at': receivedAt.toUtc().toIso8601String(),
        'p_notes': notes,
        'p_receipt_reference': receiptReference,
        'p_activity_title': 'Pagamento registrato',
        'p_activity_description':
            '${(amountCents / 100).toStringAsFixed(2)} € · ${_methodLabel(method)}',
        'p_idempotency_key': idempotencyKey,
      },
    );
  }

  String _methodLabel(PaymentMethod m) {
    switch (m) {
      case PaymentMethod.card:
        return 'Carta';
      case PaymentMethod.sepaBankTransfer:
        return 'Bonifico';
      case PaymentMethod.cash:
        return 'Contanti';
      case PaymentMethod.check:
        return 'Assegno';
      case PaymentMethod.other:
        return 'Welfare';
    }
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
    final day = DateTime(lessonDate.year, lessonDate.month, lessonDate.day);
    await _client.from('guidance_appointments').insert({
      'student_id': studentId,
      'lesson_date': dateOnlyIso(day),
      'start_time': startTime?.toUtc().toIso8601String(),
      'end_time': endTime?.toUtc().toIso8601String(),
      'instructor_name': instructorName,
      'lesson_type': lessonType.name,
      'reminder_status': AppointmentReminderStatus.scheduled.name,
      'completion_outcome': AppointmentCompletionOutcome.pending.name,
      'notes': notes,
    });

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.guidanceAppointmentAdded,
      title: 'Guida / appuntamento registrato',
      description: '${instructorName ?? '—'} · ${_lessonTypeLabel(lessonType)}',
    );
  }

  @override
  Future<void> updateGuidanceAppointmentOutcome({
    required AppointmentId appointmentId,
    required AppointmentCompletionOutcome outcome,
  }) async {
    if (outcome != AppointmentCompletionOutcome.attended &&
        outcome != AppointmentCompletionOutcome.absent) {
      throw ArgumentError('Esito non supportato in V1: ${outcome.name}');
    }
    await _client
        .from('guidance_appointments')
        .update({'completion_outcome': outcome.name})
        .eq('id', appointmentId);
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
    final day = DateTime(lessonDate.year, lessonDate.month, lessonDate.day);
    await _client
        .from('guidance_appointments')
        .update({
          'student_id': studentId,
          'lesson_date': dateOnlyIso(day),
          'start_time': startTime?.toUtc().toIso8601String(),
          'end_time': endTime?.toUtc().toIso8601String(),
          'instructor_name': instructorName,
          'notes': notes,
        })
        .eq('id', appointmentId);
  }

  @override
  Future<void> deleteGuidanceAppointment({
    required AppointmentId appointmentId,
  }) async {
    await _client
        .from('guidance_appointments')
        .delete()
        .eq('id', appointmentId);
  }

  String _lessonTypeLabel(GuidanceLessonType t) {
    switch (t) {
      case GuidanceLessonType.theory:
        return 'Teoria';
      case GuidanceLessonType.practiceSea:
        return 'Pratica mare';
      case GuidanceLessonType.practiceSimulator:
        return 'Simulatore';
      case GuidanceLessonType.officeMeeting:
        return 'Segreteria';
      case GuidanceLessonType.examPrep:
        return 'Pre-esame';
      case GuidanceLessonType.other:
        return 'Altro';
    }
  }

  @override
  Future<void> addInternalNote({
    required StudentId studentId,
    required String body,
    String? authorStaffName,
    StaffNoteCategory category = StaffNoteCategory.general,
  }) async {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return;

    final authorName = authorStaffName?.trim().isEmpty ?? true
        ? null
        : authorStaffName!.trim();

    await _client.from('staff_internal_notes').insert({
      'student_id': studentId,
      'body': trimmed,
      'category': category.name,
      'author_staff_id': _staffUserId,
      'author_display_name': authorName,
    });

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.internalNoteAdded,
      title: 'Nota interna aggiunta',
      description:
          '${_staffNoteCategoryLabel(category)} · '
          '${trimmed.length > 80 ? '${trimmed.substring(0, 80)}…' : trimmed}',
    );
  }

  String _staffNoteCategoryLabel(StaffNoteCategory c) {
    switch (c) {
      case StaffNoteCategory.general:
        return 'Generale';
      case StaffNoteCategory.accounting:
        return 'Contabilità';
      case StaffNoteCategory.study:
        return 'Studio';
      case StaffNoteCategory.exam:
        return 'Esami';
    }
  }

  @override
  Future<void> updateStudentPhone({
    required StudentId studentId,
    required String phoneE164,
    required String phoneCountryIso2,
  }) async {
    final phone = phoneE164.trim();
    final iso2 = phoneCountryIso2.trim().toUpperCase();
    if (phone.isEmpty || iso2.isEmpty) {
      throw ArgumentError('Telefono e paese sono obbligatori.');
    }
    try {
      await _client
          .from('students')
          .update(<String, dynamic>{'phone': phone, 'phone_country_iso2': iso2})
          .eq('id', studentId);
    } on PostgrestException catch (e) {
      throw StateError(e.message);
    }

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.profileInternalNoteUpdated,
      title: 'Cellulare aggiornato',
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
    final payload = studentAnagraficaUpdatePayload(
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
    try {
      await _client.from('students').update(payload).eq('id', studentId);
    } on PostgrestException catch (e) {
      throw StateError(friendlyStudentWriteError(e) ?? e.message);
    }

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.profileInternalNoteUpdated,
      title: 'Anagrafica aggiornata',
    );
  }

  @override
  Future<void> updateProfileLegacyInternalNote({
    required StudentId studentId,
    String? internalNotes,
  }) async {
    final v = internalNotes?.trim().isEmpty ?? true
        ? null
        : internalNotes!.trim();

    await _client.from('students').update({'notes': v}).eq('id', studentId);

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.profileInternalNoteUpdated,
      title: 'Note anagrafiche interne aggiornate',
    );
  }

  Future<int> _nextExamAttemptNumber(
    StudentId studentId,
    ExamAttemptType examType,
  ) async {
    final r = await _client
        .from('exam_attempts')
        .select('attempt_number')
        .eq('student_id', studentId)
        .eq('exam_type', examType.name)
        .order('attempt_number', ascending: false)
        .limit(1)
        .maybeSingle();

    if (r == null) return 1;
    final n = (r['attempt_number'] as num?)?.toInt() ?? 0;
    return n + 1;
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
    final attemptNumber = await _nextExamAttemptNumber(studentId, examType);

    await _client.from('exam_attempts').insert({
      'student_id': studentId,
      'exam_type': examType.name,
      'attempt_number': attemptNumber,
      'result': result.name,
      'exam_date': dateOnlyIso(examDate),
      'score_or_label': scoreOrLabel?.trim().isEmpty ?? true
          ? null
          : scoreOrLabel!.trim(),
      'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
      'recorded_by_staff_id': _staffUserId,
    });

    final typeLabel = examType == ExamAttemptType.theory ? 'Teoria' : 'Pratica';
    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.examResultRecorded,
      title: 'Esito esame registrato ($typeLabel)',
      description: '${_examResultLabel(result)} · n. $attemptNumber',
    );
  }

  String _examResultLabel(ExamAttemptResult r) {
    switch (r) {
      case ExamAttemptResult.pending:
        return 'In attesa';
      case ExamAttemptResult.scheduled:
        return 'Programmato';
      case ExamAttemptResult.passed:
        return 'Superato';
      case ExamAttemptResult.failed:
        return 'Non superato';
      case ExamAttemptResult.exempt:
        return 'Esente';
      case ExamAttemptResult.noShow:
        return 'Assente';
    }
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
    final existing = await _client
        .from('practice_dossiers')
        .select()
        .eq('student_id', studentId)
        .maybeSingle();

    PracticeDossierRow? row;
    if (existing != null) {
      row = PracticeDossierRow.fromJson(
        Map<String, dynamic>.from(existing as Map),
      );
    }

    final ds =
        documentStatus ??
        (row != null
            ? _enumDocumentFromString(row.documentStatus)
            : LicenseDocumentStatus.notStarted);
    final ps =
        practiceStatus ??
        (row != null
            ? _enumPracticeFromString(row.practiceStatus)
            : PracticeFileStatus.notOpen);

    final mergedPractice = practiceNumber?.trim().isEmpty ?? true
        ? row?.practiceNumber
        : practiceNumber!.trim();
    final mergedLicense = licenseNumber?.trim().isEmpty ?? true
        ? row?.licenseNumber
        : licenseNumber!.trim();
    final mergedIssue = issueDate ?? row?.issueDate;
    final mergedExpiry = expirationDate ?? row?.expirationDate;
    final mergedAuth = authorityNotes?.trim().isEmpty ?? true
        ? row?.authorityNotes
        : authorityNotes!.trim();

    // Non includere registry_* / registry_confirmation_status:
    // solo RPC admin (assign/rectify/classificazione) con guard DB.
    await _client.from('practice_dossiers').upsert({
      'student_id': studentId,
      'practice_type': row?.practiceType ?? 'new_license',
      'registration_date': dateOnlyIso(row?.registrationDate),
      'practice_number': mergedPractice,
      'license_number': mergedLicense,
      'issue_date': dateOnlyIso(mergedIssue),
      'expiration_date': dateOnlyIso(mergedExpiry),
      'document_status': ds.name,
      'practice_status': ps.name,
      'authority_notes': mergedAuth,
      'updated_by_staff_id': _staffUserId,
      'last_checked_at': DateTime.now().toUtc().toIso8601String(),
    }, onConflict: 'student_id');

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.practiceDossierUpdated,
      title: 'Pratica / documenti aggiornati',
      description: 'Stato doc.: ${_documentStatusLabel(ds)}',
    );
  }

  LicenseDocumentStatus _enumDocumentFromString(String raw) {
    for (final v in LicenseDocumentStatus.values) {
      if (v.name == raw) return v;
    }
    return LicenseDocumentStatus.notStarted;
  }

  PracticeFileStatus _enumPracticeFromString(String raw) {
    for (final v in PracticeFileStatus.values) {
      if (v.name == raw) return v;
    }
    return PracticeFileStatus.notOpen;
  }

  String _documentStatusLabel(LicenseDocumentStatus s) {
    switch (s) {
      case LicenseDocumentStatus.notStarted:
        return 'Non avviato';
      case LicenseDocumentStatus.collected:
        return 'Raccolta doc.';
      case LicenseDocumentStatus.submittedToAuthority:
        return 'Inviato';
      case LicenseDocumentStatus.issued:
        return 'Rilasciato';
      case LicenseDocumentStatus.revoked:
        return 'Revocato';
      case LicenseDocumentStatus.expired:
        return 'Scaduto';
    }
  }

  @override
  Future<void> appendActivityEvent(BackofficeActivityEvent event) async {
    if (!isActivityEventTypePersisted(event.type)) return;
    await _client.from('backoffice_activity_events').insert({
      'student_id': event.studentId,
      'event_type': event.type.name,
      'title': event.title,
      'description': event.description,
      'occurred_at': event.occurredAt.toUtc().toIso8601String(),
      'actor_staff_id': _staffUserId,
    });
  }

  @override
  Future<void> updateStudentOnboardingStatus({
    required StudentId studentId,
    required StudentOnboardingStatus status,
    String? onboardingNotes,
    String? activityTitle,
    String? activityDescription,
  }) async {
    final existing = await _client
        .from('students')
        .select('onboarding_status, onboarding_notes')
        .eq('id', studentId)
        .maybeSingle();

    final oldRaw = existing == null
        ? null
        : existing['onboarding_status'] as String?;
    final old = studentOnboardingStatusFromDb(oldRaw ?? 'pending_review');

    final notesUpdate = onboardingNotes == null
        ? null
        : onboardingNotes.trim().isEmpty
        ? null
        : onboardingNotes.trim();

    final patch = <String, dynamic>{
      'onboarding_status': studentOnboardingStatusDbValue(status),
    };
    if (onboardingNotes != null) {
      patch['onboarding_notes'] = notesUpdate;
    }

    if (old == status && onboardingNotes == null) {
      return;
    }

    await _client.from('students').update(patch).eq('id', studentId);

    if (old == status) return;

    final logTitle = activityTitle ?? 'Onboarding aggiornato';
    final logDescription =
        activityDescription ??
        (activityTitle != null
            ? null
            : '${studentOnboardingStatusLabelIt(old)} → '
                  '${studentOnboardingStatusLabelIt(status)}');

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.onboardingStatusChanged,
      title: logTitle,
      description: logDescription,
    );
  }

  @override
  Future<void> markStudentFirstContacted(StudentId studentId) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _client
        .from('students')
        .update({'first_contacted_at': now})
        .eq('id', studentId);

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.onboardingStatusChanged,
      title: 'Primo contatto registrato',
      description: 'Data/ora aggiornata in anagrafica.',
    );
  }

  @override
  Future<void> setStudentRegistrationFeeCents({
    required StudentId studentId,
    required int registrationFeeCents,
  }) async {
    if (registrationFeeCents < 0) {
      throw ArgumentError.value(
        registrationFeeCents,
        'registrationFeeCents',
        'must be >= 0',
      );
    }

    final fin = await _ensureFinancialRow(studentId);
    final newRemaining = (registrationFeeCents - fin.totalPaidCents).clamp(
      0,
      1 << 30,
    );

    await _client
        .from('student_financial_summaries')
        .update({
          'registration_fee_cents': registrationFeeCents,
          'remaining_balance_cents': newRemaining,
          'last_updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('student_id', studentId);

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.onboardingStatusChanged,
      title: 'Quota iscrizione aggiornata',
      description:
          '${(registrationFeeCents / 100).toStringAsFixed(2)} € attesi · '
          'residuo ${(newRemaining / 100).toStringAsFixed(2)} €',
    );
  }

  @override
  Future<void> activateStudentCourse(StudentId studentId) async {
    await _client
        .from('students')
        .update({
          'registration_status': StudentRegistrationStatus.active.name,
          'onboarding_status': studentOnboardingStatusDbValue(
            StudentOnboardingStatus.activeCourse,
          ),
        })
        .eq('id', studentId);

    await _insertActivity(
      studentId: studentId,
      type: BackofficeActivityType.onboardingStatusChanged,
      title: 'Percorso attivato',
      description: 'Iscrizione attiva · onboarding “in corso”.',
    );
  }
}
