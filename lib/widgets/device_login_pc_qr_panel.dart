import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../repositories/student_auth_registry.dart';
import '../services/app_auth_bootstrap.dart';
import '../services/auth_flow_state.dart';
import '../services/demo_student_enrollment.dart';
import '../services/device_login_challenge.dart';
import '../services/device_login_pc_session_guard.dart';
import '../services/device_login_registry.dart';
import '../services/staff_access_service.dart';
import '../theme/app_visual_tokens.dart';

/// Pannello PC: genera QR, attende conferma telefono, applica sessione Supabase.
class DeviceLoginPcQrPanel extends StatefulWidget {
  const DeviceLoginPcQrPanel({
    super.key,
    this.service,
    this.schoolKiosk = false,
    this.workstationProof,
    this.onAuthenticated,
    this.onInactivityWarning,
    this.compact = false,
    this.qrSize,
  });

  final DeviceLoginChallengeService? service;

  /// Sempre false in produzione/staging collaudo: kiosk non abilitato.
  /// Anche se true, create richiede [workstationProof] validato dal server.
  final bool schoolKiosk;

  /// Proof postazione (da pairing). Mai un flag client da solo.
  final String? workstationProof;
  final VoidCallback? onAuthenticated;
  final VoidCallback? onInactivityWarning;

  /// Layout ridotto (non usato dalla pagina full-screen).
  final bool compact;
  final double? qrSize;

  @override
  State<DeviceLoginPcQrPanel> createState() => _DeviceLoginPcQrPanelState();
}

class _DeviceLoginPcQrPanelState extends State<DeviceLoginPcQrPanel> {
  late final DeviceLoginChallengeService _service =
      widget.service ?? createDeviceLoginChallengeService();

