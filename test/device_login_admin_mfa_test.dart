import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_admin_mfa.dart';

String _jwt(Map<String, dynamic> payload) {
  String b64(Object o) {
    final raw = base64Url.encode(utf8.encode(jsonEncode(o)));
    return raw.replaceAll('=', '');
  }

  return '${b64({'alg': 'none', 'typ': 'JWT'})}.${b64(payload)}.sig';
}

void main() {
  final now = DateTime.utc(2026, 12, 6, 12, 0, 0);
  final nowSec = now.millisecondsSinceEpoch ~/ 1000;

  test('aal1 → DENY', () {
    final t = _jwt({
      'aal': 'aal1',
      'amr': [
        {'method': 'password', 'timestamp': nowSec},
      ],
    });
    final s = evaluateAdminMfaJwt(t, now: now);
    expect(s.readyForApprove, isFalse);
    expect(s.reason, 'aal2_required');
  });

  test('aal2 senza totp → DENY', () {
    final t = _jwt({
      'aal': 'aal2',
      'amr': [
        {'method': 'password', 'timestamp': nowSec},
      ],
    });
    final s = evaluateAdminMfaJwt(t, now: now);
    expect(s.readyForApprove, isFalse);
    expect(s.reason, 'totp_amr_required');
  });

  test('aal2 + totp fresco → ALLOW', () {
    final t = _jwt({
      'aal': 'aal2',
      'amr': [
        {'method': 'password', 'timestamp': nowSec - 120},
        {'method': 'totp', 'timestamp': nowSec - 30},
      ],
    });
    final s = evaluateAdminMfaJwt(t, now: now);
    expect(s.readyForApprove, isTrue);
  });

  test('totp stale (>5m) → DENY', () {
    final t = _jwt({
      'aal': 'aal2',
      'amr': [
        {'method': 'totp', 'timestamp': nowSec - 400},
      ],
    });
    final s = evaluateAdminMfaJwt(t, now: now);
    expect(s.readyForApprove, isFalse);
    expect(s.reason, 'totp_stale');
  });
}
