import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_pc_session_guard.dart';

/// Contratto idle PC QR: 5 minuti + avviso a 4; tetto assoluto 12h invariato.
void main() {
  test('FE default: avviso 4m, logout 5m', () {
    expect(
      DeviceLoginPcSessionGuard.defaultInactivity,
      const Duration(minutes: 5),
    );
    expect(
      DeviceLoginPcSessionGuard.defaultWarningBefore,
      const Duration(minutes: 1),
    );
    expect(
      DeviceLoginPcSessionGuard.defaultInactivity -
          DeviceLoginPcSessionGuard.defaultWarningBefore,
      const Duration(minutes: 4),
    );
  });

  test('Edge touch: IDLE_MS 5m; exchange idle 5m; absolute 12h', () {
    final touch = File('supabase/functions/device-login-touch/index.ts')
        .readAsStringSync();
    final exchange = File('supabase/functions/device-login-exchange/index.ts')
        .readAsStringSync();
    expect(touch.contains('const IDLE_MS = 5 * 60_000'), isTrue);
    expect(touch.contains('IDLE_MS = 10 * 60_000'), isFalse);
    expect(exchange.contains('Date.now() + 5 * 60_000'), isTrue);
    expect(exchange.contains('Date.now() + 10 * 60_000'), isFalse);
    expect(exchange.contains('12 * 60 * 60_000'), isTrue);
  });

  test('UI hint collega computer menziona 5 minuti', () {
    final page = File('lib/pages/collega_computer_page.dart').readAsStringSync();
    expect(page.contains('dopo 5 minuti'), isTrue);
    expect(page.contains('dopo 10 minuti'), isFalse);
  });
}
