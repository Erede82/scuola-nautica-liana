import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/set_new_password_page.dart';
import 'package:scuola_nautica_liana/services/auth_flow_state.dart';

void main() {
  setUp(() {
    passwordRecoveryInProgress.value = true;
  });

  tearDown(() {
    passwordRecoveryInProgress.value = false;
  });

  testWidgets('6 pagina password_setup mostra campi e submit', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SetNewPasswordPage()),
    );
    expect(find.text('Imposta nuova password'), findsOneWidget);
    expect(find.text('Nuova password'), findsOneWidget);
    expect(find.text('Conferma password'), findsOneWidget);
    expect(find.byKey(const Key('set_new_password_submit')), findsOneWidget);
  });

  testWidgets('validazione password corta', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: SetNewPasswordPage()),
    );
    await tester.enterText(find.byType(TextFormField).at(0), 'short');
    await tester.enterText(find.byType(TextFormField).at(1), 'short');
    await tester.tap(find.byKey(const Key('set_new_password_submit')));
    await tester.pump();
    expect(find.text('Usa almeno 8 caratteri.'), findsOneWidget);
  });

  testWidgets('dispose spegne passwordRecoveryInProgress', (tester) async {
    passwordRecoveryInProgress.value = true;
    await tester.pumpWidget(
      const MaterialApp(home: SetNewPasswordPage()),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    expect(passwordRecoveryInProgress.value, isFalse);
  });
}
