import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scuola_nautica_liana/app_root_navigator.dart';
import 'package:scuola_nautica_liana/services/device_login_pc_session_guard.dart';
import 'package:scuola_nautica_liana/widgets/device_login/device_login_inactivity_dialog.dart';
import 'package:scuola_nautica_liana/widgets/device_login/school_pc_session_chrome.dart';

/// Timer accelerati SOLO in test (8s/10s). Non nella build allievi.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() {
    DeviceLoginPcSessionGuard.instance.disarm();
  });

  testWidgets('chrome senza barra; home visibile; avviso a 8s via override', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appRootNavigatorKey,
        home: const SchoolPcSessionChrome(
          child: Scaffold(body: Center(child: Text('HOME'))),
        ),
      ),
    );

    var warningHits = 0;
    DeviceLoginPcSessionGuard.instance.arm(
      pcSessionId: 'pc-test-idle',
      sessionMode: 'standard',
      inactivityTimeout: const Duration(seconds: 10),
      warningBeforeLogout: const Duration(seconds: 2),
      onInactivityWarning: () => warningHits++,
    );
    await tester.pumpAndSettle();

    expect(DeviceLoginPcSessionGuard.instance.isArmed, isTrue);
    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('Sessione computer'), findsNothing);
    expect(find.text('Esci'), findsNothing);

    await tester.pump(const Duration(seconds: 8));
    expect(warningHits, 1);

    DeviceLoginPcSessionGuard.instance.noteActivity();
    warningHits = 0;
    await tester.pump(const Duration(seconds: 8));
    expect(warningHits, 1);

    DeviceLoginPcSessionGuard.instance.disarm();
    await tester.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('logout a 10s complessivi (non 10s dopo avviso)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appRootNavigatorKey,
        home: const SchoolPcSessionChrome(
          child: Scaffold(body: Center(child: Text('HOME'))),
        ),
      ),
    );

    var warningHits = 0;
    DeviceLoginPcSessionGuard.instance.arm(
      pcSessionId: 'pc-test-logout',
      sessionMode: 'standard',
      inactivityTimeout: const Duration(seconds: 10),
      warningBeforeLogout: const Duration(seconds: 2),
      onInactivityWarning: () => warningHits++,
    );
    await tester.pump();

    await tester.pump(const Duration(seconds: 8));
    expect(warningHits, 1);
    expect(DeviceLoginPcSessionGuard.instance.isArmed, isTrue);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump(); // flush async forceLogout
    expect(DeviceLoginPcSessionGuard.instance.isArmed, isFalse);
  });

  testWidgets('dialog root mostra Continua / Esci', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appRootNavigatorKey,
        home: const Scaffold(body: Text('ROOT')),
      ),
    );

    final future = showDeviceLoginInactivityDialog();
    await tester.pump();
    expect(find.text('Stai ancora studiando?'), findsOneWidget);
    expect(
      find.textContaining('La sessione su questo computer scadrà'),
      findsOneWidget,
    );
    expect(find.textContaining('Il telefono non viene disconnesso'), findsNothing);
    expect(find.text('Continua a studiare'), findsOneWidget);
    expect(find.text('Esci'), findsOneWidget);

    await tester.tap(find.text('Continua a studiare'));
    await tester.pumpAndSettle();
    expect(await future, isTrue);
  });

  testWidgets('dialog Esci restituisce false', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appRootNavigatorKey,
        home: const Scaffold(body: Text('ROOT')),
      ),
    );

    final future = showDeviceLoginInactivityDialog();
    await tester.pump();
    await tester.tap(find.text('Esci'));
    await tester.pumpAndSettle();
    expect(await future, isFalse);
  });

  testWidgets('arm ridondante non lascia timer duplicati (un solo avviso)', (
    tester,
  ) async {
    var warningHits = 0;
    void armOnce() {
      DeviceLoginPcSessionGuard.instance.arm(
        pcSessionId: 'pc-dup',
        sessionMode: 'standard',
        inactivityTimeout: const Duration(seconds: 10),
        warningBeforeLogout: const Duration(seconds: 2),
        onInactivityWarning: () => warningHits++,
      );
    }

    armOnce();
    armOnce();
    await tester.pump(const Duration(seconds: 8));
    expect(warningHits, 1);
    DeviceLoginPcSessionGuard.instance.disarm();
    await tester.pump(); // cancella revoke poll / logout timer
  });

  test('default produzione resta 8/10 minuti (non secondi)', () {
    expect(
      DeviceLoginPcSessionGuard.defaultInactivity,
      const Duration(minutes: 10),
    );
    expect(
      DeviceLoginPcSessionGuard.defaultInactivity -
          DeviceLoginPcSessionGuard.defaultWarningBefore,
      const Duration(minutes: 8),
    );
  });
}
