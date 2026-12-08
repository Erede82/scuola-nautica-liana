import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/device_login_admin_qr_config.dart';
import '../config/supabase_config.dart';
import '../services/device_login_admin_access.dart';
import '../services/device_login_admin_edge_client.dart';
import '../services/device_login_admin_mfa.dart';
import '../services/device_login_admin_mfa_enroll.dart';
import '../services/device_login_admin_qr_context.dart';
import '../services/device_login_pc_session_guard.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';
import 'accedi_da_pc_admin_page.dart';
import 'admin_security_mfa_page.dart';
import 'device_login_qr_scanner_page.dart';

/// Messaggi Edge: non aggirano i gate; solo guida operativa.
@visibleForTesting
String humanizeAdminInspectError(String? raw) {
  final e = (raw ?? '').trim();
  if (e.contains('Challenge non amministrativa')) {
    return 'QR non gestionale (audience studente o non admin). '
        'Sul PC apri «Mostra QR gestionale sul PC», non il QR allievi.';
  }
  if (e == 'expired' || e.contains('Challenge expired')) {
    return 'QR gestionale scaduto. Genera un nuovo QR sul PC.';
  }
  if (e.contains('MFA TOTP')) {
    return e;
  }
  final lower = e.toLowerCase();
  if (lower.contains('network') ||
      lower.contains('socket') ||
      lower.contains('failed host lookup') ||
      lower.contains('connection')) {
    return 'Errore di rete. Controlla la connessione e riprova.';
  }
  return e.isEmpty ? 'Verifica challenge non riuscita.' : e;
}

/// Cellulare admin: scanner QR gestionale + step-up MFA + approve Edge.
/// Enrollment autenticatore avviene in [AdminSecurityMfaPage], non qui.
class CollegaComputerAdminPage extends StatefulWidget {
  const CollegaComputerAdminPage({
    super.key,
    this.client,
    this.openScannerOnLaunch = false,
    @visibleForTesting this.debugInitialChallengeId,
    @visibleForTesting this.debugTotpReady,
  });

  final DeviceLoginAdminEdgeClient? client;

  /// Se true (voce menu), apre la fotocamera solo se la verifica di sicurezza è pronta.
  final bool openScannerOnLaunch;

  /// Solo test: simula un QR già letto senza fotocamera.
  @visibleForTesting
  final String? debugInitialChallengeId;

  /// Solo test: bypass check fattori TOTP.
  @visibleForTesting
  final bool? debugTotpReady;

  @override
  State<CollegaComputerAdminPage> createState() =>
      _CollegaComputerAdminPageState();
}

class _CollegaComputerAdminPageState extends State<CollegaComputerAdminPage> {
  late final DeviceLoginAdminEdgeClient _client =
      widget.client ?? DeviceLoginAdminEdgeClient();

  String? _challengeId;
  DateTime? _challengeExpiresAt;
  String? _requesterLabel;
  String? _statusMessage;
  String? _totpCode;
  bool _busy = false;
  bool _loadingGate = true;
  bool _inspected = false;
  bool _accessDenied = false;
  bool _totpReady = false;
  bool _mfaNeeded = false;
  bool _offerScanner = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  Future<void> _bootstrap({bool afterManualRecheck = false}) async {
    if (!mounted) return;
    if (!canUseAdminDeviceLoginFromContext(context)) {
      setState(() {
        _accessDenied = true;
        _loadingGate = false;
      });
      return;
    }
    if (!DeviceLoginAdminQrConfig.enabled) {
      setState(() => _loadingGate = false);
      return;
    }

    final offerScanner = canOfferAdminQrScanner();
    if (!mounted) return;

    var ready = widget.debugTotpReady;
    AdminMfaSetupState? setup;
    if (ready == null) {
      try {
        if (!SupabaseConfig.isConfigured) {
          ready = false;
          setup = AdminMfaSetupState.none;
        } else {
          setup = await readAdminMfaSetupState();
          ready = setup == AdminMfaSetupState.verified;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _loadingGate = false;
          _totpReady = false;
          _offerScanner = offerScanner;
          _statusMessage = humanizeAdminMfaAuthError(e);
        });
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _totpReady = ready!;
      _offerScanner = offerScanner;
      _loadingGate = false;
      if (!_offerScanner) {
        _statusMessage =
            'Su questo computer non si apre lo scanner. '
            'Mostra il QR gestionale qui (se non sei autenticato) '
            'oppure usa il cellulare per scansionare.';
      } else if (_totpReady) {
        if (afterManualRecheck) {
          _statusMessage =
              'Verifica configurata. Puoi scansionare il QR gestionale.';
        }
      } else if (setup == AdminMfaSetupState.pendingUnverified) {
        _statusMessage = afterManualRecheck
            ? 'La verifica non è ancora completa: esiste una configurazione in corso. '
                'Apri «Verifica di sicurezza», inserisci il codice a 6 cifre e conferma. '
                '«Ho già completato» non attiva MFA finché Auth non riporta un fattore verificato.'
            : 'Configurazione MFA da completare. Apri la verifica di sicurezza '
                'e conferma il codice dall’autenticatore (non creare una seconda voce).';
      } else {
        _statusMessage = afterManualRecheck
            ? 'Auth non riporta ancora una verifica configurata. '
                'Apri la verifica di sicurezza e completa l’attivazione.'
            : 'Completa prima la verifica di sicurezza in Account. '
                'Poi torna qui per scansionare il QR gestionale.';
      }
    });

