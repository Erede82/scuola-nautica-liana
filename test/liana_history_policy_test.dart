import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/utils/liana_history_policy.dart';

void main() {
  tearDown(LianaHistoryPolicy.resetForTest);

  group('shouldUseReplaceOnlyBrowserHistory', () {
    test('ON solo web + iOS standalone + autenticato', () {
      expect(
        shouldUseReplaceOnlyBrowserHistory(
          isWeb: true,
          isIosStandalone: true,
          authenticatedShell: true,
        ),
        isTrue,
      );
    });

    test('OFF su browser normale anche autenticato', () {
      expect(
        shouldUseReplaceOnlyBrowserHistory(
          isWeb: true,
          isIosStandalone: false,
          authenticatedShell: true,
        ),
        isFalse,
      );
    });

    test('OFF su iOS standalone anonimo', () {
      expect(
        shouldUseReplaceOnlyBrowserHistory(
          isWeb: true,
          isIosStandalone: true,
          authenticatedShell: false,
        ),
        isFalse,
      );
    });

    test('OFF su non-web', () {
      expect(
        shouldUseReplaceOnlyBrowserHistory(
          isWeb: false,
          isIosStandalone: true,
          authenticatedShell: true,
        ),
        isFalse,
      );
    });
  });

  group('writeLianaBrowserHistory / no growth', () {
    test('replace-only: tre push → tre replace, zero push', () {
      final ops = <String>[];
      void push(Object? s, String t, String u) => ops.add('push:$u');
      void replace(Object? s, String t, String u) => ops.add('replace:$u');

      for (final route in ['/#/allievi', '/#/agenda', '/#/contabilita']) {
        writeLianaBrowserHistory(
          replaceOnlyActive: true,
          push: push,
          replace: replace,
          state: null,
          title: '',
          url: route,
        );
      }

      expect(ops, everyElement(startsWith('replace:')));
      expect(ops.where((e) => e.startsWith('push:')), isEmpty);
      expect(ops.length, 3);
    });

    test('policy OFF: push resta push', () {
      final ops = <String>[];
      writeLianaBrowserHistory(
        replaceOnlyActive: false,
        push: (s, t, u) => ops.add('push:$u'),
        replace: (s, t, u) => ops.add('replace:$u'),
        state: null,
        title: '',
        url: '/#/login',
      );
      expect(ops, ['push:/#/login']);
    });
  });

  group('LianaHistoryPolicy state', () {
    test('replaceOnlyActive richiede tutti i flag', () {
      expect(LianaHistoryPolicy.replaceOnlyActive, isFalse);
      LianaHistoryPolicy.configureEnvironment(
        isWeb: true,
        isIosStandalone: true,
      );
      expect(LianaHistoryPolicy.replaceOnlyActive, isFalse);
      LianaHistoryPolicy.setAuthenticatedShell(true);
      expect(LianaHistoryPolicy.replaceOnlyActive, isTrue);
      LianaHistoryPolicy.setAuthenticatedShell(false);
      expect(LianaHistoryPolicy.replaceOnlyActive, isFalse);
    });
  });

  test('index.html senza guard edge-back .12', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, isNot(contains('__lianaEnsureIosPwaEdgeBackGuard')));
    expect(html, isNot(contains('lianaEdgeGuard')));
    expect(html, isNot(contains('selectSingleEntryHistory')));
    // replaceState legittimi bootstrap (root/forgot) restano.
    expect(html, contains('history.replaceState'));
    expect(html.contains('history.pushState'), isFalse);
  });
}
