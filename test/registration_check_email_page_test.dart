import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/registration_check_email_page.dart';

void main() {
  testWidgets('check email: tips + reinvio + torna accesso', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          '/login': (_) => const Scaffold(body: Text('login-stub')),
        },
        home: const RegistrationCheckEmailPage(email: 'prova@example.test'),
      ),
    );
    await tester.pump();

    final texts = tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).toList();
    expect(texts, contains('prova@example.test'));
    expect(texts, contains('Controlla anche spam'));
    expect(texts, contains('Possibili ritardi'));
    expect(
      texts.any((t) => (t ?? '').contains('Reinvia')),
      isTrue,
      reason: 'texts=$texts',
    );
    expect(
      texts.any((t) => (t ?? '').contains('Torna all')),
      isTrue,
      reason: 'texts=$texts',
    );
  });
}
