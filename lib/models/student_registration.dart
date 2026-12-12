import '../domain/course_taxonomy.dart';
import 'student_session.dart';

/// Validazione campi registrazione pubblica (UI + repository, pre-Auth).
///
/// Nessuna migration: solo controlli applicativi sui campi già previsti.
abstract final class StudentRegistrationValidators {
  static final emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}$',
  );

  static final _e164Regex = RegExp(r'^\+[1-9][0-9]{7,14}$');
  static final _iso2Regex = RegExp(r'^[A-Z]{2}$');

  static String? firstName(String? raw) {
    final t = raw?.trim() ?? '';
    if (t.isEmpty) return 'Inserisci il nome.';
    return null;
  }

  static String? lastName(String? raw) {
    final t = raw?.trim() ?? '';
    if (t.isEmpty) return 'Inserisci il cognome.';
    return null;
  }

  static String? email(String? raw) {
    final t = raw?.trim() ?? '';
    if (t.isEmpty) return 'Inserisci l’email.';
    if (!emailRegex.hasMatch(t)) return 'Inserisci un’email valida.';
    return null;
  }

  static String? password(String? raw) {
    if (raw == null || raw.isEmpty) return 'Inserisci la password.';
    if (raw.trim().isEmpty) return 'Inserisci la password.';
    if (raw.length < 8) {
      return 'La password deve avere almeno 8 caratteri.';
    }
    return null;
  }

  static String? confirmPassword(String? raw, String password) {
    if (raw == null || raw.isEmpty) return 'Conferma la password.';
    if (raw != password) return 'Le password non coincidono.';
    return null;
  }

  static String? phoneE164(String? raw) {
    final t = raw?.trim() ?? '';
    if (t.isEmpty) return 'Inserisci il cellulare.';
    if (!_e164Regex.hasMatch(t)) return 'Inserisci un cellulare valido.';
    return null;
  }

  static String? phoneCountryIso2(String? raw) {
    final t = (raw ?? '').trim().toUpperCase();
    if (t.isEmpty) return 'Seleziona il prefisso internazionale.';
    if (!_iso2Regex.hasMatch(t)) return 'Prefisso paese non valido.';
    return null;
  }

  /// Errore aggregato per blocco repository (primo campo invalido).
  static String? validateRequest(StudentRegistrationRequest request) {
    return firstName(request.firstName) ??
        lastName(request.lastName) ??
        phoneE164(request.phone) ??
        phoneCountryIso2(request.phoneCountryIso2) ??
        email(request.email) ??
        password(request.password);
  }
}

/// Dati inviati dal form di registrazione (prima della persistenza).
class StudentRegistrationRequest {
  const StudentRegistrationRequest({
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.phoneCountryIso2,
    required this.email,
    required this.password,
    required this.enrolledCoursePath,
  });

  final String firstName;
  final String lastName;

  /// Telefono già normalizzato E.164.
  final String phone;

  /// ISO 3166-1 alpha-2 maiuscolo.
  final String phoneCountryIso2;
  final String email;
  final String password;
  final EnrollmentCoursePath enrolledCoursePath;
}

/// Segnale GoTrue anti-enumerazione: signup su email già confermata.
///
/// Con conferma email attiva, Auth risponde 200 + `session == null` +
/// `identities` vuote **senza** inviare una nuova email di registrazione.
bool isObfuscatedExistingAuthSignup({
  required bool hasSession,
  required Iterable<Object?>? identities,
}) {
  if (hasSession) return false;
  if (identities == null) return true;
  return identities.isEmpty;
}

/// Esito registrazione — usato dal repository mock e futuro Supabase.
class StudentRegistrationResult {
  const StudentRegistrationResult._({
    required this.success,
    this.errorMessage,
    this.session,
    this.pendingEmailConfirmation = false,
    this.accountAccessGuidance = false,
    this.discloseExistingAccount = false,
    this.pendingEmail,
  });

  final bool success;
  final String? errorMessage;
  final StudentSession? session;

  /// Account **nuovo** creato: serve conferma email (nessuna sessione). Non è un errore.
  final bool pendingEmailConfirmation;

  /// Signup obfuscato / email già in Auth: non è una nuova registrazione.
  /// UX: accesso + recovery; nessun invio email dichiarato.
  final bool accountAccessGuidance;

  /// Se `accountAccessGuidance`: comunica «email già registrata» in sicurezza.
  /// `false` = copy anti-enumerazione (path pubblico non verificato).
  final bool discloseExistingAccount;
  final String? pendingEmail;

  factory StudentRegistrationResult.ok(StudentSession session) =>
      StudentRegistrationResult._(success: true, session: session);

  factory StudentRegistrationResult.pendingEmailConfirmation(String email) =>
      StudentRegistrationResult._(
        success: true,
        pendingEmailConfirmation: true,
        pendingEmail: email.trim().toLowerCase(),
      );

  factory StudentRegistrationResult.accountAccessGuidance(
    String email, {
    bool discloseExistingAccount = true,
  }) =>
      StudentRegistrationResult._(
        success: false,
        accountAccessGuidance: true,
        discloseExistingAccount: discloseExistingAccount,
        pendingEmail: email.trim().toLowerCase(),
      );

  factory StudentRegistrationResult.error(String message) =>
      StudentRegistrationResult._(success: false, errorMessage: message);
}

/// Esito login — allineato a [StudentRegistrationResult] (sessione oppure errore).
///
/// Login riuscito può avere [session] null se l’account è solo staff (nessuna riga `students`).
class StudentLoginResult {
  const StudentLoginResult._({
    required this.success,
    this.errorMessage,
    this.session,
  });

  final bool success;
  final String? errorMessage;
  final StudentSession? session;

  /// Profilo allievo caricato (tabella `students`). `false` per account solo staff.
  bool get hasStudentProfile => session != null;

  /// Accesso riuscito; [session] può essere null per utenti solo staff.
  factory StudentLoginResult.ok([StudentSession? session]) =>
      StudentLoginResult._(success: true, session: session);

  factory StudentLoginResult.error(String message) =>
      StudentLoginResult._(success: false, errorMessage: message);
}
