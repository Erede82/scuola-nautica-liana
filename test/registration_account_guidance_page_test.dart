import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/registration_account_guidance_page.dart';

void main() {
  testWidgets('guidance: accesso + recovery, senza falso invio email', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          '/login': (_) => const Scaffold(body: Text('LOGIN')),
          '/forgot-password': (_) => const Scaffold(body: Text('FORGOT')),
        },
        home: const RegistrationAccountGuidancePage(
          email: 'prova@example.com',
        ),
      ),
    );

    expect(find.text('Continua dall’accesso'), findsOneWidget);
    expect(find.textContaining('Non è stata avviata una nuova registrazione'), findsOneWidget);
    expect(find.text('prova@example.com'), findsOneWidget);
    expect(find.textContaining('email inviata'), findsNothing);
    expect(find.textContaining('Email già registrata'), findsNothing);
    expect(find.text('Controlla la posta'), findsNothing);
    expect(find.byKey(const ValueKey('registration-guidance-login')), findsOneWidget);
    expect(find.byKey(const ValueKey('registration-guidance-forgot')), findsOneWidget);
    expect(find.text('Reinvia email di conferma'), findsNothing);
  });
}
