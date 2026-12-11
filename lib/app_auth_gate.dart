import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'pages/admin_home_page.dart';
import 'pages/home_page.dart';
import 'pages/welcome_page.dart';
import 'repositories/student_auth_registry.dart';
import 'services/app_auth_bootstrap.dart';
import 'services/auth_callback_location.dart';
import 'services/auth_flow_state.dart';
import 'services/auth_gate_bootstrap.dart';
import 'services/auth_logout_navigation.dart';
import 'services/auth_password_setup.dart';
import 'services/demo_student_enrollment.dart';
import 'services/html_splash_lifecycle.dart';
import 'services/liana_url_strategy.dart';
import 'services/staff_access_service.dart';
import 'services/startup_diagnostics.dart';
import 'services/student_session_resume.dart';
import 'utils/admin_access_utils.dart';
import 'widgets/startup_visual_shell.dart';
import 'widgets/welcome_asset_hints.dart';

/// Root dell’app: Welcome se non autenticato, altrimenti Home o Admin.
/// Dopo login/registrazione le pagine fanno solo `Navigator.pop` e questo widget si aggiorna.
class AppAuthGate extends StatefulWidget {
  const AppAuthGate({
    super.key,
    @visibleForTesting this.heroWarmupOverride,
  });

  /// FRONT.8 test hook: bypassa [precacheImage] (fake-async / VM).
  @visibleForTesting
  final Future<void> Function(BuildContext context)? heroWarmupOverride;

  @override
  State<AppAuthGate> createState() => _AppAuthGateState();
}

class _AppAuthGateState extends State<AppAuthGate> {
  bool _bootstrapping = true;
  bool _authComplete = false;
  bool _heroWarmupComplete = false;
  bool _heroWarmupStarted = false;
  bool _profileRecoveryScheduled = false;
  bool _profileRecoveryExhausted = false;
  bool _recoveryRouteOpen = false;
  bool _incompleteInviteLink = false;
  StreamSubscription<AuthState>? _authSub;
  VoidCallback? _studentListener;
  VoidCallback? _staffListener;
  VoidCallback? _registrationListener;
  VoidCallback? _deviceLoginListener;
  VoidCallback? _recoveryListener;

