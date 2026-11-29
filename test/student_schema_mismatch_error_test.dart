import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/repositories/backoffice/student_fiscal_code_write_error.dart';

void main() {
  test('schema cache birth_place → messaggio dialog comprensibile', () {
    const raw =
        "PostgrestException(message: Could not find the 'birth_place' column of 'students' in the schema cache, code: PGRST204)";
    final msg = friendlyStudentWriteError(StateError(raw));
    expect(msg, isNotNull);
    expect(msg!.toLowerCase(), contains('anagrafica'));
    expect(msg.toLowerCase(), isNot(contains('schema cache')));
    expect(msg.toLowerCase(), isNot(contains('pgrst')));
  });

  test('errore non correlato → null', () {
    expect(
      friendlyStudentsSchemaMismatchError(StateError('network timeout')),
      isNull,
    );
  });
}
