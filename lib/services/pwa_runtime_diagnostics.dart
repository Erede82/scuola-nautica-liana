import 'pwa_runtime_diagnostics_stub.dart'
    if (dart.library.html) 'pwa_runtime_diagnostics_web.dart' as impl;

import 'app_update/app_build_info.dart';
import 'app_update/version_fetcher.dart';

/// Avvia probe osservazionale (listener only). Idempotente. Nessuna history mutation.
void installPwaRuntimeDiagnosticsProbe() =>
    impl.installPwaRuntimeDiagnosticsProbe();

/// Snapshot diagnostico PWA (niente token/password/PII).
class PwaRuntimeDiagnosticsSnapshot {
  const PwaRuntimeDiagnosticsSnapshot({
    required this.runtimeVersion,
    required this.runtimeCommit,
    required this.remoteVersion,
    required this.remoteCommit,
    required this.remoteMarker,
    required this.remoteFetchOk,
    required this.isStandalone,
    required this.isIosWeb,
    required this.displayModeStandalone,
    required this.navigatorStandalone,
    required this.splashDismissedFlag,
    required this.splashDomPresent,
    required this.splashDismissedClass,
    required this.serviceWorkerControlled,
    required this.serviceWorkerRegistrations,
    required this.cacheStorageAvailable,
    required this.cacheNames,
    required this.historyLength,
    required this.navigationType,
    required this.bootstrapCount,
    required this.lastPageshowPersisted,
    required this.lastNavEvents,
    required this.userAgentBrief,
    required this.collectedAtIso,
  });

  final String runtimeVersion;
  final String runtimeCommit;
  final String? remoteVersion;
  final String? remoteCommit;
  final String? remoteMarker;
  final bool remoteFetchOk;
  final bool isStandalone;
  final bool isIosWeb;
  final bool displayModeStandalone;
  final bool navigatorStandalone;
  final bool splashDismissedFlag;
  final bool splashDomPresent;
  final bool splashDismissedClass;
  final bool serviceWorkerControlled;
  final int serviceWorkerRegistrations;
  final bool cacheStorageAvailable;
  final List<String> cacheNames;
  final int historyLength;
  final String navigationType;
  final int bootstrapCount;
  /// `true` / `false` / `unknown` (ultimo pageshow).
  final String lastPageshowPersisted;
  final String lastNavEvents;
  final String userAgentBrief;
  final String collectedAtIso;

  bool get runtimeMatchesRemote {
    final remote = remoteVersion;
    if (remote == null || remote.isEmpty) return false;
    return remote == runtimeVersion;
  }

  /// Classificazione grezza A/B/C (da confermare con lastNavEvents).
  String get navigationClassHint {
    if (lastPageshowPersisted == 'true' ||
        lastNavEvents.contains('pageshow:p1')) {
      return 'B_BFCACHE_HINT';
    }
    if (navigationType == 'back_forward' || navigationType == 'reload') {
      return 'A_DOCUMENT_NAV_HINT';
    }
    if (lastNavEvents.contains('popstate') && bootstrapCount <= 1) {
      return 'C_OR_A_POPSTATE_HINT';
    }
    return 'UNKNOWN';
  }

  /// Testo monocopia per titolare (nessun segreto).
  String toOwnerReport() {
    final buf = StringBuffer()
      ..writeln('LIANA PWA DIAG')
      ..writeln('collected_at=$collectedAtIso')
      ..writeln('runtime_version=$runtimeVersion')
      ..writeln('runtime_commit=$runtimeCommit')
      ..writeln('remote_fetch_ok=$remoteFetchOk')
      ..writeln('remote_version=${remoteVersion ?? "—"}')
      ..writeln('remote_commit=${remoteCommit ?? "—"}')
      ..writeln('remote_marker=${remoteMarker ?? "—"}')
      ..writeln('runtime_matches_remote=$runtimeMatchesRemote')
      ..writeln('ios_web=$isIosWeb')
      ..writeln('standalone=$isStandalone')
      ..writeln('display_mode_standalone=$displayModeStandalone')
      ..writeln('navigator_standalone=$navigatorStandalone')
      ..writeln('splash_session_dismissed=$splashDismissedFlag')
      ..writeln('splash_dom_present=$splashDomPresent')
      ..writeln('splash_html_class_dismissed=$splashDismissedClass')
      ..writeln('sw_controlled=$serviceWorkerControlled')
      ..writeln('sw_registrations=$serviceWorkerRegistrations')
      ..writeln('cache_api=$cacheStorageAvailable')
      ..writeln(
        'cache_names=${cacheNames.isEmpty ? "(none)" : cacheNames.join("|")}',
      )
      ..writeln('history_length=$historyLength')
      ..writeln('navigation_type=$navigationType')
      ..writeln('bootstrap_count=$bootstrapCount')
      ..writeln('pageshow_persisted=$lastPageshowPersisted')
      ..writeln('nav_class_hint=$navigationClassHint')
      ..writeln(
        'last_nav_events=${lastNavEvents.isEmpty ? "(none)" : lastNavEvents}',
      )
      ..writeln('ua=$userAgentBrief');
    return buf.toString();
  }
}

