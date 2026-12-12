import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/models/student_registration.dart';
import 'package:scuola_nautica_liana/pages/student_registration_page.dart';
import 'package:scuola_nautica_liana/repositories/student_auth_repository_mock.dart';
import 'package:scuola_nautica_liana/widgets/international_phone_field.dart';

void main() {
  group('StudentRegistrationValidators', () {
    test('campi vuoti / spazi / formati', () {
      expect(StudentRegistrationValidators.firstName(''), isNotNull);
      expect(StudentRegistrationValidators.firstName('   '), isNotNull);
      expect(StudentRegistrationValidators.firstName('Anna'), isNull);

      expect(StudentRegistrationValidators.lastName(''), isNotNull);
      expect(StudentRegistrationValidators.email(''), isNotNull);
      expect(StudentRegistrationValidators.email('  '), isNotNull);
      expect(StudentRegistrationValidators.email('x@'), isNotNull);
      expect(StudentRegistrationValidators.email('ok@example.com'), isNull);

      expect(StudentRegistrationValidators.password(''), isNotNull);
      expect(StudentRegistrationValidators.password('       '), isNotNull);
      expect(StudentRegistrationValidators.password('short'), isNotNull);
      expect(StudentRegistrationValidators.password('SecurePass1'), isNull);

      expect(
        StudentRegistrationValidators.confirmPassword('', 'SecurePass1'),
        isNotNull,
      );
      expect(
        StudentRegistrationValidators.confirmPassword('x', 'SecurePass1'),
        isNotNull,
      );
      expect(
        StudentRegistrationValidators.confirmPassword(
          'SecurePass1',
          'SecurePass1',
        ),
        isNull,
      );

      expect(StudentRegistrationValidators.phoneE164(''), isNotNull);
      expect(StudentRegistrationValidators.phoneE164('333'), isNotNull);
      expect(
        StudentRegistrationValidators.phoneE164('+393331234567'),
        isNull,
      );
      expect(StudentRegistrationValidators.phoneCountryIso2(''), isNotNull);
      expect(StudentRegistrationValidators.phoneCountryIso2('IT'), isNull);
    });

    test('repository mock rifiuta request incompleta pre-Auth', () async {
      final result = await StudentAuthRepositoryMock.instance.register(
        const StudentRegistrationRequest(
          firstName: '  ',
          lastName: 'Rossi',
          phone: '+393331234567',
          phoneCountryIso2: 'IT',
          email: 'a@example.com',
          password: 'SecurePass1',
          enrolledCoursePath: EnrollmentCoursePath.entro12Miglia,
        ),
      );
      expect(result.success, isFalse);
      expect(result.errorMessage, 'Inserisci il nome.');
    });
  });

  group('StudentRegistrationPage required UI', () {
    testWidgets('submit senza campi mostra errori sotto i campi', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('it', 'IT'),
          supportedLocales: const [Locale('it', 'IT'), Locale('en')],
          localizationsDelegates: [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            ...InternationalPhoneField.localizationsDelegates,
          ],
          home: const StudentRegistrationPage(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      final submit = find.byKey(const ValueKey('registration-submit'));
      await tester.scrollUntilVisible(
        submit,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump();
      expect(submit, findsOneWidget);
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(const ValueKey('registration-path-error')),
        findsOneWidget,
      );
      expect(find.text('Seleziona il percorso di iscrizione.'), findsOneWidget);
      expect(find.text('Inserisci il nome.'), findsOneWidget);
      expect(find.text('Inserisci il cognome.'), findsOneWidget);
      expect(find.text('Inserisci l’email.'), findsOneWidget);
      expect(find.text('Inserisci la password.'), findsOneWidget);
      expect(find.text('Conferma la password.'), findsOneWidget);
    });
  });
}
