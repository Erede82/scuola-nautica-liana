import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../services/device_login_admin_qr_context.dart';
import '../services/device_login_challenge.dart';
import '../services/device_login_registry.dart';
import '../services/device_login_student_access.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';
import 'accedi_da_pc_page.dart';
import 'device_login_qr_scanner_page.dart';

/// iPhone / PWA: scansione QR → conferma accesso PC.
///
/// Su computer/desktop web non offre lo scanner: guida al flusso
/// «Mostra QR allievi sul PC» (stessa classificazione del gestionale).
///
/// UI allievo minimale. List/revoke Edge restano disponibili nel client
/// (`DeviceLoginPcSessionControl`) per un percorso secondario futuro.
class CollegaComputerPage extends StatefulWidget {
  const CollegaComputerPage({
    super.key,
    this.service,
    this.offerScannerOverride,
  });

  final DeviceLoginChallengeService? service;

  /// Hook test / injection: se non null, bypassa [canOfferQrScanner].
  final bool? offerScannerOverride;

  @override
  State<CollegaComputerPage> createState() => _CollegaComputerPageState();
}

class _CollegaComputerPageState extends State<CollegaComputerPage> {
  late final DeviceLoginChallengeService _service =
      widget.service ?? createDeviceLoginChallengeService();
  String? _challengeId;
  String? _requesterLabel;
  String? _sessionMode;
  String? _statusMessage;
  bool _busy = false;
  bool _inspected = false;
  bool _accessDenied = false;

  bool get _offerScanner =>
      widget.offerScannerOverride ?? canOfferQrScanner();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!canUseStudentDeviceLoginFromContext(context)) {
        setState(() => _accessDenied = true);
      }
    });
  }

  String? _authUserId() {
    if (!SupabaseConfig.isConfigured) return 'local-student';
    return Supabase.instance.client.auth.currentUser?.id;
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
      _statusMessage = null;
    });
    await _inspect();
  }

  Future<void> _openScanner() async {
    if (!_offerScanner) return;
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => const DeviceLoginQrScannerPage(),
      ),
    );
    if (!mounted || raw == null || raw.trim().isEmpty) return;
    await _applyRawCode(raw);
  }

  Future<void> _openShowQrOnPc() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const AccediDaPcPage(),
      ),
    );
  }

  Future<void> _inspect() async {
    final id = _challengeId;
    if (id == null || id.isEmpty) {
      setState(() => _statusMessage = 'Scansiona il QR sul computer.');
      return;
    }
    setState(() {
      _busy = true;
      _statusMessage = null;
      _challengeId = id;
    });
    try {
      final uid = _authUserId();
      if (uid == null || uid.isEmpty) {
        throw StateError('Accedi con un account allievo per continuare.');
      }
      final preview = await _service.inspect(
        challengeId: id,
        authenticatedStudentUserId: uid,
      );
      if (!mounted) return;
      if (preview.error != null) {
        setState(() {
          _inspected = false;
          _statusMessage = preview.error;
        });
        return;
      }
      setState(() {
        _inspected = true;
        _requesterLabel = preview.requesterLabel;
        _sessionMode = preview.sessionMode;
        _statusMessage = null;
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

  Future<void> _confirm(bool approve) async {
    final id = _challengeId;
    if (id == null || id.isEmpty) return;
    final uid = _authUserId();
    if (uid == null || uid.isEmpty) {
      setState(() => _statusMessage = 'Accedi con un account allievo per continuare.');
      return;
    }
    setState(() => _busy = true);
    try {
      if (approve) {
        await _service.approve(
          challengeId: id,
          authenticatedStudentUserId: uid,
        );
        if (!mounted) return;
        setState(() {
          _statusMessage =
              'Accesso confermato. Il computer sta entrando nell’area personale.';
          _inspected = false;
        });
      } else {
        await _service.deny(
          challengeId: id,
          authenticatedStudentUserId: uid,
        );
        if (!mounted) return;
        setState(() {
          _statusMessage = 'Accesso annullato.';
          _inspected = false;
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
    final offerScanner = _offerScanner;

    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: lianaAppBar(
        context: context,
        title: 'Collega un computer',
      ),
      body: _accessDenied
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Funzione disponibile solo agli allievi autorizzati.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 32),
              children: [
                Text(
                  offerScanner
                      ? 'Inquadra il QR mostrato sul computer.'
                      : 'Su questo computer non si apre lo scanner. '
                          'Per autorizzare un collegamento usa lo smartphone; '
                          'per mostrare il QR usa «Mostra QR allievi su questo computer».',
                  key: Key(
                    offerScanner
                        ? 'collega_phone_copy'
                        : 'collega_desktop_copy',
                  ),
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(height: 1.4),
                ),
                const SizedBox(height: 22),
                if (offerScanner) ...[
                  FilledButton.icon(
                    key: const Key('collega_open_scanner'),
                    onPressed: _busy ? null : _openScanner,
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                    label: const Text('Apri scanner'),
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    key: const Key('collega_open_pc_qr'),
                    onPressed: _busy ? null : _openShowQrOnPc,
                    icon: const Icon(Icons.qr_code_2_rounded),
                    label: const Text('Mostra QR allievi su questo computer'),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  'Il computer si disconnette automaticamente dopo 5 minuti '
                  'di inattività.',
                  key: const Key('collega_idle_hint'),
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppVisual.inkMuted,
                    height: 1.35,
                  ),
                ),
                if (offerScanner && _inspected && _challengeId != null) ...[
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
                          'Conferma accesso?',
                          textAlign: TextAlign.center,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _requesterLabel?.isNotEmpty == true
                              ? 'Computer / browser: $_requesterLabel'
                              : 'Computer richiedente (dettaglio non disponibile)',
                          textAlign: TextAlign.center,
                          style: textTheme.bodyMedium,
                        ),
                        if (_sessionMode == 'school_kiosk') ...[
                          const SizedBox(height: 6),
                          Text(
                            'Questa richiesta risulta in modalità scuola, non supportata.',
                            textAlign: TextAlign.center,
                            style: textTheme.bodySmall?.copyWith(
                              color: AppVisual.inkMuted,
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        FilledButton(
                          key: const Key('collega_confirm'),
                          onPressed: _busy || _sessionMode == 'school_kiosk'
                              ? null
                              : () => _confirm(true),
                          child: _busy
                              ? const SizedBox(
                                  height: 22,
                                  width: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Text('Conferma accesso'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          key: const Key('collega_cancel'),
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
    );
  }
}
