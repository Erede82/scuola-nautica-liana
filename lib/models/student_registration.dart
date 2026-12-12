import '../domain/course_taxonomy.dart';
import 'student_session.dart';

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
