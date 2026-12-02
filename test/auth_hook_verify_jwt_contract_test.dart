import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratto: Custom Access Token Hook non deve richiedere JWT gateway.
void main() {
  test('config.toml disabilita verify_jwt per auth-access-token-liana-pc', () {
    final cfg = File('supabase/config.toml');
    expect(cfg.existsSync(), isTrue);
    final text = cfg.readAsStringSync();
    expect(text.contains('[functions.auth-access-token-liana-pc]'), isTrue);
    expect(text.contains('verify_jwt = false'), isTrue);
  });

  test('script redeploy staging richiede flag autorizzazione e --no-verify-jwt', () {
    final sh = File('scripts/staging_redeploy_auth_hook_no_verify_jwt.sh');
    expect(sh.existsSync(), isTrue);
    final text = sh.readAsStringSync();
    expect(text.contains('--no-verify-jwt'), isTrue);
    expect(text.contains('bpnwxkhtyirivspbyabt'), isTrue);
    expect(text.contains('pklzvgpflvvuucdpzsga'), isTrue);
    expect(text.contains('--i-authorize-staging-only'), isTrue);
    expect(text.contains('auth-access-token-liana-pc'), isTrue);
  });

  test('source Hook mantiene fail-closed su missingExpiry', () {
    final src = File('supabase/functions/auth-access-token-liana-pc/index.ts');
    final text = src.readAsStringSync();
    expect(text.contains('missingExpiry'), isTrue);
    expect(text.contains('device_login_session_denied'), isTrue);
    // Auth continua a verificare webhook secret, non Bearer utente.
    expect(text.contains('AUTH_HOOK_SECRET'), isTrue);
    expect(text.contains('wh.verify'), isTrue);
  });
}
