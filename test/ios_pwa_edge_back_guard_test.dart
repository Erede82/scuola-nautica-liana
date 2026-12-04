import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/ios_pwa_edge_back_guard.dart';
import 'package:scuola_nautica_liana/utils/ios_pwa_edge_back_guard_policy.dart';

void main() {
  group('policy install', () {
    test('web + iOS + standalone = ON', () {
      expect(
        shouldInstallIosPwaEdgeBackGuard(
          isWeb: true,
          platform: TargetPlatform.iOS,
          isStandalone: true,
        ),
        isTrue,
      );
    });

    test('web + iOS + non-standalone = OFF', () {
      expect(
        shouldInstallIosPwaEdgeBackGuard(
          isWeb: true,
          platform: TargetPlatform.iOS,
          isStandalone: false,
        ),
        isFalse,
      );
    });

    test('web + Android + standalone = OFF', () {
      expect(
        shouldInstallIosPwaEdgeBackGuard(
          isWeb: true,
          platform: TargetPlatform.android,
          isStandalone: true,
        ),
        isFalse,
      );
    });

    test('native iOS = OFF', () {
      expect(
        shouldInstallIosPwaEdgeBackGuard(
          isWeb: false,
          platform: TargetPlatform.iOS,
          isStandalone: true,
        ),
        isFalse,
      );
    });
  });

  group('gesture geometry', () {
    test('zona bordo 16px', () {
      expect(
        iosPwaEdgeBackTouchInZone(clientX: 0, edgeZonePx: kLianaIosPwaEdgeBackZonePx),
        isTrue,
      );
      expect(
        iosPwaEdgeBackTouchInZone(clientX: 16, edgeZonePx: kLianaIosPwaEdgeBackZonePx),
        isTrue,
      );
      expect(
        iosPwaEdgeBackTouchInZone(clientX: 17, edgeZonePx: kLianaIosPwaEdgeBackZonePx),
        isFalse,
      );
    });

    test('pan orizzontale tipico swipe-back', () {
      expect(
        iosPwaEdgeBackIsHorizontalPan(deltaX: 24, deltaY: 4),
        isTrue,
      );
      expect(
        iosPwaEdgeBackIsHorizontalPan(deltaX: 4, deltaY: 24),
        isFalse,
      );
      expect(
        iosPwaEdgeBackIsHorizontalPan(deltaX: 5, deltaY: 1),
        isFalse,
      );
    });
  });

  test('installIosPwaEdgeBackGuard no-op su VM', () async {
    await expectLater(installIosPwaEdgeBackGuard(), completes);
  });

  test('index.html: guard pre-Flutter senza collapse history agresivo', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains('__lianaEnsureIosPwaEdgeBackGuard'));
    expect(html, contains('lianaEdgeGuard'));
    expect(html, contains('popstate'));
    expect(html, contains('EDGE = 16'));
    expect(html, isNot(contains('selectSingleEntryHistory')));
    // Nessun preventDefault globale su tutto il documento al touchstart.
    expect(html, contains('passive: true'));
    expect(html, contains('Math.abs(dx) > Math.abs(dy)'));
  });
}
