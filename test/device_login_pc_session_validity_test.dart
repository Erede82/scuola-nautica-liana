import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_pc_session_validity.dart';

void main() {
  final now = DateTime.utc(2026, 12, 2, 20);

  Map<String, dynamic> base({
    Object? revoked,
    Object? expires = '2026-12-03T08:00:00Z',
    Object? idle = '2026-12-02T20:10:00Z',
  }) =>
      {
        'id': 'pc-1',
        'student_user_id': 'user-a',
        'revoked_at': revoked,
        'expires_at': expires,
        'idle_expires_at': idle,
      };

  test('A valida future: consentita', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(base(), now: now),
      isTrue,
    );
  });

  test('B expires_at NULL: negata', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(
        base(expires: null),
        now: now,
      ),
      isFalse,
    );
  });

  test('C idle_expires_at NULL: negata', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(base(idle: null), now: now),
      isFalse,
    );
  });

  test('D entrambe NULL: negata', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(
        base(expires: null, idle: null),
        now: now,
      ),
      isFalse,
    );
  });

  test('E expires_at passato: negata', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(
        base(expires: '2026-12-01T00:00:00Z'),
        now: now,
      ),
      isFalse,
    );
  });

  test('F idle_expires_at passato: negata', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(
        base(idle: '2026-12-02T19:50:00Z'),
        now: now,
      ),
      isFalse,
    );
  });

  test('G revoked_at valorizzato: negata', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(
        base(revoked: '2026-12-02T10:00:00Z'),
        now: now,
      ),
      isFalse,
    );
  });

  // H/I/J ownership e token sono controlli Edge/JWT: documentati nel piano,
  // non simulabili senza server. Qui: revoca ≡ J lato registry.
  test('J registry revocato: negata', () {
    expect(
      DeviceLoginPcSessionValidity.isValidPcSession(
        base(revoked: '2026-12-02T12:00:00Z'),
        now: now,
      ),
      isFalse,
    );
  });
}
