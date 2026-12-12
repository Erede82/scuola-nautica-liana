import 'package:postgrest/postgrest.dart';

import '../../domain/anagrafica/student_email_write_error.dart';
import '../../domain/anagrafica/student_fiscal_code_write_error.dart';

export '../../domain/anagrafica/student_email_write_error.dart';
export '../../domain/anagrafica/student_fiscal_code_write_error.dart';

/// `true` se [error] è un duplicate CF normalizzato (23505 + index P1B).
bool isDuplicateStudentFiscalCodeError(Object error) {
  if (error is StateError &&
      error.message == StudentFiscalCodeWriteError.userMessage) {
    return true;
  }
  if (error is PostgrestException) {
    return StudentFiscalCodeWriteError.matchesViolation(
      code: error.code,
      message: error.message,
      details: error.details,
    );
  }
  // Fallback: stringa/toString con code + index (test / wrap generici).
  final blob = error.toString();
  if (!blob.contains('23505')) return false;
  return blob.toLowerCase().contains(
    StudentFiscalCodeWriteError.normalizedUniqueIndexName.toLowerCase(),
  );
}

bool isDuplicateStudentEmailError(Object error) {
  if (error is StateError &&
      error.message == StudentEmailWriteError.userMessage) {
    return true;
  }
  if (error is PostgrestException) {
    return StudentEmailWriteError.matchesViolation(
      code: error.code,
      message: error.message,
      details: error.details,
    );
  }
  final blob = error.toString();
  if (!blob.contains('23505')) return false;
  return blob.toLowerCase().contains(
    StudentEmailWriteError.uniqueIndexName.toLowerCase(),
  );
}

/// Messaggio friendly frozen se duplicate CF/email; altrimenti `null`.
String? friendlyStudentWriteError(Object error) {
  if (isDuplicateStudentFiscalCodeError(error)) {
    return StudentFiscalCodeWriteError.userMessage;
  }
  if (isDuplicateStudentEmailError(error)) {
    return StudentEmailWriteError.userMessage;
  }
  return friendlyStudentsSchemaMismatchError(error);
}

/// Schema students non allineato (es. staging senza colonne anagrafiche di produzione).
String? friendlyStudentsSchemaMismatchError(Object error) {
  final blob = error.toString().toLowerCase();
  final looksLikeMissingColumn = blob.contains('schema cache') ||
      (blob.contains('could not find the') && blob.contains('column'));
  if (!looksLikeMissingColumn) return null;
  if (!(blob.contains('students') ||
      blob.contains('birth_place') ||
      blob.contains('gender') ||
      blob.contains("'city'") ||
      blob.contains('province') ||
      blob.contains("'cap'") ||
      blob.contains("'notes'"))) {
    return null;
  }
  return 'Impossibile salvare l’anagrafica: il database di collaudo non ha ancora '
      'tutte le colonne previste (es. luogo di nascita). '
      'I dati digitati sono conservati: riprova dopo l’allineamento schema oppure '
      'contatta il supporto tecnico.';
}
