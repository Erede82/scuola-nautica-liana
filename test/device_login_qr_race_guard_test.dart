import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contratto anti-race: dispose del QR panel non azzera deviceLoginInProgress
/// durante authenticating/success.
void main() {
  test('DeviceLoginPcQrPanel dispose rispetta authenticating/success', () {
    final src = File(
      '${Directory.current.path}/lib/widgets/device_login_pc_qr_panel.dart',
    ).readAsStringSync();
    expect(src, contains(" _phase != 'authenticating'"));
    expect(src, contains(" _phase != 'success'"));
    expect(src, contains('deviceLoginInProgress.value = false'));
  });

  test('SchoolPcSessionChrome: niente ListenableBuilder globale', () {
    final src = File(
      '${Directory.current.path}/lib/widgets/device_login/school_pc_session_chrome.dart',
    ).readAsStringSync();
    expect(src, isNot(contains('ListenableBuilder')));
    expect(src, contains('StatefulWidget'));
    expect(src, contains('ensureDesktopIdleIfNeeded'));
  });

  test('PcSessionGuard: throttle noteActivity presente', () {
    final src = File(
      '${Directory.current.path}/lib/services/device_login_pc_session_guard.dart',
    ).readAsStringSync();
    expect(src, contains('activityRescheduleMinInterval'));
    expect(src, contains('activityPersistMinInterval'));
  });
}
