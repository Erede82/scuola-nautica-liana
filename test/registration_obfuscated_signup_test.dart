import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/models/student_registration.dart';

void main() {
  group('isObfuscatedExistingAuthSignup', () {
    test('sessione presente → non obfuscato', () {
      expect(
        isObfuscatedExistingAuthSignup(
          hasSession: true,
          identities: const <Object>[],
        ),
        isFalse,
      );
    });

    test('session null + identities vuote → obfuscato (email già attiva)', () {
      expect(
        isObfuscatedExistingAuthSignup(
          hasSession: false,
          identities: const <Object>[],
        ),
        isTrue,
      );
    });

    test('session null + identities null → obfuscato', () {
      expect(
        isObfuscatedExistingAuthSignup(hasSession: false, identities: null),
        isTrue,
      );
    });

    test('session null + identity presente → signup reale / unconfirmed', () {
      expect(
        isObfuscatedExistingAuthSignup(
          hasSession: false,
          identities: const <Object>[Object()],
        ),
        isFalse,
      );
    });
  });

  test('accountAccessGuidance non è pending check-email né successo', () {
    final r = StudentRegistrationResult.accountAccessGuidance(
      'Dup@Example.COM',
    );
    expect(r.success, isFalse);
    expect(r.accountAccessGuidance, isTrue);
    expect(r.discloseExistingAccount, isTrue);
    expect(r.pendingEmailConfirmation, isFalse);
    expect(r.pendingEmail, 'dup@example.com');
    expect(r.session, isNull);
  });

  test('accountAccessGuidance anti-enum non disclose', () {
    final r = StudentRegistrationResult.accountAccessGuidance(
      'x@y.it',
      discloseExistingAccount: false,
    );
    expect(r.accountAccessGuidance, isTrue);
    expect(r.discloseExistingAccount, isFalse);
  });
}
