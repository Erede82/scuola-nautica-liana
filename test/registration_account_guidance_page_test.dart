import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/registration_account_guidance_page.dart';
import 'package:scuola_nautica_liana/pages/student_registration_page.dart';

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

  testWidgets(
    'home: da register→guidance va a Welcome, non a registrazione',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: const Scaffold(body: Text('WELCOME_ROOT')),
          onGenerateRoute: (settings) {
            switch (settings.name) {
              case '/register':
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const StudentRegistrationPage(),
                );
              case '/login':
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('LOGIN')),
                );
              case '/forgot-password':
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('FORGOT')),
                );
              case '/':
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (_) => const Scaffold(body: Text('WELCOME_ROOT')),
                );
              default:
                return null;
            }
          },
        ),
      );

      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed('/register');
      await tester.pumpAndSettle();
      expect(find.byType(StudentRegistrationPage), findsOneWidget);

      // Come StudentRegistrationPage: pushReplacement → guidance.
      nav.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => const RegistrationAccountGuidancePage(
            email: 'prova@example.com',
            discloseExistingAccount: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final homeBtn = find.byKey(const ValueKey('registration-guidance-home'));
      expect(homeBtn, findsOneWidget);
      await tester.ensureVisible(homeBtn);
      await tester.pumpAndSettle();
      await tester.tap(homeBtn);
      await tester.pumpAndSettle();

      expect(find.text('WELCOME_ROOT'), findsOneWidget);
      expect(find.byType(RegistrationAccountGuidancePage), findsNothing);
      expect(find.byType(StudentRegistrationPage), findsNothing);
      expect(nav.canPop(), isFalse);
    },
  );

  testWidgets('home desktop: bottone visibile e porta a Welcome', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        home: const Scaffold(body: Text('WELCOME_ROOT')),
        onGenerateRoute: (settings) {
          if (settings.name == '/') {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('WELCOME_ROOT')),
            );
          }
          return null;
        },
      ),
    );

    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => const RegistrationAccountGuidancePage(
          email: 'desk@example.com',
          discloseExistingAccount: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final homeBtn = find.byKey(const ValueKey('registration-guidance-home'));
    await tester.ensureVisible(homeBtn);
    await tester.pumpAndSettle();
    expect(tester.getRect(homeBtn).bottom, lessThanOrEqualTo(900));

    await tester.tap(homeBtn);
    await tester.pumpAndSettle();
    expect(find.text('WELCOME_ROOT'), findsOneWidget);
    expect(find.byType(StudentRegistrationPage), findsNothing);
  });
}
