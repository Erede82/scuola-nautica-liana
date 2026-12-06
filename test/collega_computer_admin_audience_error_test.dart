import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/collega_computer_admin_page.dart';

void main() {
  test('humanize: Challenge non amministrativa → guida QR gestionale', () {
    final msg = humanizeAdminInspectError('Challenge non amministrativa');
    expect(msg, contains('QR non gestionale'));
    expect(msg, contains('Mostra QR gestionale sul PC'));
    expect(msg, isNot(contains('bypass')));
  });

  test('humanize: expired → nuovo QR', () {
    expect(
      humanizeAdminInspectError('expired'),
      contains('scaduto'),
    );
  });
}
