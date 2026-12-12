import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/config/device_login_admin_qr_config.dart';
import 'package:scuola_nautica_liana/pages/login_page.dart';

void main() {
  testWidgets('login: QR allievi sempre; QR gestionale solo con flag', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_qr_code')), findsOneWidget);
    expect(find.text('Accedi con QR Code'), findsOneWidget);
    expect(find.text('Crea account'), findsNothing);
    expect(find.text('oppure'), findsOneWidget);

    if (DeviceLoginAdminQrConfig.enabled) {
      expect(find.byKey(const Key('login_admin_qr_code')), findsOneWidget);
      expect(find.text('Mostra QR gestionale sul PC'), findsOneWidget);
    } else {
      expect(find.byKey(const Key('login_admin_qr_code')), findsNothing);
      expect(find.text('Mostra QR gestionale sul PC'), findsNothing);
    }
  });
}
