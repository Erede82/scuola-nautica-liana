import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/registration_account_guidance_page.dart';

void main() {
  testWidgets('disclose: Email già registrata + CTA premium', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          '/login': (_) => const Scaffold(body: Text('LOGIN')),
          '/forgot-password': (_) => const Scaffold(body: Text('FORGOT')),
        },
        home: const RegistrationAccountGuidancePage(
          email: 'prova@example.com',
          discloseExistingAccount: true,
        ),
      ),
    );

    expect(find.text('Email già registrata'), findsOneWidget);
    expect(
      find.textContaining('già associato a un account'),
      findsOneWidget,
    );
    expect(find.text('prova@example.com'), findsOneWidget);
    expect(find.text('Accedi al tuo account'), findsOneWidget);
    expect(find.text('Recupera password'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('registration-guidance-home')),
      findsOneWidget,
    );
    expect(find.text('← Torna alla pagina iniziale'), findsOneWidget);
    expect(
      find.textContaining('Non hai ancora attivato il tuo account?'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Quando il mare è calmo'),
      findsOneWidget,
    );
    expect(find.text('Controlla la posta'), findsNothing);
    expect(find.textContaining('email inviata'), findsNothing);
    expect(find.text('Continua dall’accesso'), findsNothing);
    expect(find.byIcon(Icons.login_outlined), findsNothing);
  });

  testWidgets('anti-enum: Accedi o completa la registrazione', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: RegistrationAccountGuidancePage(
          email: 'anon@example.com',
          discloseExistingAccount: false,
        ),
      ),
    );

    expect(find.text('Accedi o completa la registrazione'), findsOneWidget);
    expect(find.text('Email già registrata'), findsNothing);
    expect(find.text('anon@example.com'), findsOneWidget);
    expect(find.text('Accedi al tuo account'), findsOneWidget);
    expect(find.text('Recupera password'), findsOneWidget);
  });
}
