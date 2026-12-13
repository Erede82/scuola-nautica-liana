import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../data/supabase/dto/backoffice_rows.dart';
import '../data/supabase/mappers/backoffice_row_mappers.dart';
import '../domain/anagrafica/student_email_write_error.dart';
import '../domain/course_taxonomy.dart';
import '../domain/enrollment_content_mapping.dart';
import '../models/student_registration.dart';
import '../models/student_session.dart';
import '../services/auth_flow_state.dart';
import '../services/demo_student_enrollment.dart';
import '../services/staff_access_service.dart';
import '../services/student_study_access_sync.dart';
import 'student_auth_repository.dart';

/// Implementazione Supabase Auth + tabella `students` + RPC `register_student_app_e164`.
///
/// Richiede [SupabaseConfig.initialize] e migrazione telefono E.164.
class StudentAuthRepositorySupabase implements StudentAuthRepository {
  StudentAuthRepositorySupabase._();

  static final StudentAuthRepositorySupabase instance =
      StudentAuthRepositorySupabase._();

  SupabaseClient get _client {
    if (!SupabaseConfig.isConfigured) {
      throw StateError('Supabase non inizializzato.');
    }
    return Supabase.instance.client;
  }

  @override
  Future<StudentRegistrationResult> register(
    StudentRegistrationRequest request,
  ) async {
    final validationError =
        StudentRegistrationValidators.validateRequest(request);
    if (validationError != null) {
      return StudentRegistrationResult.error(validationError);
    }

    final email = request.email.trim().toLowerCase();

    // Evita che AppAuthGate forzi il logout nella finestra tra signUp e
    // l'idratazione della riga students (race → ritorno alla Welcome).
    registrationInProgress.value = true;

    try {
      _regLog('1 signUp start', 'email=$email');
      final authRes = await _client.auth.signUp(
        email: email,
        password: request.password,
        emailRedirectTo: SupabaseConfig.passwordSetupRedirectUrl,
        data: <String, dynamic>{
          'liana_pending_register': true,
          'first_name': request.firstName.trim(),
          'last_name': request.lastName.trim(),
          'phone_e164': request.phone.trim(),
          'phone_country_iso2': request.phoneCountryIso2.trim().toUpperCase(),
          'enrolled_course_path': EnrollmentCoursePathStorage.toStorage(
            request.enrolledCoursePath,
          ),
          'enrolled_license_category':
              EnrollmentContentMapping.primaryLicenseCategory(
                request.enrolledCoursePath,
              ).name,
        },
      );

      if (authRes.user == null) {
        _regLog('1 signUp abort', 'user=null');
        return StudentRegistrationResult.error(
          'Registrazione non riuscita. Riprova tra poco.',
        );
      }

      final identities = authRes.user!.identities;
      final hasSession = authRes.session != null;
      _regLog(
        '1 signUp ok',
        'userId=${authRes.user!.id} session=$hasSession '
        'identities=${identities?.length ?? 'null'}',
      );

      if (!hasSession) {
        await _safeSignOut();
        // GoTrue anti-enum: email già confermata → identities vuote, nessuna
        // nuova email di registrazione. Non aprire «Controlla la posta».
        if (isObfuscatedExistingAuthSignup(
          hasSession: false,
          identities: identities,
        )) {
          _regLog(
            '2 obfuscated existing',
            'identities empty — guidance accesso/recovery',
          );
          return StudentRegistrationResult.accountAccessGuidance(email);
        }
        _regLog('2 session null', 'conferma email richiesta — signOut locale');
        // Account nuovo (o non confermato con resend reale): check-email OK.
        return StudentRegistrationResult.pendingEmailConfirmation(email);
      }

      try {
        _regLog('3 rpc register_student_app_e164 start');
        await _client.rpc(
          'register_student_app_e164',
          params: {
            'p_first_name': request.firstName.trim(),
            'p_last_name': request.lastName.trim(),
            'p_phone_e164': request.phone.trim(),
            'p_phone_country_iso2': request.phoneCountryIso2
                .trim()
                .toUpperCase(),
            'p_email': email,
            'p_enrolled_course_path': EnrollmentCoursePathStorage.toStorage(
              request.enrolledCoursePath,
            ),
            'p_enrolled_license_category':
                EnrollmentContentMapping.primaryLicenseCategory(
                  request.enrolledCoursePath,
                ).name,
          },
        );
        _regLog('3 rpc register_student_app_e164 ok');
      } catch (e, st) {
        _regLog('3 rpc FAILED', '$e\n$st');
        await _safeSignOut();
        return StudentRegistrationResult.error(_mapRegisterRpcError(e));
      }

      StudentSession? session;
      try {
        _regLog('4 hydrate students start');
        session = await _hydrateFromCurrentAuth();
        _regLog(
          '4 hydrate end',
          session != null ? 'studentId=${session.studentId}' : 'session=null',
        );
      } on PostgrestException catch (e, st) {
        _regLog(
          '4 hydrate PostgrestException',
          'code=${e.code} message=${e.message}\n$st',
        );
        await _safeSignOut();
        return StudentRegistrationResult.error(_mapHydrateOrReadError(e));
      } catch (e, st) {
        _regLog('4 hydrate FAILED', '$e\n$st');
        await _safeSignOut();
        return StudentRegistrationResult.error(
          _mapUnexpectedAfterAuthUserCreated(e),
        );
      }

      if (session == null) {
        _regLog(
          '5 profilo assente',
          'nessuna riga students per auth.uid (RLS vuoto o RPC non eseguito)',
        );
        await _safeSignOut();
        return StudentRegistrationResult.error(
          'Profilo allievo non creato o non visibile. '
          'L’account potrebbe essere stato creato senza completare l’iscrizione: '
          'contatta la segreteria o riprova ad accedere.',
        );
      }

      try {
        _regLog('6 apply + sync + staff refresh start');
        applyStudentSession(session);
        await syncStudyAccessFromSupabaseForStudent(session.studentId);
        await refreshStaffAccess();
        _regLog('6 completata');
      } catch (e, st) {
        _regLog('6 post-idratazione FAILED', '$e\n$st');
        await _safeSignOut();
        return StudentRegistrationResult.error(
          _mapUnexpectedAfterAuthUserCreated(e),
        );
      }

      return StudentRegistrationResult.ok(session);
    } on AuthException catch (e, st) {
      _regLog('AuthException', '${e.message} (code=${e.statusCode})\n$st');
      if (_isAlreadyRegisteredAuthError(e)) {
        return StudentRegistrationResult.accountAccessGuidance(email);
      }
      return StudentRegistrationResult.error(_mapAuthError(e));
    } catch (e, st) {
      _regLog('register FATAL (fuori dai passi noti)', '$e\n$st');
      await _safeSignOut();
      return StudentRegistrationResult.error(
        _mapUnexpectedRegistrationOuter(e),
      );
    } finally {
      registrationInProgress.value = false;
    }
  }

