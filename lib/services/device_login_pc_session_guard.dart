import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/device_login/device_login_inactivity_dialog.dart';
import 'auth_logout_navigation.dart';
import 'device_login_admin_edge_client.dart';
import 'device_login_edge_client.dart';

/// Controlli post-login **desktop web**: inattività 4/5, revoca QR, poll.
///
/// - QR-PC (`pcSessionId`): idle + revoke Edge + predicato/Hook.
/// - Login email/password desktop: idle **locale** (signOut browser).
/// - iPhone / PWA iOS: **non** arma.
///
/// Attività che resetta il timer: solo interazione puntatore
/// ([SchoolPcSessionChrome] `onPointerDown` / `onPointerSignal`) e
/// «Continua a studiare». Non resettano: poll revoca, heartbeat, refresh JWT,
/// timer UI, autosave quiz, permanenza pagina aperta.
///
/// L’avviso usa il navigator root (non il BuildContext della pagina QR):
/// dopo AccediDaPc → Home il context della pagina è smontato e il chrome
/// sta sopra il Navigator in [MaterialApp.builder].
class DeviceLoginPcSessionGuard extends ChangeNotifier
    with WidgetsBindingObserver {
  DeviceLoginPcSessionGuard._();
  static final DeviceLoginPcSessionGuard instance =
      DeviceLoginPcSessionGuard._();

  static const Duration defaultInactivity = Duration(minutes: 5);
  /// Avviso a (inactivity − warningBefore) = 4 minuti con i default.
  static const Duration defaultWarningBefore = Duration(minutes: 1);
  static const Duration revokePollInterval = Duration(seconds: 8);
  static const Duration serverTouchMinInterval = Duration(seconds: 25);
  /// Evita cancel/recreate timer e write prefs a ogni pointer (Safari iPhone).
  static const Duration activityRescheduleMinInterval = Duration(
    milliseconds: 400,
  );
  static const Duration activityPersistMinInterval = Duration(seconds: 2);
  static const int pollFailLimit = 3;
  static const String _activityPrefsKey = 'liana_pc_qr_last_activity_ms';

  String? pcSessionId;
  String? sessionMode;
  /// `student` (default) | `admin` — seleziona Edge touch/revoke.
  String audience = 'student';
  DateTime? expiresAt;
  Duration inactivityTimeout = defaultInactivity;
  Duration warningBeforeLogout = defaultWarningBefore;

  /// Override test / UI esterna. Se null, dialog via navigator root.
  VoidCallback? onInactivityWarning;

  Timer? _inactivity;
  Timer? _warning;
  Timer? _ttl;
  Timer? _revokePoll;
  DateTime _lastActivity = DateTime.now();
  DateTime? _lastServerTouch;
  DateTime? _lastActivityReschedule;
  DateTime? _lastActivityPersist;
  bool _armed = false;
  bool _localDesktopIdle = false;
  bool _loggingOut = false;
  bool _warningShown = false;
  bool _warningDialogOpen = false;
  int _pollFailures = 0;

  bool get isArmed => _armed;

  /// Legacy: modalità kiosk sperimentale (non più nel percorso operativo).
  bool get isSchoolKiosk => sessionMode == 'school_kiosk';

  /// Sessione QR-PC con idle + revoca server.
  bool get isQrPcSession =>
      _armed && pcSessionId != null && pcSessionId!.isNotEmpty;

  /// Idle desktop senza riga PC (email/password).
  bool get isLocalDesktopIdle => _armed && _localDesktopIdle;

  /// Web desktop (non iPhone PWA).
  static bool get isDesktopWebIdleTarget {
    if (!kIsWeb) return false;
    if (defaultTargetPlatform == TargetPlatform.iOS) return false;
    return true;
  }

  Duration get _warningDelay {
    final d = inactivityTimeout - warningBeforeLogout;
    return d.isNegative ? Duration.zero : d;
  }

  void arm({
    required String? pcSessionId,
    required String? sessionMode,
    DateTime? expiresAt,
    Duration? inactivityTimeout,
    Duration? warningBeforeLogout,
    VoidCallback? onInactivityWarning,
    String audience = 'student',
  }) {
    disarm();
    this.pcSessionId = pcSessionId;
    this.sessionMode = sessionMode;
    this.audience = audience == 'admin' ? 'admin' : 'student';
    this.expiresAt = expiresAt;
    this.inactivityTimeout = inactivityTimeout ?? defaultInactivity;
    this.warningBeforeLogout = warningBeforeLogout ?? defaultWarningBefore;
    // Non legare il dialog al context della pagina QR (verrà smontata).
    this.onInactivityWarning = onInactivityWarning;
    _lastActivity = DateTime.now();
    _warningShown = false;
    _warningDialogOpen = false;
    _pollFailures = 0;
    _localDesktopIdle = false;
    _armed = pcSessionId != null && pcSessionId.isNotEmpty;
    if (!_armed) {
      notifyListeners();
      return;
    }

    WidgetsBinding.instance.addObserver(this);
    unawaited(_persistActivity());
    _scheduleTtl();
    _scheduleInactivity();
    _startRevokePoll();
    notifyListeners();
  }

  /// Idle 4/5 su login tradizionale desktop web. Nessuna revoca Edge.
  void armLocalDesktopIdle({
    Duration? inactivityTimeout,
    Duration? warningBeforeLogout,
    VoidCallback? onInactivityWarning,
  }) {
    if (!isDesktopWebIdleTarget) return;
    if (isQrPcSession) return;
    disarm();
    pcSessionId = null;
    sessionMode = 'email_password_desktop';
    expiresAt = null;
    this.inactivityTimeout = inactivityTimeout ?? defaultInactivity;
    this.warningBeforeLogout = warningBeforeLogout ?? defaultWarningBefore;
    this.onInactivityWarning = onInactivityWarning;
    _lastActivity = DateTime.now();
    _warningShown = false;
    _warningDialogOpen = false;
    _pollFailures = 0;
    _localDesktopIdle = true;
    _armed = true;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_persistActivity());
    _scheduleInactivity();
    notifyListeners();
  }

  /// Desktop web autenticato senza QR: arma idle locale.
  void ensureDesktopIdleIfNeeded() {
    if (!isDesktopWebIdleTarget) return;
    if (_armed) return;
    try {
      if (Supabase.instance.client.auth.currentSession == null) return;
    } catch (_) {
      return;
    }
    armLocalDesktopIdle();
  }

  void disarm() {
    if (_armed) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
    }
    final wasArmed = _armed;
    _armed = false;
    _localDesktopIdle = false;
    _inactivity?.cancel();
    _warning?.cancel();
    _ttl?.cancel();
    _revokePoll?.cancel();
    _inactivity = null;
    _warning = null;
    _ttl = null;
    _revokePoll = null;
    pcSessionId = null;
    sessionMode = null;
    audience = 'student';
    expiresAt = null;
    onInactivityWarning = null;
    _warningShown = false;
    _warningDialogOpen = false;
    _lastServerTouch = null;
    _pollFailures = 0;
    if (wasArmed) notifyListeners();
  }

  void noteActivity({bool forceServerTouch = false}) {
    if (!_armed) return;
    final now = DateTime.now();
    _lastActivity = now;
    _warningShown = false;
    final lastSchedule = _lastActivityReschedule;
    if (forceServerTouch ||
        lastSchedule == null ||
        now.difference(lastSchedule) >= activityRescheduleMinInterval) {
      _lastActivityReschedule = now;
      _scheduleInactivity();
    }
    final lastPersist = _lastActivityPersist;
    if (forceServerTouch ||
        lastPersist == null ||
        now.difference(lastPersist) >= activityPersistMinInterval) {
      _lastActivityPersist = now;
      unawaited(_persistActivity());
    }
    unawaited(_touchServer(force: forceServerTouch));
  }

  Future<void> _persistActivity() async {
    if (!_armed) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_activityPrefsKey, _lastActivity.millisecondsSinceEpoch);
    } catch (_) {}
  }

  Future<DateTime> _effectiveLastActivity() async {
    var latest = _lastActivity;
    try {
      final p = await SharedPreferences.getInstance();
      final ms = p.getInt(_activityPrefsKey);
      if (ms != null) {
        final shared = DateTime.fromMillisecondsSinceEpoch(ms);
        if (shared.isAfter(latest)) latest = shared;
      }
    } catch (_) {}
    return latest;
  }

  Future<bool> _touchPc(String id) {
    if (audience == 'admin') {
      return DeviceLoginAdminEdgeClient().touchPcSession(id);
    }
    return DeviceLoginEdgeClient().touchPcSession(id);
  }

  Future<bool> _isPcActive(String id) {
    if (audience == 'admin') {
      return DeviceLoginAdminEdgeClient().isPcSessionActive(id);
    }
    return DeviceLoginEdgeClient().isPcSessionActive(id);
  }

  Future<void> _revokePc(String id) {
    if (audience == 'admin') {
      return DeviceLoginAdminEdgeClient().revokePcSession(id);
    }
    return DeviceLoginEdgeClient().revokePcSession(id);
  }

  /// «Continua a studiare» / continua lavoro: touch server se QR.
  Future<void> continueStudying() async {
    if (!_armed) return;
    final id = pcSessionId;
    if (id != null && id.isNotEmpty) {
      final ok = await _touchPc(id);
      if (!ok) {
        final active = await _isPcActive(id);
        if (!active) {
          await forceLogout(
            'Sessione non più valida. Accedi di nuovo con il QR.',
            revokeServer: false,
          );
          return;
        }
      }
      noteActivity(forceServerTouch: false);
      _lastServerTouch = DateTime.now();
      return;
    }
    noteActivity(forceServerTouch: false);
  }

  Future<void> _touchServer({required bool force}) async {
    final id = pcSessionId;
    if (!_armed || id == null || id.isEmpty) return;
    final last = _lastServerTouch;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < serverTouchMinInterval) {
      return;
    }
    _lastServerTouch = DateTime.now();
    try {
      final ok = await _touchPc(id);
      if (!ok && force) {
        await _checkRevoke(id);
      }
    } catch (e) {
      debugPrint('device-login touch: $e');
    }
  }

  Future<void> terminateSession({String reason = 'Sessione terminata.'}) {
    return forceLogout(reason, revokeServer: true);
  }

  void _scheduleTtl() {
    _ttl?.cancel();
    final exp = expiresAt;
    if (exp == null) return;
    final remaining = exp.difference(DateTime.now());
    if (remaining <= Duration.zero) {
      unawaited(forceLogout('Sessione computer scaduta.'));
      return;
    }
    _ttl = Timer(remaining, () {
      unawaited(forceLogout('Sessione computer scaduta.'));
    });
  }

  void _scheduleInactivity() {
    _inactivity?.cancel();
    _warning?.cancel();
    if (!_armed) return;

    // I timer partono da noteActivity/_scheduleInactivity: se scattano, non c’è
    // stata attività nel frattempo (noteActivity cancella e riprogramma).
    // Non ricalcolare idle con DateTime.now() (rompe i test FakeAsync e non serve).
    final warnAfter = _warningDelay;
    if (!_warningShown && !_warningDialogOpen && warnAfter > Duration.zero) {
      _warning = Timer(warnAfter, () {
        if (!_armed || _warningShown || _warningDialogOpen) return;
        unawaited(_emitInactivityWarning());
      });
    }

    // Logout a inactivityTimeout dall’ultima attività (non dall’avviso).
    _inactivity = Timer(inactivityTimeout, () {
      unawaited(() async {
        if (!_armed) return;
        // Multi-tab: riprogramma solo se un’altra scheda ha aggiornato i prefs
        // *dopo* la nostra ultima attività (non usare DateTime.now(): rompe FakeAsync).
        final last = await _effectiveLastActivity();
        if (last.isAfter(_lastActivity)) {
          _lastActivity = last;
          _scheduleInactivity();
          return;
        }
        await forceLogout(
          'Disconnessione per inattività.',
          revokeServer: true,
        );
      }());
    });
  }

  Future<void> _emitInactivityWarning() async {
    if (!_armed || _warningDialogOpen) return;
    _warningShown = true;
    _warningDialogOpen = true;

    // Override test: callback sincrona senza dialog.
    final override = onInactivityWarning;
    if (override != null) {
      try {
        override();
      } finally {
        _warningDialogOpen = false;
      }
      return;
    }

    try {
      final cont = await showDeviceLoginInactivityDialog();
      if (!_armed) return;
      if (cont == true) {
        await continueStudying();
      } else if (cont == false) {
        await terminateSession(reason: 'Esci (avviso inattività)');
      }
      // cont == null: dialog non mostrabile → lascia correre il timer logout.
    } finally {
      _warningDialogOpen = false;
    }
  }

  void _startRevokePoll() {
    _revokePoll?.cancel();
    final id = pcSessionId;
    if (id == null) return;
    _revokePoll = Timer.periodic(revokePollInterval, (_) async {
      await _checkRevoke(id);
    });
  }

  Future<void> _checkRevoke(String id) async {
    try {
      final active = await _isPcActive(id);
      _pollFailures = 0;
      if (!active) {
        await forceLogout(
          'Sessione revocata dal telefono.',
          revokeServer: false,
        );
      }
    } catch (e) {
      debugPrint('device-login revoke poll: $e');
      _pollFailures++;
      if (_pollFailures >= pollFailLimit) {
        await forceLogout(
          'Connessione assente: sessione PC chiusa.',
          revokeServer: true,
        );
      }
    }
  }

  Future<void> forceLogout(
    String reason, {
    bool revokeServer = true,
  }) async {
    if (_loggingOut) return;
    _loggingOut = true;
    final id = pcSessionId;
    final hadPc = id != null && id.isNotEmpty;
    disarm();
    if (revokeServer && hadPc) {
      try {
        await _revokePc(id);
      } catch (_) {}
    }
    try {
      await signOutAndReturnToWelcome();
    } catch (_) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
    } finally {
      _loggingOut = false;
      debugPrint('device-login PC logout: $reason');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_armed) return;
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive) {
      final id = pcSessionId;
      if (id != null) {
        unawaited(_checkRevoke(id));
      }
      if (state == AppLifecycleState.resumed) {
        unawaited(() async {
          final last = await _effectiveLastActivity();
          _lastActivity = last;
          final idle = DateTime.now().difference(last);
          if (idle >= inactivityTimeout) {
            await forceLogout(
              'Disconnessione per inattività.',
              revokeServer: true,
            );
          } else {
            _scheduleInactivity();
          }
        }());
      }
    }
  }
}