    final seed = widget.debugInitialChallengeId;
    if (seed != null && seed.isNotEmpty && _totpReady && _offerScanner) {
      await _applyRawCode(seed);
      return;
    }
    if (widget.openScannerOnLaunch && _totpReady && _offerScanner) {
      await _openScanner();
    }
  }

  Future<void> _lockThisPcSession() async {
    final guard = DeviceLoginPcSessionGuard.instance;
    if (!canOfferAdminPcSessionLock()) {
      setState(() {
        _statusMessage =
            'Nessuna sessione PC gestionale attiva da revocare su questo dispositivo.';
      });
      return;
    }
    setState(() => _busy = true);
    try {
      await guard.forceLogout(
        'Computer disconnesso. Per rientrare serve un nuovo QR e MFA.',
        revokeServer: true,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Revoca non riuscita. Riprova o attendi la scadenza della sessione.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _normalize(String raw) {
    final t = raw.trim();
    final m = RegExp(
      r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
    ).firstMatch(t);
    return m?.group(0) ?? t;
  }

  bool _challengeStillValid() {
    final exp = _challengeExpiresAt;
    if (exp == null) return true;
    return exp.isAfter(DateTime.now());
  }

  void _clearChallenge({String? message}) {
    setState(() {
      _challengeId = null;
      _challengeExpiresAt = null;
      _requesterLabel = null;
      _inspected = false;
      _mfaNeeded = false;
      _totpCode = null;
      if (message != null) _statusMessage = message;
    });
  }

  Future<void> _openSecurityMfa() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const AdminSecurityMfaPage()),
    );
    if (!mounted) return;
    try {
      if (widget.debugTotpReady != null) {
        final ready = widget.debugTotpReady!;
        setState(() {
          _totpReady = ready;
          _statusMessage = ready
              ? 'Verifica configurata. Puoi scansionare il QR gestionale.'
              : 'Verifica di sicurezza non ancora attiva. Completa la configurazione e riprova.';
        });
        return;
      }
      if (!SupabaseConfig.isConfigured) {
        setState(() {
          _totpReady = false;
          _statusMessage =
              'Verifica di sicurezza non ancora attiva. Completa la configurazione e riprova.';
        });
        return;
      }
      final setup = await readAdminMfaSetupState();
      if (!mounted) return;
      final ready = setup == AdminMfaSetupState.verified;
      setState(() {
        _totpReady = ready;
        if (ready) {
          _statusMessage =
              'Verifica configurata. Puoi scansionare il QR gestionale.';
        } else if (setup == AdminMfaSetupState.pendingUnverified) {
          _statusMessage =
              'Configurazione ancora da completare: conferma il codice a 6 cifre '
              'nella verifica di sicurezza.';
        } else {
          _statusMessage =
              'Verifica di sicurezza non ancora attiva. Completa la configurazione e riprova.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = humanizeAdminMfaAuthError(e));
    }
  }

  Future<void> _applyRawCode(String raw) async {
    if (!_totpReady) {
      setState(() {
        _statusMessage =
            'Verifica di sicurezza incompleta. Apri Account e completa la configurazione prima di confermare.';
      });
      return;
    }
    final id = _normalize(raw);
    if (id.isEmpty) {
      setState(() => _statusMessage = 'QR non valido.');
      return;
    }
    setState(() {
      _challengeId = id;
      _challengeExpiresAt = null;
      _inspected = false;
      _mfaNeeded = false;
      _totpCode = null;
      _statusMessage = null;
    });
    await _inspect();
  }

  Future<void> _openScanner() async {
    if (!canOfferAdminQrScanner()) {
      setState(() {
        _offerScanner = false;
        _statusMessage =
            'Scanner non disponibile su computer. Usa il cellulare amministratore.';
      });
      return;
    }
    if (!_totpReady) {
      setState(() {
        _statusMessage =
            'Completa la verifica di sicurezza in Account prima di aprire lo scanner.';
      });
      return;
    }
    if (!mounted) return;
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const DeviceLoginQrScannerPage(),
      ),
    );
    if (!mounted || raw == null || raw.trim().isEmpty) return;
    await _applyRawCode(raw);
  }

  Future<void> _inspect() async {
    final id = _challengeId;
    if (id == null || id.isEmpty) {
      setState(() {
        _statusMessage = 'Scansiona il QR sul computer gestionale.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final preview = await _client.inspect(id);
      if (!mounted) return;
      if (preview.error != null) {
        final msg = humanizeAdminInspectError(preview.error);
        final expired = preview.error == 'expired' ||
            (preview.error ?? '').contains('expired');
        setState(() {
          _inspected = false;
          _statusMessage = msg;
          if (expired) {
            _challengeId = null;
            _challengeExpiresAt = null;
          }
        });
        return;
      }
      // Ricarica gate TOTP: enrollment non avviene in questa pagina.
      final ready = widget.debugTotpReady ??
          (SupabaseConfig.isConfigured
              ? await hasVerifiedTotpFactor()
              : false);
      if (!mounted) return;
      if (!ready) {
        setState(() {
          _totpReady = false;
          _inspected = false;
          _statusMessage =
              'Verifica di sicurezza incompleta. Completala in Account, '
              'poi scansiona di nuovo il QR (se ancora valido).';
        });
        return;
      }
      setState(() {
        _totpReady = true;
        _inspected = true;
        _requesterLabel = preview.requesterLabel;
        _challengeExpiresAt = preview.expiresAt;
        _mfaNeeded = true;
        _statusMessage = _challengeStillValid()
            ? null
            : 'QR gestionale scaduto. Genera un nuovo QR sul PC.';
        if (!_challengeStillValid()) {
          _inspected = false;
          _challengeId = null;
          _challengeExpiresAt = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _inspected = false;
        _statusMessage = humanizeAdminInspectError(e.toString());
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Step-up MFA su fattore già verificati. Nessun enrollment qui.
  Future<bool> _ensureMfaStepUp() async {
    if (!SupabaseConfig.isConfigured) return false;
    final session = Supabase.instance.client.auth.currentSession;
    if (session == null) return false;

    final status = evaluateAdminMfaJwt(session.accessToken);
    if (status.readyForApprove) return true;

    final code = _totpCode?.trim() ?? '';
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() {
        _statusMessage = 'Inserisci il codice MFA TOTP a sei cifre.';
      });
      return false;
    }

    try {
      final totp = await listVerifiedTotpFactors();
      if (totp.isEmpty) {
        setState(() {
          _totpReady = false;
            _statusMessage =
                'Nessuna verifica di sicurezza attiva. Apri Account e completa la configurazione.';
          });
          return false;
        }
      await verifyExistingTotp(factorId: totp.first.id, code: code);
    } catch (e) {
      if (!mounted) return false;
      setState(() => _statusMessage = humanizeAdminMfaAuthError(e));
      return false;
    }

    if (!mounted) return false;
    final refreshed = Supabase.instance.client.auth.currentSession;
    if (refreshed == null) return false;
    final after = evaluateAdminMfaJwt(refreshed.accessToken);
    if (!after.readyForApprove) {
      setState(() {
        _statusMessage =
            'Conferma di sicurezza non sufficiente. Inserisci di nuovo il codice dell’autenticatore.';
      });
      return false;
    }
    return true;
  }

  Future<void> _confirm(bool approve) async {
    final id = _challengeId;
    if (id == null || id.isEmpty) return;
    if (!_challengeStillValid()) {
      _clearChallenge(
        message: 'QR gestionale scaduto. Genera un nuovo QR sul PC.',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      if (approve) {
        if (!_totpReady) {
          setState(() {
            _statusMessage =
                'Verifica di sicurezza incompleta. Nessuna conferma senza autenticatore.';
          });
          return;
        }
        final ok = await _ensureMfaStepUp();
        if (!ok) return;
        if (!_challengeStillValid()) {
          _clearChallenge(
            message: 'QR scaduto durante la verifica MFA. Genera un nuovo QR.',
          );
          return;
        }
        await _client.approve(id);
        if (!mounted) return;
        setState(() {
          _statusMessage =
              'Gestionale confermato. Il computer sta aprendo il pannello admin.';
          _inspected = false;
          _mfaNeeded = false;
          _totpCode = null;
          _challengeId = null;
          _challengeExpiresAt = null;
        });
      } else {
        await _client.deny(id);
        if (!mounted) return;
        _clearChallenge(message: 'Accesso gestionale annullato.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = humanizeAdminInspectError(
          e.toString().replaceFirst('Bad state: ', ''),
        );
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: lianaAppBar(
        context: context,
        title: 'Collega un computer',
      ),
      body: SafeArea(
        child: !DeviceLoginAdminQrConfig.enabled || _accessDenied
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    !DeviceLoginAdminQrConfig.enabled
                        ? 'QR gestionale non attivo in questa build.'
                        : 'Funzione disponibile solo a school_admin con MFA.',
                    textAlign: TextAlign.center,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              )
            : _loadingGate
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      28,
                      20,
                      24 + MediaQuery.paddingOf(context).bottom,
                    ),
                    children: [
                      Text(
                        !_offerScanner
                            ? 'Questa schermata sul computer non apre la fotocamera. '
                                'Per collegare un altro PC usa il cellulare; '
                                'per mostrare il QR usa «Mostra QR gestionale sul PC» dalla login.'
                            : _totpReady
                                ? 'Inquadra il QR gestionale sul computer. Conferma con il codice dell’autenticatore.'
                                : 'Prima di scansionare, completa la verifica di sicurezza in Account.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodyMedium?.copyWith(height: 1.4),
                      ),
                      const SizedBox(height: 22),
                      if (!_offerScanner) ...[
                        OutlinedButton.icon(
                          key: const Key('admin_collega_open_pc_qr'),
                          onPressed: _busy
                              ? null
                              : () {
                                  Navigator.of(context).push<void>(
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          const AccediDaPcAdminPage(),
                                    ),
                                  );
                                },
                          icon: const Icon(Icons.qr_code_2_rounded),
                          label: const Text('Mostra QR gestionale sul PC'),
                        ),
                        if (canOfferAdminPcSessionLock()) ...[
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            key: const Key('admin_collega_lock_pc'),
                            onPressed: _busy ? null : _lockThisPcSession,
                            icon: const Icon(Icons.link_off_rounded),
                            label: const Text('Disconnetti questo computer'),
                          ),
                        ],
                      ] else if (!_totpReady) ...[
                        FilledButton.icon(
                          key: const Key('admin_collega_open_security_mfa'),
                          onPressed: _busy ? null : _openSecurityMfa,
                          icon: const Icon(Icons.security_rounded),
                          label: const Text('Apri verifica di sicurezza'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          key: const Key('admin_collega_retry_totp_gate'),
                          onPressed: _busy
                              ? null
                              : () async {
                                  setState(() => _loadingGate = true);
                                  await _bootstrap(afterManualRecheck: true);
                                },
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Ho già completato la verifica'),
                        ),
                      ] else ...[
                        FilledButton.icon(
                          key: const Key('admin_collega_open_scanner'),
                          onPressed: _busy ? null : _openScanner,
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          label: const Text('Apri scanner gestionale'),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _busy ? null : _openSecurityMfa,
                          child: const Text('Gestisci verifica di sicurezza'),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Text(
                        'Sessione computer: 5 minuti di inattività. Il percorso allievo resta separato. '
                        'Se il QR scade durante la conferma, generane uno nuovo sul computer.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppVisual.inkMuted,
                          height: 1.35,
                        ),
                      ),
                      if (_inspected && _challengeId != null) ...[
                        const SizedBox(height: 24),
                        Container(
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
                                'Conferma accesso gestionale?',
                                textAlign: TextAlign.center,
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _requesterLabel?.isNotEmpty == true
                                    ? 'Computer: $_requesterLabel'
                                    : 'Computer richiedente',
                                textAlign: TextAlign.center,
                                style: textTheme.bodyMedium,
                              ),
                              if (_challengeExpiresAt != null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  'Valido fino a ${_challengeExpiresAt!.toLocal().toIso8601String().substring(11, 19)}',
                                  textAlign: TextAlign.center,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: AppVisual.inkMuted,
                                  ),
                                ),
                              ],
                              if (_mfaNeeded) ...[
                                const SizedBox(height: 12),
                                TextField(
                                  key: const Key('admin_collega_totp'),
                                  keyboardType: TextInputType.number,
                                  maxLength: 6,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                  decoration: const InputDecoration(
                                    labelText: 'Codice autenticatore (6 cifre)',
                                    border: OutlineInputBorder(),
                                    counterText: '',
                                  ),
                                  onChanged: (v) => _totpCode = v,
                                ),
                              ],
                              const SizedBox(height: 16),
                              FilledButton(
                                key: const Key('admin_collega_confirm'),
                                onPressed: _busy ? null : () => _confirm(true),
                                child: _busy
                                    ? const SizedBox(
                                        height: 22,
                                        width: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Conferma gestionale'),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton(
                                key: const Key('admin_collega_cancel'),
                                onPressed:
                                    _busy ? null : () => _confirm(false),
                                child: const Text('Annulla'),
                              ),
                            ],
                          ),
                        ),
                      ],
                      if (_statusMessage != null) ...[
                        const SizedBox(height: 16),
                        Text(
                          _statusMessage!,
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppVisual.logoBlue,
                          ),
                        ),
                      ],
                    ],
                  ),
      ),
    );
  }
}