  bool _isAlreadyRegisteredAuthError(AuthException e) {
    final msg = e.message.toLowerCase();
    return msg.contains('user already registered') ||
        msg.contains('already registered') ||
        msg.contains('email_exists') ||
        msg.contains('user_already_exists');
  }

  @override
  Future<StudentLoginResult> signIn({
    required String email,
    required String password,
  }) async {
    final e = email.trim().toLowerCase();
    try {
      await _client.auth.signInWithPassword(email: e, password: password);
    } on AuthException catch (err) {
      debugPrint(
        '[AUTH signInWithPassword] status=${err.statusCode} message=${err.message}',
      );
      return StudentLoginResult.error(_mapAuthError(err));
    } catch (e, st) {
      _logSignIn('signInWithPassword eccezione non-Auth', '$e\n$st');
      if (_looksLikeNetworkError(e)) {
        return StudentLoginResult.error(_loginNetworkErrorMessage());
      }
      return StudentLoginResult.error(
        'Accesso non riuscito. Riprova tra poco o contatta la segreteria.',
      );
    }

    StudentSession? studentSession;
    Object? hydrateFailure;
    try {
      studentSession = await _hydrateFromCurrentAuth();
    } catch (e, st) {
      hydrateFailure = e;
      if (e is PostgrestException) {
        _logPostgrestException('[AUTH signIn] hydrate catch', e, st);
      } else {
        _logSignIn('hydrate ERRORE', 'runtimeType=${e.runtimeType} | $e\n$st');
      }
      studentSession = null;
    }

    if (studentSession == null) {
      studentSession = await _tryCompletePendingRegisterFromMetadata();
    }

    if (studentSession != null) {
      applyStudentSession(studentSession);
      await syncStudyAccessFromSupabaseForStudent(studentSession.studentId);
    } else {
      clearStudentSession();
    }

    await refreshStaffAccess();

    final snap = staffAccessNotifier.value;
    if (studentSession == null && snap.staffRole == null) {
      await _safeSignOut();
      final msg = _loginDeniedNoStudentNoStaffMessage(hydrateFailure);
      _logSignIn('accesso negato', msg);
      return StudentLoginResult.error(msg);
    }

    return StudentLoginResult.ok(studentSession);
  }

