import '../../models/license_models.dart';
import '../course_taxonomy.dart';
import '../enrollment_content_mapping.dart';
import 'address.dart';
import 'backoffice_enums.dart';
import 'ids.dart';

/// Anagrafica allievo — tabella centrale `students` (o `profiles`) nel backend.
///
/// **App studente:** subset in sola lettura (nome, corso, stato) sincronizzato dopo login.
/// **Backoffice:** CRUD completo; collegamento a `auth.users` tramite [linkedAuthUserId]
/// (colonna DB tipica: `public.students.user_id`).
///
/// [enrolledCoursePath] è il **percorso di iscrizione** (segreteria). I moduli contenuto
/// app si derivano con [EnrollmentContentMapping] (`lib/domain/enrollment_content_mapping.dart`).
class StudentProfile {
  const StudentProfile({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.phone,
    this.phoneCountryIso2,
    this.email,
    this.birthDate,

    /// Codice fiscale o identificativo fiscale nazionale.
    this.taxCode,

    /// Comune/stato di nascita (`students.birth_place` in produzione).
    this.birthPlace,

    /// Genere anagrafico (`students.gender`), es. «Maschio» / «Femmina».
    this.gender,
    this.address,
    required this.enrolledCoursePath,
    required this.registrationStatus,
    this.onboardingStatus = StudentOnboardingStatus.activeCourse,
    this.firstContactedAt,
    this.onboardingNotes,
    this.linkedAuthUserId,
    this.internalNotes,

    /// Data effettiva di iscrizione gestionale (`students.enrollment_date`).
    /// Non confondere con [createdAt] (timestamp tecnico software).
    this.enrollmentDate,
    this.createdAt,
    this.updatedAt,
    this.practiceDossierType,
    this.isTestAccount = false,
  });

  final StudentId id;
  final String firstName;
  final String lastName;

  /// Telefono canonico (preferibilmente E.164). Nullable se assente.
  final String? phone;

  /// ISO 3166-1 alpha-2 del paese telefono. Nullable per dati storici.
  final String? phoneCountryIso2;
  final String? email;

  /// Solo data (timezone locale scuola); in DB tipicamente `DATE`.
  final DateTime? birthDate;
  final String? taxCode;
  final String? birthPlace;
  final String? gender;
  final PostalAddress? address;

  /// Percorso corso scelto in iscrizione (Entro 12 miglia, D1, misto vela, …).
  final EnrollmentCoursePath enrolledCoursePath;

  final StudentRegistrationStatus registrationStatus;

  /// Flusso operativo segreteria (nuovi iscritti, contatti, documenti, …).
  final StudentOnboardingStatus onboardingStatus;

  /// Prima registrazione contatto da parte dello staff.
  final DateTime? firstContactedAt;

  /// Note rapide onboarding (non sostituisce le note interne strutturate).
  final String? onboardingNotes;

  /// FK verso identity provider (Supabase Auth UUID).
  final String? linkedAuthUserId;

  /// Note interne visibili solo allo staff (non mostrate nell’app allievo).
  final String? internalNotes;

  /// Data effettiva iscrizione (solo giorno). Null se non ancora colonna/valore.
  final DateTime? enrollmentDate;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Data da mostrare come «Data iscrizione» in Scheda 360.
  ///
  /// Priorità:
  /// 1. [enrollmentDate] (fonte canónica post-migrazione);
  /// 2. fallback esplicito alla sola [practiceRegistrationDate] della pratica
  ///    corrente in visualizzazione (storici pre-colonna; non mescola altre pratiche);
  /// 3. mai [createdAt].
  DateTime? effectiveEnrollmentDate({DateTime? practiceRegistrationDate}) {
    if (enrollmentDate != null) return enrollmentDate;
    return practiceRegistrationDate;
  }

  /// Tipo fascicolo registro (`new_license` | `renewal` | `duplicate`), se presente.
  /// Usato in elenco allievi per distinguere rinnovo/duplicato dal percorso.
  final String? practiceDossierType;

  /// Account di collaudo/test. Non autorizza cancellazioni automatiche.
  final bool isTestAccount;

  /// Compatibilità: categoria catalogo “principale” per schermate che usano ancora
  /// una sola [LicenseCategoryId] (primo modulo del percorso: motore entro 12, D1, …).
  LicenseCategoryId get enrolledLicenseCategory =>
      EnrollmentContentMapping.primaryLicenseCategory(enrolledCoursePath);

  String get displayName => '$firstName $lastName'.trim();

  StudentProfile copyWith({
    String? practiceDossierType,
    String? phone,
    String? phoneCountryIso2,
    bool clearPhoneCountryIso2 = false,
    String? firstName,
    String? lastName,
    String? email,
    bool clearEmail = false,
    DateTime? birthDate,
    String? taxCode,
    String? birthPlace,
    String? gender,
    PostalAddress? address,
    String? linkedAuthUserId,
    bool clearLinkedAuthUserId = false,
    bool? isTestAccount,
    DateTime? enrollmentDate,
  }) {
    return StudentProfile(
      id: id,
      firstName: firstName ?? this.firstName,
      lastName: lastName ?? this.lastName,
      phone: phone ?? this.phone,
      phoneCountryIso2: clearPhoneCountryIso2
          ? null
          : (phoneCountryIso2 ?? this.phoneCountryIso2),
      email: clearEmail ? null : (email ?? this.email),
      birthDate: birthDate ?? this.birthDate,
      taxCode: taxCode ?? this.taxCode,
      birthPlace: birthPlace ?? this.birthPlace,
      gender: gender ?? this.gender,
      address: address ?? this.address,
      enrolledCoursePath: enrolledCoursePath,
      registrationStatus: registrationStatus,
      onboardingStatus: onboardingStatus,
      firstContactedAt: firstContactedAt,
      onboardingNotes: onboardingNotes,
      linkedAuthUserId: clearLinkedAuthUserId
          ? null
          : (linkedAuthUserId ?? this.linkedAuthUserId),
      internalNotes: internalNotes,
      enrollmentDate: enrollmentDate ?? this.enrollmentDate,
      createdAt: createdAt,
      updatedAt: updatedAt,
      practiceDossierType: practiceDossierType ?? this.practiceDossierType,
      isTestAccount: isTestAccount ?? this.isTestAccount,
    );
  }
}
