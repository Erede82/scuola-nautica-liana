import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../repositories/student_auth_registry.dart';
import 'device_login_auth_error.dart';
import 'device_login_pc_session_guard.dart';
import 'liana_url_strategy.dart';
import 'staff_access_service.dart';
import 'startup_diagnostics.dart';

/// Avvio sessione: JWT aggiornato se scaduto, poi ripristino profilo studente, poi permessi staff.
///
/// Ordine fisso per evitare race: dopo [Supabase.initialize], [recoverSession] del package
/// può essere ancora in corso; con access token scaduto le letture DB falliscono senza
/// un refresh esplicito. Poi [StudentAuthRepository.restoreSessionIfAvailable],
/// infine [initializeStaffAccess].
Future<void> bootstrapAppAuth() async {
  StartupDiagnostics.log('AUTH bootstrapStart');
  if (!SupabaseConfig.isConfigured) {
    // Anonimo / offline: niente lavoro Auth. Welcome può partire subito.
    StartupDiagnostics.log('AUTH bootstrapComplete');
    return;
  }
  await refreshSupabaseSessionIfExpired();
  await studentAuthRepository.restoreSessionIfAvailable();
  // Listener + snapshot: su cold start anonimo resolve è immediato (no role).
  await initializeStaffAccess();
  // PWA iOS: replace-only history solo con sessione autenticata.
  syncLianaHistoryAuthenticatedShell(
    Supabase.instance.client.auth.currentSession != null,
  );
  StartupDiagnostics.log('AUTH bootstrapComplete');
}

/// Se la sessione locale ha JWT scaduto, rinfresca prima delle query protette.
///
/// Chiamare dopo [Supabase.initialize]: il package avvia [recoverSession] in background
/// senza attendere; senza refresh esplicito le letture iniziali possono fallire.
Future<void> refreshSupabaseSessionIfExpired() async {
  if (!SupabaseConfig.isConfigured) return;
  final auth = Supabase.instance.client.auth;
  final session = auth.currentSession;
  if (session == null) return;
  if (!session.isExpired) return;
  try {
    await auth.refreshSession();
  } catch (e, st) {
    debugPrint('[AUTH bootstrap] refreshSession: $e\n$st');
    // PC revocato: Auth Hook può far tornare HTTP 500. Fail-closed → logout.
    if (DeviceLoginPcSessionGuard.instance.isArmed &&
        shouldForceLogoutOnAuthError(e)) {
      await DeviceLoginPcSessionGuard.instance.forceLogout(
        'Sessione non più valida (refresh negato).',
      );
    }
  }
}
