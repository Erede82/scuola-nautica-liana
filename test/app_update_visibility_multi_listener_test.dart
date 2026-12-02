import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/app_update/app_update_visibility.dart';

void main() {
  tearDown(() {
    uninstallAppUpdateVisibilityListener();
  });

  test('più listener visibility coesistono e si disinstallano selettivamente', () {
    var a = 0;
    var b = 0;
    void ca() => a++;
    void cb() => b++;

    installAppUpdateVisibilityListener(ca);
    installAppUpdateVisibilityListener(cb);
    uninstallAppUpdateVisibilityListener(ca);
    // stub: non emette eventi; verifica solo che uninstall selettivo non throw.
    uninstallAppUpdateVisibilityListener(cb);
    expect(a, 0);
    expect(b, 0);
  });
}
