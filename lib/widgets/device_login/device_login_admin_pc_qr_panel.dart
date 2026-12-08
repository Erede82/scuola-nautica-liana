import 'dart:async';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../services/auth_flow_state.dart';
import '../../services/device_login_admin_edge_client.dart';
import '../../services/device_login_challenge.dart';
import '../../services/device_login_pc_session_guard.dart';
import '../../services/liana_url_strategy.dart';
import '../../services/staff_access_service.dart';
import '../../theme/app_visual_tokens.dart';

/// Pannello PC gestionale: QR audience=admin → sessione school_admin.
class DeviceLoginAdminPcQrPanel extends StatefulWidget {
  const DeviceLoginAdminPcQrPanel({
    super.key,
    this.client,
    this.onAuthenticated,
    this.qrSize,
  });

  final DeviceLoginAdminEdgeClient? client;
  final VoidCallback? onAuthenticated;
  final double? qrSize;

  @override
  State<DeviceLoginAdminPcQrPanel> createState() =>
      _DeviceLoginAdminPcQrPanelState();
}

class _DeviceLoginAdminPcQrPanelState extends State<DeviceLoginAdminPcQrPanel> {
  late final DeviceLoginAdminEdgeClient _client =
      widget.client ?? DeviceLoginAdminEdgeClient();

  DeviceLoginChallenge? _challenge;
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
      final c = await _client.createChallenge();
      if (!mounted) return;
      setState(() {
        _challenge = c;
        _phase = 'waiting';
        _secondsLeft = c.expiresAt
            .difference(DateTime.now())
            .inSeconds
            .clamp(0, 90);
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
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  Future<void> _tick() async {
    final ch = _challenge;
    if (ch == null || _phase != 'waiting') return;
    if (ch.expiresAt.isBefore(DateTime.now())) {
      _poll?.cancel();
      _countdown?.cancel();
      setState(() => _phase = 'expired');
      return;
    }
    try {
      final result = await _client.exchange(
        challengeId: ch.challengeId,
        pcSecret: ch.pcSecret,
      );
      if (!mounted) return;
      if (result.status == DeviceLoginChallengeStatus.pending) return;
      if (result.status == DeviceLoginChallengeStatus.expired) {
        _poll?.cancel();
        _countdown?.cancel();
        setState(() => _phase = 'expired');
        return;
      }
      if (result.status == DeviceLoginChallengeStatus.denied) {
        _poll?.cancel();
        _countdown?.cancel();
        setState(() {
          _phase = 'error';
          _error = 'Accesso negato dall’amministratore.';
        });
        return;
      }
      final tokens = result.session;
      if (result.status != DeviceLoginChallengeStatus.consumed ||
          tokens == null) {
        _poll?.cancel();
        setState(() {
          _phase = 'error';
          _error = result.error ?? 'exchange_failed';
        });
        return;
      }
      _poll?.cancel();
      _countdown?.cancel();
      await _completeLogin(result);
    } catch (e) {
      debugPrint('device-login-admin poll: $e');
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
      final authRes = await Supabase.instance.client.auth.setSession(
        tokens.refreshToken,
      );
      if (authRes.session == null) {
        throw StateError('Sessione non valida dopo lo scambio.');
      }
      await refreshStaffAccess();
      if (staffAccessNotifier.value.staffRole == null) {
        throw StateError(
          'Ruolo amministrativo non disponibile. Contatta la segreteria.',
        );
      }
      DeviceLoginPcSessionGuard.instance.arm(
        pcSessionId: ex.pcSessionId,
        sessionMode: ex.sessionMode ?? 'standard',
        expiresAt: ex.pcSessionExpiresAt,
        audience: 'admin',
      );
      syncLianaHistoryAuthenticatedShell(true);
      if (!mounted) return;
      setState(() => _phase = 'success');
      widget.onAuthenticated?.call();
    } catch (e) {
      debugPrint('device-login-admin complete: $e');
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _phase = 'error';
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    } finally {
      deviceLoginInProgress.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final size = widget.qrSize ?? 220.0;
    final ch = _challenge;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Attendi la conferma dall’app sul cellulare dell’amministratore.',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium?.copyWith(height: 1.4),
        ),
        const SizedBox(height: 16),
        Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: _phase == 'waiting' && ch != null
                ? QrImageView(
                    key: ValueKey(ch.challengeId),
                    data: ch.challengeId,
                    size: size,
                    backgroundColor: Colors.white,
                  )
                : SizedBox(
                    key: ValueKey(_phase),
                    height: size,
                    width: size,
                    child: Center(child: _statusBody(textTheme)),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        if (_phase == 'waiting')
          Text(
            'Scade tra $_secondsLeft s',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: AppVisual.inkMuted),
          ),
        if (_phase == 'waiting')
          Text(
            'Stato: in attesa di conferma',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: AppVisual.inkMuted),
          ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(
              color: Colors.red.shade700,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: _phase == 'authenticating' ? null : _start,
          child: const Text('Nuovo QR'),
        ),
      ],
    );
  }

  Widget _statusBody(TextTheme textTheme) {
    switch (_phase) {
      case 'loading':
      case 'authenticating':
        return const CircularProgressIndicator();
      case 'success':
        return Text(
          'Accesso gestionale confermato.',
          textAlign: TextAlign.center,
          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        );
      case 'expired':
        return Text(
          'QR scaduto.',
          textAlign: TextAlign.center,
          style: textTheme.titleSmall,
        );
      default:
        return Text(
          'Attendi…',
          textAlign: TextAlign.center,
          style: textTheme.bodyMedium,
        );
    }
  }
}

/// Dopo QR gestionale: torna alla root. [AppAuthGate] resta la route first e
/// mostra [AdminHomePage] in base a sessione/ruolo (come il QR allievo).
///
/// Non usare [Navigator.pushReplacement] sulla root: rimuoverebbe AppAuthGate
/// e spezzerebbe il logout verso Welcome.
void navigateAdminPcAfterLogin(BuildContext context) {
  Navigator.of(context).popUntil((route) => route.isFirst);
}
