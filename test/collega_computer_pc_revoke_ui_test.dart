import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/device_login_edge_client.dart';

/// La UI allievo non espone più list/revoca; gli endpoint restano nel client.
void main() {
  test('client Edge conserva list/revoke PC (percorso secondario futuro)', () {
    final client = DeviceLoginEdgeClient();
    expect(client, isA<DeviceLoginPcSessionControl>());
  });
}
