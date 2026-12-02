import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../repositories/student_auth_registry.dart';
import 'device_login_pc_session_guard.dart';
import 'demo_student_enrollment.dart';
import 'staff_access_service.dart';

/// Ripristino sicuro sessione **personale** (iPhone / Safari / PWA) dopo
/// standby, background o sospensione JS.
///
/// Non tocca i timeout/revoca della sessione PC QR ([DeviceLoginPcSessionGuard]).
/// Non forza logout su errori di rete temporanei.
abstract final class StudentSessionResume {
  static const Duration retryDelay = Duration(seconds: 2);
  static const int maxAttempts = 3;

  static bool _inFlight = false;

  /// Esito ultimo recupero (test / diagnostica senza segreti).
  @visibleForTesting
  static String? lastOutcome;

  /// True se un recupero profilo è in corso (gate: mostra loading, no login).
  static bool get isRecovering => _inFlight;

  /// Soft-resume: refresh JWT se scaduto + idrata profilo se manca.
  ///
  /// Ritorna `true` se c’è una sessione Auth valida e (studente o staff)
  /// disponibile, oppure se Auth è assente (ospite). `false` solo se Auth
  /// c’è ma il profilo non è recuperabile dopo i retry (caso raro).
  static Future<bool> recoverAfterForeground({
    bool forceProfileReload = false,
  }) async {
    // Sessione PC QR: lascia al guard (revoca/idle/touch), anche offline.
    if (DeviceLoginPcSessionGuard.instance.isQrPcSession) {
      lastOutcome = 'pc_session_skip';
      return true;
    }
    if (!SupabaseConfig.isConfigured) {
      lastOutcome = 'unconfigured';
      return true;
    }
    if (_inFlight) {
      lastOutcome = 'already_in_flight';
      return studentSession.value != null ||
          staffAccessNotifier.value.staffRole != null ||
          Supabase.instance.client.auth.currentUser == null;
    }

    _inFlight = true;
    try {
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        final auth = Supabase.instance.client.auth;
        var session = auth.currentSession;
        if (session == null) {
          lastOutcome = 'no_auth_session';
          return true; // Welcome legittima
        }

        if (session.isExpired) {
          try {
            await auth.refreshSession();
          } catch (e) {
            debugPrint(
              '[AUTH resume] refresh attempt=$attempt failed: '
              '${e.runtimeType}',
            );
            if (attempt < maxAttempts) {
              await Future<void>.delayed(retryDelay);
              continue;
            }
            // Token scaduto e refresh fallito: non firmare logout aggressivo qui;
            // lascia che Auth emetta signedOut se il refresh token è morto.
            lastOutcome = 'refresh_failed';
            return auth.currentSession != null &&
                (studentSession.value != null ||
                    staffAccessNotifier.value.staffRole != null);
          }
        }

        final needProfile =
            forceProfileReload || studentSession.value == null;
        if (needProfile) {
          try {
            await studentAuthRepository.restoreSessionIfAvailable();
          } catch (e) {
            debugPrint(
              '[AUTH resume] restore attempt=$attempt failed: '
              '${e.runtimeType}',
            );
            if (attempt < maxAttempts) {
              await Future<void>.delayed(retryDelay);
              continue;
            }
            lastOutcome = 'restore_failed';
            await refreshStaffAccess();
            return studentSession.value != null ||
                staffAccessNotifier.value.staffRole != null;
          }
        }

        await refreshStaffAccess();
        final ok = studentSession.value != null ||
            staffAccessNotifier.value.staffRole != null ||
            auth.currentUser == null;
        lastOutcome = ok ? 'recovered' : 'profile_missing';
        return ok || auth.currentSession != null;
      }
      lastOutcome = 'exhausted';
      return false;
    } finally {
      _inFlight = false;
    }
  }
}