class PwaWebDiagnosticsBits {
  const PwaWebDiagnosticsBits({
    required this.isStandalone,
    required this.isIosWeb,
    required this.displayModeStandalone,
    required this.navigatorStandalone,
    required this.splashDismissedFlag,
    required this.splashDomPresent,
    required this.splashDismissedClass,
    required this.serviceWorkerControlled,
    required this.serviceWorkerRegistrations,
    required this.cacheStorageAvailable,
    required this.cacheNames,
    required this.historyLength,
    required this.navigationType,
    required this.bootstrapCount,
    required this.lastPageshowPersisted,
    required this.lastNavEvents,
    required this.userAgentBrief,
  });

  final bool isStandalone;
  final bool isIosWeb;
  final bool displayModeStandalone;
  final bool navigatorStandalone;
  final bool splashDismissedFlag;
  final bool splashDomPresent;
  final bool splashDismissedClass;
  final bool serviceWorkerControlled;
  final int serviceWorkerRegistrations;
  final bool cacheStorageAvailable;
  final List<String> cacheNames;
  final int historyLength;
  final String navigationType;
  final int bootstrapCount;
  final String lastPageshowPersisted;
  final String lastNavEvents;
  final String userAgentBrief;
}

/// Raccolta asincrona: runtime + version.json + stato web/history.
Future<PwaRuntimeDiagnosticsSnapshot> collectPwaRuntimeDiagnostics({
  VersionJsonFetcher? versionJsonFetcher,
  DateTime Function()? now,
}) async {
  final clock = now ?? DateTime.now;
  final web = await impl.collectPwaWebDiagnostics();

  String? remoteVersion;
  String? remoteCommit;
  String? remoteMarker;
  var remoteOk = false;
  try {
    final remote = await fetchRemoteAppVersion(
      fetcher: versionJsonFetcher ?? defaultVersionJsonFetcher,
      cacheBustEpochMs: clock().millisecondsSinceEpoch,
    );
    if (remote != null) {
      remoteOk = true;
      remoteVersion = remote.appVersion;
      remoteCommit = remote.commit;
      final markerRaw = remote.raw['marker'];
      if (markerRaw != null) {
        final text = markerRaw.toString().trim();
        remoteMarker = text.isEmpty ? null : text;
      }
    }
  } catch (_) {
    remoteOk = false;
  }

  return PwaRuntimeDiagnosticsSnapshot(
    runtimeVersion: AppBuildInfo.displayVersion,
    runtimeCommit: AppBuildInfo.displayCommit,
    remoteVersion: remoteVersion,
    remoteCommit: remoteCommit,
    remoteMarker: remoteMarker,
    remoteFetchOk: remoteOk,
    isStandalone: web.isStandalone,
    isIosWeb: web.isIosWeb,
    displayModeStandalone: web.displayModeStandalone,
    navigatorStandalone: web.navigatorStandalone,
    splashDismissedFlag: web.splashDismissedFlag,
    splashDomPresent: web.splashDomPresent,
    splashDismissedClass: web.splashDismissedClass,
    serviceWorkerControlled: web.serviceWorkerControlled,
    serviceWorkerRegistrations: web.serviceWorkerRegistrations,
    cacheStorageAvailable: web.cacheStorageAvailable,
    cacheNames: web.cacheNames,
    historyLength: web.historyLength,
    navigationType: web.navigationType,
    bootstrapCount: web.bootstrapCount,
    lastPageshowPersisted: web.lastPageshowPersisted,
    lastNavEvents: web.lastNavEvents,
    userAgentBrief: web.userAgentBrief,
    collectedAtIso: clock().toUtc().toIso8601String(),
  );
}
