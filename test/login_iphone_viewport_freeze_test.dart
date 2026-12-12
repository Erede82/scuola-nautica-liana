import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/models/student_registration.dart';
import 'package:scuola_nautica_liana/pages/login_page.dart';
import 'package:scuola_nautica_liana/repositories/student_auth_repository.dart';

class _FakeAuth implements StudentAuthRepository {
  @override
  Future<StudentLoginResult> signIn({
    required String email,
    required String password,
  }) async =>
      StudentLoginResult.error('unused');

  @override
  Future<StudentRegistrationResult> register(
    StudentRegistrationRequest request,
  ) async =>
      StudentRegistrationResult.error('unused');

  @override
  Future<void> restoreSessionIfAvailable() async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<String?> requestPasswordReset({required String email}) async => null;

  @override
  Future<String?> resendSignupConfirmation({required String email}) async =>
      null;

  @override
  Future<String?> updatePassword({required String newPassword}) async => null;

  @override
  Future<void> signInWithGoogle() async {}
}

void main() {
  testWidgets(
    'login mobile: campi restano digitabili dopo shrink viewport',
    (tester) async {
      final binding = TestWidgetsFlutterBinding.ensureInitialized();
      await binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() async {
        await binding.setSurfaceSize(null);
      });

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(390, 844)),
          child: MaterialApp(
            home: LoginPage(authRepository: _FakeAuth()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final email = find.byKey(const Key('login_email_field'));
      expect(email, findsOneWidget);

      await tester.enterText(email, 'prova@example.com');
      expect(find.text('prova@example.com'), findsOneWidget);

      // Simula restringimento viewport (tastiera iOS / visualViewport).
      await binding.setSurfaceSize(const Size(390, 500));
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(size: Size(390, 500)),
          child: MaterialApp(
            home: LoginPage(authRepository: _FakeAuth()),
          ),
        ),
      );
      await tester.pump();

      expect(email, findsOneWidget);
      await tester.enterText(email, 'prova2@example.com');
      expect(find.text('prova2@example.com'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Freeze MediaQuery height è gated da kIsWeb (Safari/PWA); in VM resta off.
      expect(kIsWeb, isFalse);
    },
  );
}
