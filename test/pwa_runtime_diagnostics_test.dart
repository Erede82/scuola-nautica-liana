import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/services/pwa_runtime_diagnostics.dart';

void main() {
  test('toOwnerReport include history/nav e niente segreti', () {
    const snap = PwaRuntimeDiagnosticsSnapshot(
      runtimeVersion: '2026.12.03.10',
      runtimeCommit: '3ee72a0',
      remoteVersion: '2026.12.03.10',
      remoteCommit: '3ee72a0',
      remoteMarker: 'LIANA-CAPRI-SPLASH-DISMISS-STAGING-RC',
      remoteFetchOk: true,
      isStandalone: true,
      isIosWeb: true,
      displayModeStandalone: true,
      navigatorStandalone: true,
      splashDismissedFlag: true,
      splashDomPresent: false,
      splashDismissedClass: true,
      serviceWorkerControlled: false,
      serviceWorkerRegistrations: 0,
      cacheStorageAvailable: true,
      cacheNames: <String>[],
      historyLength: 3,
      navigationType: 'back_forward',
      bootstrapCount: 2,
      lastPageshowPersisted: 'false',
      lastNavEvents: 'boot:back_forward;pageshow:p0;popstate',
      userAgentBrief: 'iPhone',
      collectedAtIso: '2026-12-03T23:00:00Z',
    );
    final report = snap.toOwnerReport();
    expect(snap.runtimeMatchesRemote, isTrue);
    expect(snap.navigationClassHint, 'A_DOCUMENT_NAV_HINT');
    expect(report, contains('history_length=3'));
    expect(report, contains('bootstrap_count=2'));
    expect(report, contains('pageshow_persisted=false'));
    expect(report, contains('nav_class_hint='));
    expect(report.toLowerCase(), isNot(contains('password')));
    expect(report.toLowerCase(), isNot(contains('token')));
    expect(report.toLowerCase(), isNot(contains('jwt')));
    expect(report.toLowerCase(), isNot(contains('cookie')));
    expect(report.toLowerCase(), isNot(contains('anon')));
    expect(report.toLowerCase(), isNot(contains('@')));
  });

  test('bfcache hint da pageshow persisted', () {
    const snap = PwaRuntimeDiagnosticsSnapshot(
      runtimeVersion: 'dev',
      runtimeCommit: '—',
      remoteVersion: null,
      remoteCommit: null,
      remoteMarker: null,
      remoteFetchOk: false,
      isStandalone: true,
      isIosWeb: true,
      displayModeStandalone: true,
      navigatorStandalone: true,
      splashDismissedFlag: true,
      splashDomPresent: false,
      splashDismissedClass: true,
      serviceWorkerControlled: false,
      serviceWorkerRegistrations: 0,
      cacheStorageAvailable: false,
      cacheNames: <String>[],
      historyLength: 2,
      navigationType: 'back_forward',
      bootstrapCount: 1,
      lastPageshowPersisted: 'true',
      lastNavEvents: 'pageshow:p1',
      userAgentBrief: 'iPhone',
      collectedAtIso: '2026-12-03T23:00:00Z',
    );
    expect(snap.navigationClassHint, 'B_BFCACHE_HINT');
  });

  test('collectPwaRuntimeDiagnostics completa su VM stub', () async {
    expect(() => installPwaRuntimeDiagnosticsProbe(), returnsNormally);
    final snap = await collectPwaRuntimeDiagnostics(
      versionJsonFetcher: (_) async => null,
      now: () => DateTime.utc(2026, 12, 3, 23),
    );
    expect(snap.remoteFetchOk, isFalse);
    expect(snap.historyLength, 0);
    expect(snap.toOwnerReport(), contains('LIANA PWA DIAG'));
  });
}
