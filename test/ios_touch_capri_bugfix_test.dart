import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';

/// Anti-regressione Capri iPhone: viewport, SafeArea admin, branded title.
void main() {
  late final String html;
  late final String adminSrc;
  late final String brandedSrc;
  late final String chromeSrc;
  late final String guardSrc;

  setUpAll(() {
    final root = Directory.current.path;
    html = File('$root/web/index.html').readAsStringSync();
    adminSrc = File('$root/lib/pages/admin_home_page.dart').readAsStringSync();
    brandedSrc =
        File('$root/lib/widgets/branded_app_bar_title.dart').readAsStringSync();
    chromeSrc = File(
      '$root/lib/widgets/device_login/school_pc_session_chrome.dart',
    ).readAsStringSync();
    guardSrc = File(
      '$root/lib/services/device_login_pc_session_guard.dart',
    ).readAsStringSync();
  });

  test('index.html: niente viewport-fit=cover (hit-test iOS)', () {
    expect(html, isNot(contains('viewport-fit=cover')));
    expect(
      html,
      contains(
        'name="viewport" content="width=device-width, initial-scale=1.0"',
      ),
    );
  });

  test('index.html: sentinel iOS presente', () {
    expect(html, contains('id="liana-ios-status-sentinel"'));
    expect(html, contains('isIOS && isStandalone'));
  });

  test('AdminHome: SafeArea top:false sotto AppBar (no doppio inset)', () {
    expect(adminSrc.contains('top: false'), isTrue);
    expect(adminSrc.contains('SafeArea('), isTrue);
    expect(adminSrc.contains('lianaAppBar('), isTrue);
    expect(brandedSrc, contains('kLianaAppBarToolbarHeight = 44'));
    expect(brandedSrc, contains('kLianaAppBarOpticalPullPx = 26'));
    // Anti-regressione: preferredSize = solo toolbar−pull (Scaffold somma inset).
    expect(brandedSrc, contains('scaffoldToolbarHeight'));
    expect(brandedSrc, contains('niente inset doppio'));
  });

  test('branded title: monoriga FittedBox + logo Home a destra', () {
    expect(brandedSrc, contains('FittedBox'));
    expect(brandedSrc, contains('maxLines: 1'));
    expect(brandedSrc, contains('LianaAppBarHomeLogoAction'));
    expect(brandedSrc, contains('lianaNavigateToAppHome'));
    expect(brandedSrc, contains('lianaAppBar('));
  });

  test('SchoolPcSessionChrome senza ListenableBuilder globale', () {
    expect(chromeSrc, isNot(contains('ListenableBuilder')));
  });

  test('PcSessionGuard throttle attività', () {
    expect(guardSrc, contains('activityRescheduleMinInterval'));
    expect(guardSrc, contains('activityPersistMinInterval'));
  });

  test('card Pratiche: extent mobile touch-friendly (griglia fissa 2×4)', () {
    final extent = AdminHomePage.moduleMainAxisExtent(
      columns: 2,
      bodyHeight: 700,
    );
    expect(extent, greaterThanOrEqualTo(72));
    expect(AdminHomePage.dashboardColumnCount(390), 2);
  });
}
