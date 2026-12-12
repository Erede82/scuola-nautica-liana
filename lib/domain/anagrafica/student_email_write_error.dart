/// Mapping errori write anagrafica — email duplicata (K.12B.13).
///
/// DB authority: index `students_email_lower_uq` (`lower(btrim(email))`).
abstract final class StudentEmailWriteError {
  StudentEmailWriteError._();

  static const String userMessage =
      'Esiste già un allievo con questa email. Apri l’anagrafica esistente.';

  static const String publicUserMessage =
      'Questa email risulta già registrata. Accedi oppure usa il recupero password.';

  static const String uniqueIndexName = 'students_email_lower_uq';

  static bool matchesViolation({
    required String? code,
    required String message,
    Object? details,
  }) {
    if (code != '23505') return false;
    final hay = '$message\n${details ?? ''}'.toLowerCase();
    return hay.contains(uniqueIndexName.toLowerCase()) ||
        (hay.contains('students') &&
            hay.contains('email') &&
            hay.contains('unique'));
  }
}
