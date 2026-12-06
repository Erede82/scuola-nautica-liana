import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/accedi_da_pc_page.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge_memory.dart';
import 'package:scuola_nautica_liana/widgets/device_login_pc_qr_panel.dart';

void main() {
  testWidgets('pagina QR full screen con istruzioni e senza bottom sheet piccolo', (
    tester,
  ) async {
    final service = DeviceLoginChallengeMemoryService(
      store: DeviceLoginChallengeMemoryStore(),
    );

    await tester.pumpWidget(
      const MaterialApp(home: AccediDaPcPage(schoolKiosk: false)),
    );
    await tester.pump();

    expect(find.text('QR allievi sul PC'), findsWidgets);
    expect(find.text('Come funziona'), findsOneWidget);
    expect(find.textContaining('Collega un computer'), findsWidgets);
    expect(
      find.byKey(const Key('accedi_da_pc_admin_clarification')),
      findsOneWidget,
    );
    expect(
      find.textContaining('Non apre il gestionale amministratore'),
      findsOneWidget,
    );
    expect(find.textContaining('cellulare'), findsWidgets);
    expect(find.text('Torna all’accesso'), findsWidgets);
    expect(find.byType(DeviceLoginPcQrPanel), findsOneWidget);

    // Force panel with memory service via overlay page content smoke:
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: DeviceLoginPcQrPanel(
              service: service,
              schoolKiosk: false,
              qrSize: 180,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Copia codice'), findsOneWidget);
    expect(find.textContaining('Scade tra'), findsOneWidget);
  });
}
