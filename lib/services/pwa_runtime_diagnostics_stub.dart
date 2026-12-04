import 'pwa_runtime_diagnostics.dart';

void installPwaRuntimeDiagnosticsProbe() {}

Future<PwaWebDiagnosticsBits> collectPwaWebDiagnostics() async {
  return const PwaWebDiagnosticsBits(
    isStandalone: false,
    isIosWeb: false,
    displayModeStandalone: false,
    navigatorStandalone: false,
    splashDismissedFlag: false,
    splashDomPresent: false,
    splashDismissedClass: false,
    serviceWorkerControlled: false,
    serviceWorkerRegistrations: 0,
    cacheStorageAvailable: false,
    cacheNames: <String>[],
    historyLength: 0,
    navigationType: 'vm-stub',
    bootstrapCount: 0,
    lastPageshowPersisted: 'unknown',
    lastNavEvents: '',
    userAgentBrief: 'vm-stub',
  );
}
