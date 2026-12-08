import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_mfa_enroll.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Factor _factor({
  required String id,
  required FactorStatus status,
  FactorType type = FactorType.totp,
  String? name,
}) {
  final now = DateTime.utc(2026, 12, 7, 23, 33, 6);
  return Factor(
    id: id,
    friendlyName: name,
    factorType: type,
    status: status,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('classifyAdminMfaSetupFromFactors', () {
    test('A nessuno', () {
      expect(
        classifyAdminMfaSetupFromFactors(const []),
        AdminMfaSetupState.none,
      );
    });

    test('B pending unverified (anche se .totp SDK sarebbe vuoto)', () {
      final pending = _factor(
        id: '9d1bc38b-95aa-40c6-9671-a647adcd0469',
        status: FactorStatus.unverified,
        name: 'Liana gestionale',
      );
      expect(
        classifyAdminMfaSetupFromFactors([pending]),
        AdminMfaSetupState.pendingUnverified,
      );
    });

    test('C verified vince su unverified residuo', () {
      final factors = [
        _factor(id: 'u1', status: FactorStatus.unverified),
        _factor(id: 'v1', status: FactorStatus.verified, name: 'ok'),
      ];
      expect(
        classifyAdminMfaSetupFromFactors(factors),
        AdminMfaSetupState.verified,
      );
    });

    test('ignora fattori phone', () {
      expect(
        classifyAdminMfaSetupFromFactors([
          _factor(
            id: 'p1',
            status: FactorStatus.verified,
            type: FactorType.phone,
          ),
        ]),
        AdminMfaSetupState.none,
      );
    });
  });

  group('unverifiedTotpFactorsFromListResponse', () {
    test('legge da .all, non da .totp filtrato SDK', () {
      final pending = _factor(
        id: 'pending-1',
        status: FactorStatus.unverified,
        name: 'Liana gestionale',
      );
      final verified = _factor(
        id: 'verified-1',
        status: FactorStatus.verified,
      );
      // Simula contratto gotrue: .totp = solo verified.
      final response = AuthMFAListFactorsResponse(
        all: [pending, verified],
        totp: [verified],
        phone: const [],
      );
      final unverified = unverifiedTotpFactorsFromListResponse(response);
      expect(unverified, hasLength(1));
      expect(unverified.single.id, 'pending-1');
      expect(
        verifiedTotpFactorsFromListResponse(response).single.id,
        'verified-1',
      );
    });

    test('bug storico: filtrare solo .totp perde il pending', () {
      final pending = _factor(
        id: 'pending-1',
        status: FactorStatus.unverified,
      );
      final response = AuthMFAListFactorsResponse(
        all: [pending],
        totp: const [], // gotrue: unverified esclusi da .totp
        phone: const [],
      );
      expect(response.totp.where((f) => f.status == FactorStatus.unverified), isEmpty);
      expect(unverifiedTotpFactorsFromListResponse(response), hasLength(1));
    });
  });

  group('humanizeAdminMfaAuthError', () {
    test('codice invalido', () {
      expect(
        humanizeAdminMfaAuthError(Exception('Invalid TOTP code')),
        contains('Codice'),
      );
    });

    test('challenge scaduta distinta da sessione', () {
      expect(
        humanizeAdminMfaAuthError(Exception('MFA challenge expired')),
        contains('Challenge scaduta'),
      );
      expect(
        humanizeAdminMfaAuthError(Exception('session expired')),
        contains('Sessione scaduta'),
      );
    });

    test('already enroll guida al complete/cancel', () {
      final msg = humanizeAdminMfaAuthError(
        Exception('A factor is already enrolled for this user'),
      );
      expect(msg.toLowerCase(), contains('corso'));
      expect(msg.toLowerCase(), isNot(contains('secret')));
    });

    test('rete', () {
      expect(
        humanizeAdminMfaAuthError(Exception('SocketException: network')),
        contains('rete'),
      );
    });
  });
}
