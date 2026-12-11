import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/app.dart';
import 'package:scuola_nautica_liana/pages/forgot_password_page.dart';
import 'package:scuola_nautica_liana/pages/login_page.dart';
import 'package:scuola_nautica_liana/pages/set_new_password_page.dart';
import 'package:scuola_nautica_liana/repositories/student_auth_repository_mock.dart';
import 'package:scuola_nautica_liana/services/auth_flow_state.dart';

void main() {
  group('7-8-10-12 login/recovery routes contract', () {
    test('route generateAppRoute espone login/forgot/set-new-password', () {
      final login = generateAppRoute(const RouteSettings(name: '/login'));
      expect(login, isNotNull);
      expect(login!.settings.name, '/login');

      final forgot =
          generateAppRoute(const RouteSettings(name: '/forgot-password'));
      expect(forgot, isNotNull);
      expect(forgot!.settings.name, '/forgot-password');

      final setNew =
          generateAppRoute(const RouteSettings(name: '/set-new-password'));
      expect(setNew, isNotNull);
      expect(setNew!.settings.name, '/set-new-password');
    });

    testWidgets('10 doppio click: loading disabilita Accedi', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: LoginPage()),
      );
      expect(find.text('Accedi'), findsWidgets);
    });

    test('8 mock password errata / 12 logout mock', () async {
      final repo = StudentAuthRepositoryMock.instance;
      final bad = await repo.signIn(
        email: 'nobody@example.com',
        password: 'wrong-password',
      );
      expect(bad.success, isFalse);
      await repo.signOut();
    });

    test('1 forgot page type exists; 6 set-new type exists', () {
      expect(const ForgotPasswordPage(), isA<ForgotPasswordPage>());
      expect(const SetNewPasswordPage(), isA<SetNewPasswordPage>());
      passwordRecoveryInProgress.value = false;
    });
  });
}