  @override
  Future<void> restoreSessionIfAvailable() async {
    if (!SupabaseConfig.isConfigured) {
      return;
    }
    try {
      final user = _client.auth.currentUser;
      if (user == null) {
        clearStudentSession();
        return;
      }
      var session = await _hydrateFromCurrentAuth();
      session ??= await _tryCompletePendingRegisterFromMetadata();
      if (session != null) {
        applyStudentSession(session);
        await syncStudyAccessFromSupabaseForStudent(session.studentId);
      } else {
        // Nessuna riga students: profilo assente (non è un glitch di rete).
        clearStudentSession();
      }
    } catch (e, st) {
      // Standby/PWA/rete: non distruggere un profilo già valido né forzare
      // un percorso di logout nel gate (JWT presente + studentSession null).
      debugPrint('[AUTH session] restoreSessionIfAvailable FAILED: $e\n$st');
    }
  }

  @override
  Future<void> signOut() async {
    await _safeSignOut();
    clearStudentSession();
    await refreshStaffAccess();
  }

  @override
  Future<void> signInWithGoogle() async {
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: SupabaseConfig.oauthRedirectUrl,
    );
  }

  @override
  Future<String?> requestPasswordReset({required String email}) async {
    final e = email.trim().toLowerCase();
    if (e.isEmpty) {
      return 'Inserisci l’email.';
    }
    try {
      await _client.auth.resetPasswordForEmail(
        e,
        redirectTo: SupabaseConfig.passwordSetupRedirectUrl,
      );
      // Risposta neutra anche se l’indirizzo non esiste (anti-enumerazione).
      return null;
    } on AuthException catch (err) {
      return _mapPasswordResetError(err);
    } catch (_) {
      return 'Impossibile inviare l’email. Verifica la rete e riprova.';
    }
  }

  @override
  Future<String?> resendSignupConfirmation({required String email}) async {
    final e = email.trim().toLowerCase();
    if (e.isEmpty) {
      return 'Inserisci l’email.';
    }
    try {
      await _client.auth.resend(
        type: OtpType.signup,
        email: e,
        emailRedirectTo: SupabaseConfig.passwordSetupRedirectUrl,
      );
      // Accettato dal server Auth/SMTP — non implica consegna inbox.
      return null;
    } on AuthException catch (err) {
      return _mapPasswordResetError(err);
    } catch (_) {
      return 'Impossibile reinviare l’email. Verifica la rete e riprova.';
    }
  }

  @override
  Future<String?> updatePassword({required String newPassword}) async {
    if (newPassword.length < 8) {
      return 'Usa almeno 8 caratteri.';
    }
    if (_client.auth.currentSession == null) {
      return 'Link non valido o scaduto. Richiedi un nuovo recupero password.';
    }
    if (!passwordRecoveryInProgress.value) {
      return 'Sessione di recupero non valida. Apri di nuovo il link dall’email.';
    }
    try {
      try {
        await _client.rpc('confirm_own_app_password_set');
      } catch (e, st) {
        debugPrint('confirm_own_app_password_set(pre): $e\n$st');
      }
      await _client.auth.updateUser(UserAttributes(password: newPassword));
      try {
        await _client.rpc('reconcile_app_password_verification');
      } catch (e, st) {
        debugPrint('reconcile_app_password_verification: $e\n$st');
        try {
          await _client.rpc('confirm_own_app_password_set');
        } catch (e2, st2) {
          debugPrint('confirm_own_app_password_set(post): $e2\n$st2');
        }
      }
      return null;
    } on AuthException catch (err) {
      return _mapAuthError(err);
    } catch (_) {
      return 'Impossibile aggiornare la password. Ripeti dal link email.';
    }
  }

  Future<void> _safeSignOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {}
  }

  /// Log diagnostico completo per errori PostgREST (es. 500 sul `select` students).
  void _logPostgrestException(
    String prefix,
    PostgrestException e,
    StackTrace st,
  ) {
    debugPrint(
      '$prefix | PostgrestException '
      'code=${e.code} message=${e.message} details=${e.details} hint=${e.hint}',
    );
    debugPrint('$prefix | stackTrace: $st');
  }

  /// Completa `register_student_app_e164` dopo conferma email (metadata signUp).
  Future<StudentSession?> _tryCompletePendingRegisterFromMetadata() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final meta = user.userMetadata ?? const <String, dynamic>{};
    if (meta['liana_pending_register'] != true) return null;
    final first = (meta['first_name']?.toString() ?? '').trim();
    final last = (meta['last_name']?.toString() ?? '').trim();
    final phone = (meta['phone_e164']?.toString() ?? '').trim();
    final iso2 = (meta['phone_country_iso2']?.toString() ?? '').trim().toUpperCase();
    final path = (meta['enrolled_course_path']?.toString() ?? '').trim();
    final lic = (meta['enrolled_license_category']?.toString() ?? '').trim();
    final email = (user.email ?? '').trim().toLowerCase();
    if (first.isEmpty ||
        last.isEmpty ||
        phone.isEmpty ||
        iso2.isEmpty ||
        path.isEmpty ||
        lic.isEmpty ||
        email.isEmpty) {
      return null;
    }
    try {
      _logSignIn('pending_register rpc start');
      await _client.rpc(
        'register_student_app_e164',
        params: {
          'p_first_name': first,
          'p_last_name': last,
          'p_phone_e164': phone,
          'p_phone_country_iso2': iso2,
          'p_email': email,
          'p_enrolled_course_path': path,
          'p_enrolled_license_category': lic,
        },
      );
      try {
        await _client.auth.updateUser(
          UserAttributes(
            data: <String, dynamic>{'liana_pending_register': false},
          ),
        );
      } catch (e, st) {
        debugPrint('clear liana_pending_register: $e\n$st');
      }
      return await _hydrateFromCurrentAuth();
    } catch (e, st) {
      _logSignIn('pending_register FAILED', '$e\n$st');
      return null;
    }
  }

  Future<StudentSession?> _hydrateFromCurrentAuth() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return null;
    }

    Map<String, dynamic>? row;
    try {
      row = await _client
          .from('students')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();
    } on PostgrestException catch (e, st) {
      _logPostgrestException('[AUTH hydrate] query students fallita', e, st);
      rethrow;
    }

    if (row == null) {
      return null;
    }

    try {
      final profile = mapStudentRowToProfile(
        StudentRow.fromJson(Map<String, dynamic>.from(row)),
      );
      final session = StudentSession.fromProfile(profile);
      return session;
    } catch (e, st) {
      debugPrint(
        '[AUTH hydrate] ERRORE map/fromJson | runtimeType=${e.runtimeType} | '
        '$e\n$st',
      );
      rethrow;
    }
  }

  /// Errori invio recovery: non riusare messaggi di login (evita falsi "credenziali").
  String _mapPasswordResetError(AuthException e) {
    final msg = e.message.toLowerCase();
    final code = (e.statusCode ?? '').toString();
    if (code == '429' ||
        msg.contains('over_email_send_rate_limit') ||
        msg.contains('only request this after') ||
        msg.contains('for security purposes')) {
      return 'Troppe richieste email. Attendi circa un minuto e riprova.';
    }
    if (code.startsWith('5') ||
        msg.contains('smtp') ||
        (msg.contains('mail') && msg.contains('send'))) {
      return 'Provider email non disponibile. Riprova più tardi.';
    }
    return 'Impossibile inviare l’email adesso. Riprova tra poco.';
  }

  String _mapAuthError(AuthException e) {
    final msg = e.message.toLowerCase();
    final code = e.statusCode;
    if (msg.contains('invalid login') ||
        msg.contains('invalid_credentials') ||
        msg.contains('invalid credential') ||
        code == 'invalid_credentials' ||
        msg.contains('wrong password') ||
        msg.contains('email or password')) {
      return 'Email o password non corrette';
    }
    if (msg.contains('email not confirmed') ||
        msg.contains('email_not_confirmed')) {
      return _loginEmailNotConfirmedMessage();
    }
    if (msg.contains('user already registered') ||
        msg.contains('already registered')) {
      // Anti-enumerazione: non conferma esistenza; invita ad accedere/recovery.
      return 'Se hai già un account, accedi oppure usa il recupero password. '
          'Altrimenti riprova tra poco.';
    }
    if (msg.contains('jwt') || msg.contains('token')) {
      return 'Errore auth Supabase: ${e.message}';
    }
    return 'Email o password non corrette';
  }

  String _mapRegisterRpcError(Object e) {
    if (e is PostgrestException) {
      final m = e.message.toLowerCase();
      final code = e.code;
      if (code == 'PGRST202' ||
          (m.contains('could not find') &&
              m.contains('register_student_app')) ||
          m.contains('schema cache')) {
        return 'Registrazione non disponibile sul server. Contatta la segreteria.';
      }
      if (m.contains('student_already_registered')) {
        return 'Profilo già registrato per questo account.';
      }
      if (StudentEmailWriteError.matchesViolation(
        code: code,
        message: e.message,
        details: e.details,
      )) {
        return StudentEmailWriteError.publicUserMessage;
      }
      if (m.contains('invalid_name')) {
        return 'Nome e cognome sono obbligatori.';
      }
      if (m.contains('email_mismatch') || m.contains('invalid_email')) {
        return 'Email non valida o non corrispondente all’account.';
      }
      if (m.contains('invalid_phone_e164_required') ||
          m.contains('phone_country_mismatch') ||
          m.contains('invalid_phone_country_iso2') ||
          m.contains('invalid_phone')) {
        return 'Cellulare non valido. Usa il formato internazionale con prefisso.';
      }
      if (m.contains('invalid_enrolled')) {
        return 'Percorso di iscrizione non valido.';
      }
      if (m.contains('not_authenticated')) {
        return 'Sessione scaduta. Riprova dalla registrazione.';
      }
    }
    final raw = e.toString().toLowerCase();
    if (raw.contains('pgrst202') ||
        raw.contains('register_student_app') &&
            raw.contains('could not find')) {
      return 'Registrazione non disponibile sul server. Contatta la segreteria.';
    }
    return 'Registrazione non completata. Contatta la segreteria.';
  }

  void _regLog(String step, [String? detail]) {
    debugPrint('[REG] $step${detail != null ? ' | $detail' : ''}');
  }

  void _logSignIn(String step, [String? detail]) {
    debugPrint('[AUTH signIn] $step${detail != null ? ' | $detail' : ''}');
  }

  /// Lettura `students` dopo RPC: permessi RLS, colonna mancante, ecc.
  String _mapHydrateOrReadError(PostgrestException e) {
    final m = e.message.toLowerCase();
    final code = e.code ?? '';
    if (code == 'PGRST301' ||
        m.contains('permission denied') ||
        m.contains('rls') ||
        m.contains('row-level security')) {
      return _loginStudentsRlsOrPermissionMessage();
    }
    if (_looksLikeNetworkError(e)) {
      return _loginNetworkErrorMessage();
    }
    return 'Errore nel caricamento del profilo (${e.code ?? '?'}). Contatta la segreteria.';
  }

  String _mapUnexpectedAfterAuthUserCreated(Object e) {
    if (_looksLikeNetworkError(e)) {
      return 'Connessione non disponibile durante la registrazione. '
          'Se l’account è stato creato, prova ad accedere oppure contatta la segreteria.';
    }
    return 'Registrazione interrotta: ${e.runtimeType}. '
        'Se l’account risulta già creato, accedi oppure contatta la segreteria.';
  }

  String _mapUnexpectedRegistrationOuter(Object e) {
    if (e is AuthException) {
      return _mapAuthError(e);
    }
    if (_looksLikeNetworkError(e)) {
      return 'Connessione non disponibile. Verifica la rete e riprova.';
    }
    return 'Errore imprevisto (${e.runtimeType}). Riprova o contatta la segreteria.';
  }

  bool _looksLikeNetworkError(Object e) {
    final s = e.toString().toLowerCase();
    return s.contains('socketexception') ||
        s.contains('failed host lookup') ||
        s.contains('connection refused') ||
        s.contains('connection reset') ||
        s.contains('network is unreachable') ||
        s.contains('timed out') ||
        s.contains('timeout') ||
        s.contains('handshake exception') ||
        s.contains('clientexception');
  }

  /// Login: nessuna riga student e nessun ruolo staff (ruolo `student` in DB → null in app).
  String _loginDeniedNoStudentNoStaffMessage(Object? hydrateFailure) {
    if (hydrateFailure != null) {
      if (hydrateFailure is PostgrestException) {
        return _mapHydrateOrReadError(hydrateFailure);
      }
      if (_looksLikeNetworkError(hydrateFailure)) {
        return _loginNetworkErrorMessage();
      }
      return 'Impossibile elaborare il profilo allievo. Contatta la segreteria.';
    }
    return _loginNoStudentRowMessage();
  }

  // --- Messaggi login: un testo per scenario (vedi audit UX) ---

  String _loginEmailNotConfirmedMessage() =>
      'L’email non è ancora confermata. Controlla la posta (anche spam), '
      'apri il link di conferma e riprova ad accedere.';

  String _loginNoStudentRowMessage() =>
      'Nessun profilo allievo associato a questo account. '
      'Contatta la segreteria se pensi che sia un errore.';

  String _loginStudentsRlsOrPermissionMessage() =>
      'Il profilo allievo non è leggibile per permessi sul database (es. regole RLS). '
      'Contatta la segreteria.';

  String _loginNetworkErrorMessage() =>
      'Connessione non disponibile o instabile. Verifica la rete e riprova.';
}