  DeviceLoginChallenge? _challenge;
  /// loading | waiting | authenticating | success | error | expired
  String _phase = 'loading';
  String? _error;
  Timer? _poll;
  Timer? _countdown;
  int _secondsLeft = 90;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _countdown?.cancel();
    // Non azzerare durante authenticating/success: evita race con AuthGate
    // (signOut se JWT arriva senza profilo ancora pronto).
    if (deviceLoginInProgress.value &&
        _phase != 'authenticating' &&
        _phase != 'success') {
      deviceLoginInProgress.value = false;
    }
    super.dispose();
  }

  Future<void> _start() async {
    _poll?.cancel();
    _countdown?.cancel();
    deviceLoginInProgress.value = false;
    setState(() {
      _phase = 'loading';
      _error = null;
      _challenge = null;
      _secondsLeft = 90;
    });
    try {
      final c = await _service.createChallenge(
        sessionMode: widget.schoolKiosk ? 'school_kiosk' : 'standard',
        kioskTtlMinutes: widget.schoolKiosk ? 120 : null,
        workstationProof: widget.schoolKiosk ? widget.workstationProof : null,
      );
      if (!mounted) return;
      setState(() {
        _challenge = c;
        _phase = 'waiting';
        _secondsLeft = c.expiresAt.difference(DateTime.now()).inSeconds.clamp(0, 90);
      });
      _poll = Timer.periodic(const Duration(seconds: 2), (_) => _tick());
      _countdown = Timer.periodic(const Duration(seconds: 1), (_) {
        final ch = _challenge;
        if (!mounted || ch == null || _phase != 'waiting') return;
        final left = ch.expiresAt.difference(DateTime.now()).inSeconds;
        setState(() => _secondsLeft = left < 0 ? 0 : left);
        if (left <= 0) {
          _poll?.cancel();
          _countdown?.cancel();
          setState(() => _phase = 'expired');
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = 'error';
        _error = _friendly(e);
      });
    }
  }

  String _friendly(Object e) {
    final raw = e.toString().replaceFirst('Bad state: ', '');
    if (raw.contains('expired')) return 'QR scaduto. Generane uno nuovo.';
    if (raw.contains('denied')) return 'Accesso negato dal telefono.';
    if (raw.contains('already used') || raw.contains('Challenge already')) {
      return 'Questo QR è già stato usato.';
    }
    if (raw.contains('Profilo')) return raw;
    if (raw.contains('not_authenticated') || raw.contains('session')) {
      return 'Sessione non valida. Riprova.';
    }
    return raw.isEmpty ? 'Operazione non riuscita.' : raw;
  }

  Future<void> _tick() async {
    final c = _challenge;
    if (c == null || _phase != 'waiting') return;
    if (c.expiresAt.isBefore(DateTime.now())) {
      _poll?.cancel();
      _countdown?.cancel();
      setState(() => _phase = 'expired');
      return;
    }
    try {
      final ex = await _service.exchange(
        challengeId: c.challengeId,
        pcSecret: c.pcSecret,
      );
      if (!mounted) return;
      if (ex.status == DeviceLoginChallengeStatus.pending) return;
      if (ex.status == DeviceLoginChallengeStatus.denied) {
        _poll?.cancel();
        _countdown?.cancel();
        setState(() {
          _phase = 'error';
          _error = 'Accesso negato dal telefono.';
        });
        return;
      }
      if (ex.status == DeviceLoginChallengeStatus.expired) {
        _poll?.cancel();
        _countdown?.cancel();
        setState(() => _phase = 'expired');
        return;
      }
      if (ex.session == null) {
        _poll?.cancel();
        _countdown?.cancel();
        setState(() {
          _phase = 'error';
          _error = ex.error ?? 'Scambio non riuscito. Riprova.';
        });
        return;
      }

      _poll?.cancel();
      _countdown?.cancel();
      await _completeLogin(ex);
    } catch (e) {
      // Transient poll errors: continue waiting until expiry.
      debugPrint('device-login poll: $e');
    }
  }

  Future<void> _completeLogin(DeviceLoginExchangeResult ex) async {
    final tokens = ex.session!;
    setState(() {
      _phase = 'authenticating';
      _error = null;
    });
    deviceLoginInProgress.value = true;
    try {
      if (tokens.refreshToken.startsWith('mock-')) {
        if (!mounted) return;
        setState(() => _phase = 'success');
        widget.onAuthenticated?.call();
        return;
      }

      final authRes =
          await Supabase.instance.client.auth.setSession(tokens.refreshToken);
      if (authRes.session == null) {
        throw StateError('Sessione non valida dopo lo scambio.');
      }

      await bootstrapAppAuth();
      if (studentSession.value == null) {
        await studentAuthRepository.restoreSessionIfAvailable();
      }
      await refreshStaffAccess();

      if (studentSession.value == null) {
        throw StateError(
          'Profilo allievo non disponibile per questo account. '
          'Contatta la segreteria.',
        );
      }

      DeviceLoginPcSessionGuard.instance.arm(
        pcSessionId: ex.pcSessionId,
        sessionMode:
            ex.sessionMode ?? (widget.schoolKiosk ? 'school_kiosk' : 'standard'),
        expiresAt: ex.pcSessionExpiresAt,
        onInactivityWarning: widget.onInactivityWarning,
      );
      if (!mounted) return;
      setState(() => _phase = 'success');
      widget.onAuthenticated?.call();
    } catch (e) {
      debugPrint('device-login complete: $e');
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      clearStudentSession();
      if (!mounted) return;
      setState(() {
        _phase = 'error';
        _error = _friendly(e);
      });
    } finally {
      deviceLoginInProgress.value = false;
    }
  }

  Future<void> _copyCode() async {
    final c = _challenge;
    if (c == null) return;
    await Clipboard.setData(ClipboardData(text: c.challengeId));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Codice copiato'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _challenge;
    final textTheme = Theme.of(context).textTheme;
    final qrSize = widget.qrSize ?? (widget.compact ? 180.0 : 260.0);

    if (_phase == 'authenticating') {
      return const _AuthenticatingBlock();
    }

    if (_phase == 'success') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle_rounded, color: Color(0xFF2E9E5B), size: 56),
          const SizedBox(height: 12),
          Text(
            'Accesso confermato',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            'Stiamo aprendo il tuo profilo…',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium,
          ),
        ],
      );
    }

    if (_phase == 'loading') {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        ),
      );
    }

    if (_phase == 'expired' || _phase == 'error') {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _phase == 'expired'
                ? (_error ?? 'QR scaduto. Generane uno nuovo.')
                : (_error ?? 'Errore'),
            textAlign: TextAlign.center,
            style: textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: _phase == 'error' ? AppVisual.error : AppVisual.ink,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _start,
            child: Text(_phase == 'expired' ? 'Nuovo QR' : 'Riprova'),
          ),
        ],
      );
    }

    // waiting
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c != null) ...[
          Center(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppVisual.border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: QrImageView(
                data: c.qrPayload,
                size: qrSize,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(
                  eyeShape: QrEyeShape.square,
                  color: Color(0xFF0A0A0A),
                ),
                dataModuleStyle: const QrDataModuleStyle(
                  dataModuleShape: QrDataModuleShape.square,
                  color: Color(0xFF0A0A0A),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'In attesa di conferma…',
            textAlign: TextAlign.center,
            style: textTheme.titleSmall?.copyWith(
              color: AppVisual.logoBlue,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Scade tra ${_secondsLeft}s · codice monouso',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: AppVisual.inkMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          SelectableText(
            c.challengeId,
            textAlign: TextAlign.center,
            style: textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _copyCode,
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Copia codice'),
          ),
        ],
      ],
    );
  }
}

class _AuthenticatingBlock extends StatelessWidget {
  const _AuthenticatingBlock();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 18),
        Text(
          'Accesso in corso…',
          textAlign: TextAlign.center,
          style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Stiamo aprendo il tuo profilo',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium,
        ),
      ],
    );
  }
}
