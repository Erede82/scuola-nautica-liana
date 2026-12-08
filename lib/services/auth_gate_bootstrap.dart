import 'package:flutter/foundation.dart';

/// Coordina il gate auth prima di lasciare lo StartupShell.
///
/// La Welcome pubblica non deve restare bloccata dal warmup della hero:
/// la sicurezza dipende dal bootstrap auth, non dal precache immagine.
bool isAuthGateReady({
  required bool authComplete,
  required bool heroWarmupComplete,
}) {
  return authComplete;
}

/// Future paralleli: entrambi devono completare prima del gate ready.
@visibleForTesting
Future<void> waitAuthGateBootstrap({
  required Future<void> authBootstrap,
  required Future<void> heroWarmup,
}) {
  return Future.wait<void>([authBootstrap, heroWarmup]);
}
