import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/device_login_admin_qr_config.dart';
import '../config/supabase_config.dart';
import '../services/device_login_admin_access.dart';
import '../services/device_login_admin_edge_client.dart';
import '../services/device_login_admin_mfa.dart';
import '../services/device_login_admin_mfa_enroll.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';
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
  return e.isEmpty ? 'Verifica challenge non riuscita.' : e;
}

/// iPhone admin: scanner QR gestionale + MFA TOTP (enroll/verify) + approve Edge.
class CollegaComputerAdminPage extends StatefulWidget {
  const CollegaComputerAdminPage({
    super.key,
    this.client,
    this.openScannerOnLaunch = false,
    @visibleForTesting this.debugInitialChallengeId,
  });

  final DeviceLoginAdminEdgeClient? client;

  /// Se true (voce menu iPhone), apre subito la fotocamera.
  final bool openScannerOnLaunch;

  /// Solo test: simula un QR già letto senza fotocamera.
  @visibleForTesting
  final String? debugInitialChallengeId;

  @override
  State<CollegaComputerAdminPage> createState() =>
      _CollegaComputerAdminPageState();
}

class _CollegaComputerAdminPageState extends State<CollegaComputerAdminPage> {
  late final DeviceLoginAdminEdgeClient _client =
      widget.client ?? DeviceLoginAdminEdgeClient();

  String? _challengeId;
  String? _requesterLabel;
  String? _statusMessage;
  String? _totpCode;
  bool _busy = false;
  bool _inspected = false;
  bool _accessDenied = false;
  bool _mfaNeeded = false;
  bool _needsEnrollment = false;
  DeviceLoginAdminMfaEnrollResult? _enrollment;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (!canUseAdminDeviceLoginFromContext(context)) {
        setState(() => _accessDenied = true);
        return;
      }
      final seed = widget.debugInitialChallengeId;
      if (seed != null &&
          seed.isNotEmpty &&
          DeviceLoginAdminQrConfig.enabled &&
          !_accessDenied) {
        await _applyRawCode(seed);
        return;
      }
      if (widget.openScannerOnLaunch &&
          DeviceLoginAdminQrConfig.enabled &&
          !_accessDenied) {
        await _openScanner();
      }
    });
  }

  String _normalize(String raw) {
    final t = raw.trim();
    final m = RegExp(
      r'[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
    ).firstMatch(t);
    return m?.group(0) ?? t;
  }

  Future<void> _applyRawCode(String raw) async {
    final id = _normalize(raw);
    if (id.isEmpty) {
      setState(() => _statusMessage = 'QR non valido.');
      return;
    }
    setState(() {
      _challengeId = id;
      _inspected = false;
      _mfaNeeded = false;
      _needsEnrollment = false;
      _enrollment = null;
      _statusMessage = null;
    });
    await _inspect();
  }

  Future<void> _openScanner() async {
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
      setState(() => _statusMessage = 'Scansiona il QR sul computer gestionale.');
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
        setState(() {
          _inspected = false;
          _statusMessage = humanizeAdminInspectError(preview.error);
        });
        return;
      }
      var needsEnroll = false;
      if (SupabaseConfig.isConfigured) {
        needsEnroll = !(await hasVerifiedTotpFactor());
      }
      if (!mounted) return;
      setState(() {
        _inspected = true;
        _requesterLabel = preview.requesterLabel;
        _mfaNeeded = true;
        _needsEnrollment = needsEnroll;
        _statusMessage = needsEnroll
            ? 'Configura l’autenticatore TOTP personale, poi conferma.'
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _inspected = false;
        _statusMessage = e.toString().replaceFirst('Bad state: ', '');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _startEnrollment() async {
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final res = await beginTotpEnrollment();
      if (!mounted) return;
      setState(() {
        _enrollment = res;
        _needsEnrollment = true;
        _statusMessage =
            'Scansiona il QR MFA con l’app autenticatore, poi inserisci il codice.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = e.toString().replaceFirst('Bad state: ', '');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// MFA obbligatoria: senza codice a 6 cifre e verify Auth → nessun approve.
  Future<bool> _ensureMfa() async {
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
      if (_enrollment != null) {
        await verifyTotpEnrollment(
          factorId: _enrollment!.factorId,
          code: code,
        );
      } else {
        final totp = await listVerifiedTotpFactors();
        if (totp.isEmpty) {
          setState(() {
            _needsEnrollment = true;
            _statusMessage =
                'Nessun TOTP attivo. Avvia la configurazione MFA.';
          });
          return false;
        }
        await verifyExistingTotp(factorId: totp.first.id, code: code);
      }
    } catch (e) {
      setState(() {
        _statusMessage =
            'Verifica MFA non riuscita. Controlla il codice e riprova.';
      });
      return false;
    }

    final refreshed = Supabase.instance.client.auth.currentSession;
    if (refreshed == null) return false;
    final after = evaluateAdminMfaJwt(refreshed.accessToken);
    if (!after.readyForApprove) {
      setState(() {
        _statusMessage = 'MFA non sufficiente (${after.reason ?? 'mfa'}).';
      });
      return false;
    }
    setState(() {
      _needsEnrollment = false;
      _enrollment = null;
    });
    return true;
  }

  Future<void> _confirm(bool approve) async {
    final id = _challengeId;
    if (id == null || id.isEmpty) return;
    setState(() => _busy = true);
    try {
      if (approve) {
        // Nessun approve senza MFA server-bound.
        final ok = await _ensureMfa();
        if (!ok) return;
        await _client.approve(id);
        if (!mounted) return;
        setState(() {
          _statusMessage =
              'Gestionale confermato. Il computer sta aprendo il pannello admin.';
          _inspected = false;
          _mfaNeeded = false;
          _totpCode = null;
          _enrollment = null;
        });
      } else {
        await _client.deny(id);
        if (!mounted) return;
        setState(() {
          _statusMessage = 'Accesso gestionale annullato.';
          _inspected = false;
          _mfaNeeded = false;
          _enrollment = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _statusMessage = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final enroll = _enrollment;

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
            : ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  28,
                  20,
                  24 + MediaQuery.paddingOf(context).bottom,
                ),
                children: [
                Text(
                  'Inquadra il QR gestionale sul computer. Conferma solo con MFA TOTP.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(height: 1.4),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  key: const Key('admin_collega_open_scanner'),
                  onPressed: _busy ? null : _openScanner,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Apri scanner gestionale'),
                ),
                const SizedBox(height: 14),
                Text(
                  'Idle PC: 5 minuti. Il flusso allievo resta separato.',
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
                        if (_mfaNeeded) ...[
                          const SizedBox(height: 12),
                          if (_needsEnrollment && enroll == null)
                            OutlinedButton(
                              key: const Key('admin_collega_enroll_start'),
                              onPressed: _busy ? null : _startEnrollment,
                              child: const Text('Configura autenticatore TOTP'),
                            ),
                          if (enroll != null) ...[
                            const SizedBox(height: 8),
                            Center(
                              child: QrImageView(
                                data: enroll.uri ?? enroll.secret,
                                size: 168,
                                backgroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Chiave di recupero (non condividere):',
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
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: enroll.secret),
                                );
                              },
                              child: const Text('Copia chiave'),
                            ),
                          ],
                          const SizedBox(height: 8),
                          TextField(
                            key: const Key('admin_collega_totp'),
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Codice MFA TOTP (6 cifre)',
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
                          onPressed: _busy ? null : () => _confirm(false),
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
