import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../services/device_login_challenge.dart';
import '../services/device_login_edge_client.dart';
import '../services/device_login_pc_session_active.dart';
import '../services/device_login_registry.dart';
import '../services/device_login_student_access.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/branded_app_bar_title.dart';
import 'device_login_qr_scanner_page.dart';

/// iPhone / PWA: scansione QR → conferma accesso PC + revoca sessioni PC attive.
class CollegaComputerPage extends StatefulWidget {
  const CollegaComputerPage({
    super.key,
    this.service,
    this.pcSessionControl,
  });

  final DeviceLoginChallengeService? service;

  /// Solo test / DI: list+revoke sessioni PC (Edge `device-login-revoke`).
  @visibleForTesting
  final DeviceLoginPcSessionControl? pcSessionControl;

  @override
  State<CollegaComputerPage> createState() => _CollegaComputerPageState();
}

class _CollegaComputerPageState extends State<CollegaComputerPage> {
  late final DeviceLoginChallengeService _service =
      widget.service ?? createDeviceLoginChallengeService();
  late final DeviceLoginPcSessionControl? _pcSessions =
      widget.pcSessionControl ??
      (SupabaseConfig.isConfigured ? DeviceLoginEdgeClient() : null);
  String? _challengeId;
  String? _requesterLabel;
  String? _sessionMode;
  String? _statusMessage;
  bool _busy = false;
  bool _inspected = false;
  bool _accessDenied = false;
  bool _loadingSessions = false;
  bool _manageExpanded = false;
  List<Map<String, dynamic>> _activePcSessions = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!canUseStudentDeviceLoginFromContext(context)) {
        setState(() => _accessDenied = true);
        return;
      }
      unawaited(_refreshPcSessions());
    });
  }

  Future<void> _refreshPcSessions() async {
    final api = _pcSessions;
    if (api == null || _accessDenied) return;
    setState(() => _loadingSessions = true);
    try {
      final sessions = await api.listPcSessions();
      if (!mounted) return;
      final active = DeviceLoginPcSessionActive.filterActive(sessions);
      setState(() {
        _activePcSessions = active;
        if (active.isEmpty) _manageExpanded = false;
      });
    } catch (e) {
      if (!mounted) return;
      // Non bloccare il flusso QR se la lista fallisce; messaggio discreto.
      debugPrint('collega listPcSessions: $e');
    } finally {
      if (mounted) setState(() => _loadingSessions = false);
    }
  }

  Future<void> _revokePcSession(String pcSessionId) async {
    final api = _pcSessions;
    if (api == null || pcSessionId.isEmpty || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revocare il computer?'),
        content: const Text(
          'Il computer collegato uscirà dall’area studente. '
          'Questo telefono resterà connesso.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            key: const Key('collega_pc_revoke_confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Revoca'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await api.revokePcSession(pcSessionId);
      if (!mounted) return;
      setState(() {
        _statusMessage =
            'Computer scollegato. Questo telefono resta connesso.';
      });
      await _refreshPcSessions();
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _statusMessage = e.toString().replaceFirst('Bad state: ', ''),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
        unawaited(_refreshPcSessions());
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
    final showLinked = _pcSessions != null &&
        !_loadingSessions &&
        _activePcSessions.isNotEmpty;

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
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              children: [
                Text(
                  'Scansiona il QR mostrato sul computer.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(height: 1.4),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('collega_open_scanner'),
                  onPressed: _busy ? null : _openScanner,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Apri scanner'),
                ),
                const SizedBox(height: 8),
                Text(
                  'Su Safari/PWA iPhone serve il permesso fotocamera.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: AppVisual.inkMuted,
                    height: 1.35,
                  ),
                ),
                if (_inspected && _challengeId != null) ...[
                  const SizedBox(height: 20),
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
                if (_pcSessions != null && _loadingSessions) ...[
                  const SizedBox(height: 20),
                  const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                ],
                if (showLinked) ...[
                  const SizedBox(height: 28),
                  Text(
                    'Computer collegati',
                    key: const Key('collega_pc_sessions_title'),
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _activePcSessions.length == 1
                        ? '1 computer attualmente collegato'
                        : '${_activePcSessions.length} computer attualmente collegati',
                    key: const Key('collega_pc_sessions_summary'),
                    style: textTheme.bodySmall?.copyWith(
                      color: AppVisual.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: const Key('collega_pc_sessions_expand'),
                      initiallyExpanded: _manageExpanded,
                      onExpansionChanged: (v) {
                        setState(() => _manageExpanded = v);
                      },
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(top: 4),
                      title: Text(
                        'Gestisci e revoca',
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(
                        'La revoca chiude solo il computer. Il telefono resta connesso.',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppVisual.inkMuted,
                          height: 1.3,
                        ),
                      ),
                      children: [
                        for (final s in _activePcSessions)
                          _PcSessionTile(
                            session: s,
                            busy: _busy,
                            onRevoke: () {
                              final id = s['id']?.toString() ?? '';
                              if (id.isEmpty) return;
                              unawaited(_revokePcSession(id));
                            },
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _PcSessionTile extends StatelessWidget {
  const _PcSessionTile({
    required this.session,
    required this.busy,
    required this.onRevoke,
  });

  final Map<String, dynamic> session;
  final bool busy;
  final VoidCallback onRevoke;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final id = session['id']?.toString() ?? '';
    final createdRaw = session['created_at']?.toString();
    final created = createdRaw == null
        ? null
        : DateTime.tryParse(createdRaw)?.toLocal();
    final createdLabel = created == null
        ? 'ora sconosciuta'
        : '${created.day.toString().padLeft(2, '0')}/'
              '${created.month.toString().padLeft(2, '0')} '
              '${created.hour.toString().padLeft(2, '0')}:'
              '${created.minute.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        key: Key('collega_pc_session_$id'),
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppVisual.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Computer collegato',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Da $createdLabel',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppVisual.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              key: Key('collega_pc_revoke_$id'),
              onPressed: busy || id.isEmpty ? null : onRevoke,
              child: const Text('Revoca'),
            ),
          ],
        ),
      ),
    );
  }
}