  @override
  void initState() {
    super.initState();
    _studentListener = () {
      if (mounted) setState(() {});
    };
    _staffListener = () {
      if (mounted) setState(() {});
    };
    _registrationListener = () {
      if (mounted) setState(() {});
    };
    _deviceLoginListener = () {
      if (mounted) setState(() {});
    };
    _recoveryListener = () {
      if (mounted) setState(() {});
      if (passwordRecoveryInProgress.value) {
        _schedulePasswordSetupRoute();
      }
    };
    studentSession.addListener(_studentListener!);
    staffAccessNotifier.addListener(_staffListener!);
    registrationInProgress.addListener(_registrationListener!);
    deviceLoginInProgress.addListener(_deviceLoginListener!);
    passwordRecoveryInProgress.addListener(_recoveryListener!);

    if (SupabaseConfig.isConfigured) {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.signedOut ||
            data.event == AuthChangeEvent.signedIn ||
            data.event == AuthChangeEvent.tokenRefreshed ||
            data.event == AuthChangeEvent.passwordRecovery) {
          _profileRecoveryExhausted = false;
        }
        if (_shouldOpenPasswordSetup(data)) {
          passwordRecoveryInProgress.value = true;
          _schedulePasswordSetupRoute();
        }
        if (data.event == AuthChangeEvent.signedIn) {
          syncLianaHistoryAuthenticatedShell(true);
        } else if (data.event == AuthChangeEvent.signedOut) {
          syncLianaHistoryAuthenticatedShell(false);
        }
        if (mounted) setState(() {});
      });
    }

    if (passwordRecoveryInProgress.value) {
      _schedulePasswordSetupRoute();
    }

    unawaited(_runAuthBootstrap());
  }

  /// Recovery classico **oppure** invito/signup: stesso schermo password.
  bool _shouldOpenPasswordSetup(AuthState data) {
    if (data.event == AuthChangeEvent.passwordRecovery) {
      return true;
    }
    if (data.session == null) {
      return false;
    }
    if (passwordRecoveryInProgress.value) {
      return true;
    }
    if (!kIsWeb) {
      return false;
    }
    final loc = readBrowserAuthLocation();
    final hash = loc.hash.isNotEmpty
        ? loc.hash
        : (Uri.base.fragment.isEmpty ? '' : '#${Uri.base.fragment}');
    final search = loc.search.isNotEmpty
        ? loc.search
        : (Uri.base.hasQuery ? '?${Uri.base.query}' : '');
    return uriIndicatesPasswordSetup(hash: hash, search: search);
  }

  void _schedulePasswordSetupRoute() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _recoveryRouteOpen) return;
      if (!passwordRecoveryInProgress.value) return;
      final session = SupabaseConfig.isConfigured
          ? Supabase.instance.client.auth.currentSession
          : null;
      if (session == null) {
        return;
      }
      _recoveryRouteOpen = true;
      final nav = Navigator.of(context, rootNavigator: true);
      nav.pushNamed('/set-new-password').whenComplete(() {
        _recoveryRouteOpen = false;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_heroWarmupStarted) return;
    _heroWarmupStarted = true;
    unawaited(_runHeroWarmup());
  }

  Future<void> _runAuthBootstrap() async {
    try {
      // Spostato da main(): runApp non attende più Auth, ma i listener staff
      // e il restore sessione restano obbligatori prima dello sblocco gate.
      await bootstrapAppAuth();
      await _finalizeAuthBootstrap();
    } catch (_) {
      // Auth bootstrap best-effort: gate procede comunque dopo authComplete.
    }
    if (!mounted) return;
    setState(() {
      _authComplete = true;
      _applyBootstrapGate();
    });
  }

  Future<void> _runHeroWarmup() async {
    StartupDiagnostics.log('HERO_WARMUP start');
    try {
      final override = widget.heroWarmupOverride;
      if (override != null) {
        await override(context);
      } else {
        await precacheImage(
          WelcomeAssetHints.heroProvider(context),
          context,
        ).timeout(const Duration(seconds: 12));
      }
    } catch (_) {
      // Decode fallito/timeout: Welcome ha ColoredBox + errorBuilder.
    }
    if (!mounted) return;
    StartupDiagnostics.log('HERO_WARMUP ready');
    setState(() {
      _heroWarmupComplete = true;
      _applyBootstrapGate();
    });
  }

  void _applyBootstrapGate() {
    if (!isAuthGateReady(
      authComplete: _authComplete,
      heroWarmupComplete: _heroWarmupComplete,
    )) {
      return;
    }
    if (!_bootstrapping) return;
    _bootstrapping = false;
    if (!SupabaseConfig.isConfigured ||
        Supabase.instance.client.auth.currentUser == null) {
      StartupDiagnostics.log('AUTH gateWelcome');
    }
  }

  Future<void> _finalizeAuthBootstrap() async {
    if (!SupabaseConfig.isConfigured) {
      return;
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      await refreshSupabaseSessionIfExpired();
      await refreshStaffAccess();
      if (!mounted) return;
      if (studentSession.value == null && !passwordRecoveryInProgress.value) {
        await studentAuthRepository.restoreSessionIfAvailable();
        if (!mounted) return;
        await refreshStaffAccess();
        if (!mounted) return;
      }
      final snap = staffAccessNotifier.value;
      final email = user.email;
      final hasStudent = studentSession.value != null;
      final hasStaff = snap.staffRole != null;
      final privileged = AdminAccessUtils.isPrivilegedEmail(email);
      if (!hasStudent && !hasStaff && !privileged) {
        if (registrationInProgress.value ||
            deviceLoginInProgress.value ||
            passwordRecoveryInProgress.value) {
          debugPrint(
            '[AUTH gate] bootstrap: login/registrazione/recovery in corso, nessun logout forzato',
          );
        } else {
          debugPrint(
            '[AUTH gate] bootstrap: JWT senza profilo ancora — defer recovery',
          );
          await StudentSessionResume.recoverAfterForeground(
            forceProfileReload: true,
          );
        }
      }
      if (passwordRecoveryInProgress.value &&
          Supabase.instance.client.auth.currentSession != null) {
        _schedulePasswordSetupRoute();
      }
      return;
    }

    if (kIsWeb) {
      final loc = readBrowserAuthLocation();
      final hash = loc.hash.isNotEmpty
          ? loc.hash
          : (Uri.base.fragment.isEmpty ? '' : '#${Uri.base.fragment}');
      final search = loc.search.isNotEmpty
          ? loc.search
          : (Uri.base.hasQuery ? '?${Uri.base.query}' : '');
      final pending = peekPasswordSetupPendingFlag();
      final incomplete = uriHasIncompletePasswordSetupLink(
            hash: hash,
            search: search,
          ) ||
          (pending && !hasAuthSessionPayload(hash: hash, search: search));
      if (incomplete) {
        consumePasswordSetupPendingFlag();
        _incompleteInviteLink = true;
        passwordRecoveryInProgress.value = false;
      }
    }
  }

  Future<void> _recoverMissingProfile() async {
    if (_profileRecoveryScheduled) return;
    if (passwordRecoveryInProgress.value) return;
    _profileRecoveryScheduled = true;
    try {
      final ok = await StudentSessionResume.recoverAfterForeground(
        forceProfileReload: true,
      );
      if (!mounted) return;
      final user = Supabase.instance.client.auth.currentUser;
      final hasStudent = studentSession.value != null;
      final hasStaff = staffAccessNotifier.value.staffRole != null;
      final privileged = AdminAccessUtils.isPrivilegedEmail(user?.email);
      if (user == null) {
        setState(() {});
        return;
      }
      if (hasStudent ||
          hasStaff ||
          privileged ||
          ok ||
          passwordRecoveryInProgress.value) {
        setState(() {
          _profileRecoveryExhausted = false;
        });
        return;
      }
      debugPrint(
        '[AUTH gate] recovery esaurita: logout (nessun profilo studente/staff)',
      );
      setState(() => _profileRecoveryExhausted = true);
      await signOutAndReturnToWelcome();
    } finally {
      _profileRecoveryScheduled = false;
      if (mounted) setState(() {});
    }
  }

  Widget _accessRestoringScaffold() {
    _scheduleAppSurfaceReady();
    return const Scaffold(
      backgroundColor: Color(0xFFF7F3ED),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              'Ripristino accesso…',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'Stiamo recuperando la tua sessione',
              style: TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _authSub?.cancel();
    if (_studentListener != null) {
      studentSession.removeListener(_studentListener!);
    }
    if (_staffListener != null) {
      staffAccessNotifier.removeListener(_staffListener!);
    }
    if (_registrationListener != null) {
      registrationInProgress.removeListener(_registrationListener!);
    }
    if (_deviceLoginListener != null) {
      deviceLoginInProgress.removeListener(_deviceLoginListener!);
    }
    if (_recoveryListener != null) {
      passwordRecoveryInProgress.removeListener(_recoveryListener!);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_bootstrapping) {
      return const StartupVisualShell();
    }

    if (!SupabaseConfig.isConfigured) {
      return const WelcomePage();
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (_incompleteInviteLink) {
        return const _IncompleteInviteLinkPage();
      }
      return const WelcomePage();
    }

    // Recovery/invito: non montare Home sotto SetNewPassword.
    if (passwordRecoveryInProgress.value) {
      _scheduleAppSurfaceReady();
      _schedulePasswordSetupRoute();
      return const Scaffold(
        backgroundColor: Color(0xFFF7F3ED),
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final email = user.email;
    final hasStudent = studentSession.value != null;
    final snap = staffAccessNotifier.value;
    final hasStaff = snap.staffRole != null;
    final privileged = AdminAccessUtils.isPrivilegedEmail(email);

    if (hasStudent) {
      final admin = AdminAccessUtils.isSchoolAdmin(
        email: email,
        staffRole: snap.staffRole,
      );
      _scheduleAppSurfaceReady();
      return admin ? const AdminHomePage() : const HomePage();
    }

    if (snap.isLoading ||
        registrationInProgress.value ||
        deviceLoginInProgress.value ||
        StudentSessionResume.isRecovering ||
        _profileRecoveryScheduled) {
      return _accessRestoringScaffold();
    }

    if (!hasStaff && !privileged) {
      if (!_profileRecoveryExhausted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_recoverMissingProfile());
        });
        return _accessRestoringScaffold();
      }
      debugPrint(
        '[AUTH gate] JWT senza accesso studente/staff dopo recovery — Welcome',
      );
      return const WelcomePage();
    }

    final admin = AdminAccessUtils.isSchoolAdmin(
      email: email,
      staffRole: snap.staffRole,
    );
    _scheduleAppSurfaceReady();
    return admin ? const AdminHomePage() : const HomePage();
  }

  void _scheduleAppSurfaceReady() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      HtmlSplashLifecycle.markAppSurfaceReady();
    });
  }
}

/// Link invito/recovery aperto senza sessione Auth (token assenti/strippati).
class _IncompleteInviteLinkPage extends StatelessWidget {
  const _IncompleteInviteLinkPage();

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      HtmlSplashLifecycle.markAppSurfaceReady();
    });
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: const Color(0xFFF3EFE6),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Link di impostazione password non completato',
                textAlign: TextAlign.center,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Il collegamento dall’email non ha portato una sessione valida '
                'in questo browser (succede spesso aprendo il messaggio '
                'dall’app Mail su iPhone).\n\n'
                'Apri di nuovo il link in Safari, usa «Password dimenticata?» '
                'qui sotto, oppure chiedi in segreteria un nuovo invio.',
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pushNamed('/login');
                },
                child: const Text('Vai ad Accedi'),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () {
                  Navigator.of(context).pushNamed('/forgot-password');
                },
                child: const Text('Password dimenticata?'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
