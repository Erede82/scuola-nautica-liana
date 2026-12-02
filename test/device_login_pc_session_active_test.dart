import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_pc_session_active.dart';

void main() {
  final now = DateTime.utc(2026, 12, 2, 12);

  test('esclude revoked_at valorizzato', () {
    expect(
      DeviceLoginPcSessionActive.isEffectivelyActive({
        'id': 'a',
        'revoked_at': '2026-12-01T10:00:00Z',
        'expires_at': '2026-12-03T12:00:00Z',
      }, now: now),
      isFalse,
    );
  });

  test('esclude expires_at scaduto anche se revoked_at null', () {
    expect(
      DeviceLoginPcSessionActive.isEffectivelyActive({
        'id': 'nov-29',
        'revoked_at': null,
        'expires_at': '2026-11-29T22:00:00Z',
        'created_at': '2026-11-29T10:00:00Z',
      }, now: now),
      isFalse,
    );
  });

  test('esclude idle_expires_at scaduto', () {
    expect(
      DeviceLoginPcSessionActive.isEffectivelyActive({
        'id': 'idle',
        'revoked_at': null,
        'expires_at': '2026-12-02T20:00:00Z',
        'idle_expires_at': '2026-12-02T11:50:00Z',
      }, now: now),
      isFalse,
    );
  });

  test('mantiene sessione ancora valida', () {
    expect(
      DeviceLoginPcSessionActive.isEffectivelyActive({
        'id': 'ok',
        'revoked_at': null,
        'expires_at': '2026-12-02T20:00:00Z',
        'idle_expires_at': '2026-12-02T12:10:00Z',
      }, now: now),
      isTrue,
    );
  });

  test('esclude idle_expires_at NULL anche con expires future', () {
    expect(
      DeviceLoginPcSessionActive.isEffectivelyActive({
        'id': 'no-idle',
        'revoked_at': null,
        'expires_at': '2026-12-02T20:00:00Z',
        'idle_expires_at': null,
      }, now: now),
      isFalse,
    );
  });

  test('esclude legacy senza expires_at (zombie 27/11)', () {
    expect(
      DeviceLoginPcSessionActive.isEffectivelyActive({
        'id': 'nov-27-null-expiry',
        'revoked_at': null,
        'expires_at': null,
        'idle_expires_at': null,
        'created_at': '2026-11-27T20:08:00Z',
      }, now: now),
      isFalse,
    );
  });

  test('filterActive rimuove zombie e conserva valide', () {
    final out = DeviceLoginPcSessionActive.filterActive([
      {
        'id': 'zombie',
        'revoked_at': null,
        'expires_at': '2026-11-27T12:00:00Z',
      },
      {
        'id': 'null-expiry',
        'revoked_at': null,
        'expires_at': null,
      },
      {
        'id': 'live',
        'revoked_at': null,
        'expires_at': '2026-12-02T23:00:00Z',
        'idle_expires_at': '2026-12-02T12:10:00Z',
      },
      {
        'id': 'revoked',
        'revoked_at': '2026-12-02T01:00:00Z',
        'expires_at': '2026-12-02T23:00:00Z',
      },
    ], now: now);
    expect(out.map((e) => e['id']), ['live']);
  });
}
