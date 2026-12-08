import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../config/device_login_admin_qr_config.dart';
import '../config/supabase_config.dart';
import '../services/device_login_admin_access.dart';
import '../services/device_login_admin_mfa_enroll.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';

/// Account → Verifica di sicurezza amministratore (enrollment autenticatore).
/// Non approva challenge QR e non abbassa i requisiti server.
class AdminSecurityMfaPage extends StatefulWidget {
  const AdminSecurityMfaPage({super.key});

  @override
  State<AdminSecurityMfaPage> createState() => _AdminSecurityMfaPageState();
}

class _AdminSecurityMfaPageState extends State<AdminSecurityMfaPage> {
  bool _loading = true;
  bool _busy = false;
  bool _accessDenied = false;
  AdminMfaSetupState _setupState = AdminMfaSetupState.none;
  String? _status;
  String? _code;
  DeviceLoginAdminMfaEnrollResult? _enrollment;
  /// Enrollment già avviato su Auth ma non ancora verificato (senza secret in UI).
  String? _resumeFactorId;
  String? _resumeFriendlyName;

  bool get _totpReady => _setupState == AdminMfaSetupState.verified;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    if (!DeviceLoginAdminQrConfig.enabled ||
        !canUseAdminDeviceLoginFromContext(context)) {
      setState(() {
        _accessDenied = true;
        _loading = false;
      });
      return;
    }
    if (!SupabaseConfig.isConfigured) {
      setState(() {
        _loading = false;
        _status = 'Connessione non configurata in questa build.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      final state = await readAdminMfaSetupState();
      if (!mounted) return;
      if (state == AdminMfaSetupState.verified) {
        setState(() {
          _setupState = state;
          _enrollment = null;
          _resumeFactorId = null;
          _resumeFriendlyName = null;
          _loading = false;
          _status =
              'Verifica configurata. Puoi collegare un computer con il QR gestionale.';
        });
        return;
      }
      if (state == AdminMfaSetupState.pendingUnverified) {
        final pending = await firstUnverifiedTotpFactor();
        if (!mounted) return;
        setState(() {
          _setupState = state;
          _loading = false;
          _enrollment = null;
          _resumeFactorId = pending?.id;
          _resumeFriendlyName = pending?.friendlyName;
          _status = pending == null
              ? 'Configurazione da completare, ma il fattore non è leggibile. '
                  'Annulla la configurazione incompleta e ricomincia.'
              : 'Configurazione da completare. '
                  'Apri l’app autenticatore (voce «${pending.friendlyName ?? 'Liana gestionale'}»), '
                  'inserisci il codice a 6 cifre qui sotto e conferma. '
                  'Non creare una seconda voce nell’autenticatore.';
        });
        return;
      }
      setState(() {
        _setupState = AdminMfaSetupState.none;
        _resumeFactorId = null;
        _resumeFriendlyName = null;
        _loading = false;
        _status =
            'Attiva un’app autenticatore per confermare gli accessi al gestionale.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _status = humanizeAdminMfaAuthError(e);
      });
    }
  }

  Future<void> _startEnroll() async {
    setState(() {
      _busy = true;
      _status = null;
      _code = null;
    });
    try {
      final res = await beginTotpEnrollment();
      if (!mounted) return;
      setState(() {
        _enrollment = res;
        _resumeFactorId = null;
        _resumeFriendlyName = null;
        _setupState = AdminMfaSetupState.pendingUnverified;
        _status =
            'Apri l’app autenticatore sul cellulare, inquadra il QR o inserisci la chiave, '
            'poi conferma con il codice a 6 cifre.';
      });
    } catch (e) {
      if (!mounted) return;
      // Se Auth ha già un pending, ripristina lo stato B invece di restare su A.
      await _refresh();
      if (!mounted) return;
      setState(() {
        _status = humanizeAdminMfaAuthError(e);
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelEnroll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annulla configurazione incompleta?'),
        content: const Text(
          'Rimuove soltanto la configurazione non ancora verificata. '
          'Dovrai scansionare di nuovo il QR nell’app autenticatore. '
          'Nessun fattore già verificato viene eliminato.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Indietro'),
          ),
          FilledButton(
            key: const Key('admin_security_mfa_cancel_confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Annulla configurazione incompleta'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final n = await cancelPendingTotpEnrollment();
      if (!mounted) return;
      setState(() {
        _enrollment = null;
        _resumeFactorId = null;
        _resumeFriendlyName = null;
        _code = null;
        _status = n > 0
            ? 'Configurazione incompleta annullata. Puoi ricominciare.'
            : 'Nessuna configurazione incompleta da annullare.';
      });
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = humanizeAdminMfaAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyEnroll() async {
    final enroll = _enrollment;
    final resumeId = _resumeFactorId;
    final factorId = enroll?.factorId ?? resumeId;
    final code = _code?.trim() ?? '';
    if (factorId == null || factorId.isEmpty) {
      setState(() {
        _status =
            'Nessuna configurazione da confermare. Aggiorna lo stato oppure ricomincia.';
      });
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _status = 'Inserisci il codice a sei cifre dell’app autenticatore.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await verifyTotpEnrollment(factorId: factorId, code: code);
      if (!mounted) return;
      final ready = await hasVerifiedTotpFactor();
      if (!mounted) return;
      setState(() {
        _enrollment = null;
        _resumeFactorId = null;
        _resumeFriendlyName = null;
        _code = null;
        _setupState =
            ready ? AdminMfaSetupState.verified : AdminMfaSetupState.pendingUnverified;
        _status = ready
            ? 'Verifica configurata. Ora puoi collegare un computer.'
            : 'Conferma inviata, ma Auth non riporta ancora un fattore verificato. '
                'Aggiorna lo stato o riprova con il codice attuale.';
      });
      if (!ready) {
        await _refresh();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = humanizeAdminMfaAuthError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusTitle() {
    switch (_setupState) {
      case AdminMfaSetupState.verified:
        return 'Stato: verifica configurata';
      case AdminMfaSetupState.pendingUnverified:
        return 'Stato: configurazione da completare';
      case AdminMfaSetupState.none:
        return 'Stato: da configurare';
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final enroll = _enrollment;
    final showCodeForm = enroll != null || _resumeFactorId != null;
    final showStart = !_totpReady &&
        _setupState == AdminMfaSetupState.none &&
        !showCodeForm;

    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: lianaAppBar(
        context: context,
        title: 'Verifica di sicurezza',
      ),
      body: SafeArea(
        child: _accessDenied
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    !DeviceLoginAdminQrConfig.enabled
                        ? 'Funzione non attiva in questa build.'
                        : 'Disponibile solo agli amministratori scuola.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  24,
                  20,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                  Text(
                    'Verifica di sicurezza amministratore',
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Serve un’app autenticatore sul cellulare per confermare '
                    'l’accesso al gestionale dal computer.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyMedium?.copyWith(height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  if (_loading)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    Container(
                      key: const Key('admin_security_mfa_status_card'),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppVisual.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _statusTitle(),
                            textAlign: TextAlign.center,
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: _totpReady
                                  ? const Color(0xFF1B7A4A)
                                  : AppVisual.logoBlue,
                            ),
                          ),
                          if (_resumeFriendlyName != null &&
                              _setupState ==
                                  AdminMfaSetupState.pendingUnverified) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Fattore in sospeso: $_resumeFriendlyName',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: AppVisual.inkMuted,
                              ),
                            ),
                          ],
                          if (_status != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              _status!,
                              textAlign: TextAlign.center,
                              style: textTheme.bodyMedium?.copyWith(
                                height: 1.35,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          if (showStart)
                            FilledButton(
                              key: const Key('admin_security_mfa_enroll_start'),
                              onPressed: _busy ? null : _startEnroll,
                              child: const Text('Configura app autenticatore'),
                            ),
                          if (enroll != null) ...[
                            Center(
                              child: QrImageView(
                                data: enroll.qrPayload,
                                size: 180,
                                backgroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Chiave manuale (non condividere):',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall,
                            ),
                            SelectableText(
                              enroll.secret,
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextButton(
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      await Clipboard.setData(
                                        ClipboardData(text: enroll.secret),
                                      );
                                    },
                              child: const Text('Copia chiave'),
                            ),
                          ],
                          if (showCodeForm) ...[
                            const SizedBox(height: 8),
                            TextField(
                              key: const Key('admin_security_mfa_totp'),
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              enabled: !_busy,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: const InputDecoration(
                                labelText: 'Codice autenticatore (6 cifre)',
                                border: OutlineInputBorder(),
                                counterText: '',
                              ),
                              onChanged: (v) => _code = v,
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              key: const Key('admin_security_mfa_verify'),
                              onPressed: _busy ? null : _verifyEnroll,
                              child: _busy
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('Conferma attivazione'),
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              key: const Key('admin_security_mfa_cancel'),
                              onPressed: _busy ? null : _cancelEnroll,
                              child: const Text(
                                'Annulla configurazione incompleta',
                              ),
                            ),
                          ],
                          OutlinedButton(
                            key: const Key('admin_security_mfa_refresh'),
                            onPressed: _busy ? null : _refresh,
                            child: const Text('Aggiorna stato'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
