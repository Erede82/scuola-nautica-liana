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

  static Future<bool>? _active;

  /// Esito ultimo recupero (test / diagnostica senza segreti).
  @visibleForTesting
  static String? lastOutcome;

  /// True se un recupero profilo è in corso (gate: mostra loading, no login).
  static bool get isRecovering => _active != null;

  /// `true` se la sessione Auth va tenuta.
  ///
  /// Assenza confermata (`studentProfileRestored == false`, niente studente,
  /// niente staff, lettura staff riuscita) → `false`: il gate può fare logout.
  /// Lettura fallita o ruolo staff non risolto → `true`: non distruggere il JWT.
  @visibleForTesting
  static bool shouldKeepAuthSession({
    required bool? studentProfileRestored,
    required bool hasStudent,
    required bool hasStaff,
    required bool hasAuthUser,
    required bool staffLookupFailed,
  }) {
    if (!hasAuthUser || hasStudent || hasStaff) return true;
    if (studentProfileRestored == false && !staffLookupFailed) return false;
    return true;
  }

  /// Soft-resume: refresh JWT se scaduto + idrata profilo se manca.
  ///
  /// Ritorna `true` se c’è una sessione Auth valida e (studente o staff)
  /// disponibile, oppure se Auth è assente (ospite), oppure se la lettura non
  /// ha confermato l'assenza. `false` solo se Auth c’è, la riga studente
  /// manca in modo confermato e non risulta alcun ruolo staff.
  static Future<bool> recoverAfterForeground({
    bool forceProfileReload = false,
  }) {
    // Sessione PC QR: lascia al guard (revoca/idle/touch), anche offline.
    if (DeviceLoginPcSessionGuard.instance.isQrPcSession) {
      lastOutcome = 'pc_session_skip';
      return Future<bool>.value(true);
    }
    if (!SupabaseConfig.isConfigured) {
      lastOutcome = 'unconfigured';
      return Future<bool>.value(true);
    }
    final active = _active;
    if (active != null) {
      lastOutcome = 'already_in_flight';
      return active;
    }

    late final Future<bool> run;
    run = _recover(forceProfileReload: forceProfileReload).whenComplete(() {
      if (identical(_active, run)) _active = null;
    });
    _active = run;
    return run;
  }

  static Future<bool> _recover({required bool forceProfileReload}) async {
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final auth = Supabase.instance.client.auth;
      final session = auth.currentSession;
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
          // Rete: non dichiarare il profilo assente (il gate farebbe logout).
          // Refresh token rifiutato: il JWT locale non è più recuperabile.
          lastOutcome = 'refresh_failed';
          if (refreshTokenRejected(e)) {
            return studentSession.value != null ||
                staffAccessNotifier.value.staffRole != null;
          }
          return true;
        }
      }

      final needProfile = forceProfileReload || studentSession.value == null;
      bool? restored;
      if (needProfile) {
        try {
          restored = await studentAuthRepository.restoreSessionIfAvailable();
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
          return _keep(
            studentProfileRestored: null,
            authUser: auth.currentUser != null,
          );
        }
        if (restored == false) {
          await refreshStaffAccess();
          final keep = _keep(
            studentProfileRestored: false,
            authUser: auth.currentUser != null,
          );
          lastOutcome = _outcome(keep);
          return keep;
        }
        // Lettura non confermata e profilo ancora vuoto: ritenta.
        // Non è un'assenza (quella è `false`) e non deve diventare logout.
        if (restored == null && studentSession.value == null) {
          if (attempt < maxAttempts) {
            await Future<void>.delayed(retryDelay);
            continue;
          }
        }
      }

      await refreshStaffAccess();
      final keep = _keep(
        studentProfileRestored: restored,
        authUser: auth.currentUser != null,
      );
      lastOutcome = _outcome(keep);
      return keep;
    }
    lastOutcome = 'exhausted';
    return false;
  }

  static String _outcome(bool keep) {
    if (!keep) return 'profile_missing';
    final hasProfile =
        studentSession.value != null ||
        staffAccessNotifier.value.staffRole != null;
    if (hasProfile || Supabase.instance.client.auth.currentUser == null) {
      return 'recovered';
    }
    return 'profile_unconfirmed';
  }

  @visibleForTesting
  static bool refreshTokenRejected(Object error) {
    final s = error.toString().toLowerCase();
    return s.contains('refresh_token_not_found') ||
        s.contains('invalid refresh') ||
        s.contains('invalid_grant') ||
        s.contains('invalid_refresh');
  }

  static bool _keep({
    required bool? studentProfileRestored,
    required bool authUser,
  }) {
    final staff = staffAccessNotifier.value;
    return shouldKeepAuthSession(
      studentProfileRestored: studentProfileRestored,
      hasStudent: studentSession.value != null,
      hasStaff: staff.staffRole != null,
      hasAuthUser: authUser,
      staffLookupFailed: staff.lastError != null,
    );
  }
}
