import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/device_login/school_workstation.dart';
import '../../services/school_pc_collaudo_gate.dart';
import '../../services/school_workstation_admin_service.dart';
import '../../services/school_workstation_edge_client.dart';
import '../../theme/app_visual_tokens.dart';
import '../school_pc_pairing_page.dart';

/// Area admin **Computer della scuola**.
///
/// Default operativo: [SchoolWorkstationEdgeClient] (backend reale, no mock).
/// Operazioni abilitate solo con [SchoolPcCollaudoGate.adminOpsEnabled]
/// (define collaudo + staging). Nessun privilegio da flag Flutter sul server.
class SchoolWorkstationsAdminPage extends StatefulWidget {
  const SchoolWorkstationsAdminPage({
    super.key,
    this.service,
  });

  /// Compat: true solo se gate collaudo staging attivo.
  static bool get featureEnabled => SchoolPcCollaudoGate.featureEnabled;

  final SchoolWorkstationAdminService? service;

  @override
  State<SchoolWorkstationsAdminPage> createState() =>
      _SchoolWorkstationsAdminPageState();
}

class _SchoolWorkstationsAdminPageState
    extends State<SchoolWorkstationsAdminPage> {
  late final SchoolWorkstationAdminService _service =
      widget.service ?? SchoolWorkstationEdgeClient();

  List<SchoolWorkstation> _items = const [];
  bool _loading = true;
  String? _error;
  final _labelCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _service.listWorkstations();
      if (!mounted) return;
      setState(() {
        _items = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  bool get _opsEnabled => SchoolPcCollaudoGate.adminOpsEnabled;

  Future<void> _showCodeOnce(SchoolWorkstationGrantCode grant) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Codice monouso'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Mostrato una sola volta. Inseriscilo sul computer della scuola '
                'entro la scadenza. Non è un token permanente.',
              ),
              const SizedBox(height: 16),
              SelectableText(
                grant.code,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Scade: ${grant.expiresAt.toLocal()}',
                style: TextStyle(color: AppVisual.ink.withValues(alpha: 0.65)),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: grant.code));
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Codice copiato')),
                  );
                }
              },
              child: const Text('Copia'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Ho annotato il codice'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _create() async {
    if (!_opsEnabled) {
      _showOff();
      return;
    }
    final label = _labelCtrl.text.trim();
    if (label.isEmpty) return;
    try {
      final grant = await _service.createWorkstation(label: label);
      _labelCtrl.clear();
      await _reload();
      if (!mounted) return;
      await _showCodeOnce(grant);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Errore: $e')),
      );
    }
  }

  Future<void> _regrant(SchoolWorkstation ws) async {
    if (!_opsEnabled) {
      _showOff();
      return;
    }
    try {
      final grant = await _service.issueGrant(workstationId: ws.id);
      if (!mounted) return;
      await _showCodeOnce(grant);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Errore: $e')),
      );
    }
  }

  Future<void> _revoke(SchoolWorkstation ws) async {
    if (!_opsEnabled) {
      _showOff();
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Revocare postazione?'),
        content: Text(
          '«${ws.label}» non potrà più aprire sessioni scuola. '
          'Le sessioni PC attive verranno negate dal server.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annulla'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Revoca'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _service.revokeWorkstation(workstationId: ws.id);
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Errore: $e')),
      );
    }
  }

  void _showOff() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Collaudo OFF: serve build SCHOOL_PC_COLLAUDO su staging. '
          'Il server resta la fonte di verità.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: AppBar(
        backgroundColor: AppVisual.logoBlue,
        foregroundColor: Colors.white,
        title: const Text('Computer della scuola'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _opsEnabled
                  ? const Color(0xFFE8F5E9)
                  : const Color(0xFFFFF3E0),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _opsEnabled
                  ? 'Collaudo staging: Edge reale; solo staff. '
                      'Kill switch: revoca postazione o build senza SCHOOL_PC_COLLAUDO.'
                  : 'Collaudo non attivo su questa build/ambiente. '
                      'UI collegata a Edge; operazioni bloccate dal gate.',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Nuova postazione',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _labelCtrl,
                  enabled: _opsEnabled,
                  decoration: const InputDecoration(
                    hintText: 'Nome identificativo (es. Aula 1 — iMac)',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _create(),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: _create,
                style: FilledButton.styleFrom(
                  backgroundColor: AppVisual.logoBlue,
                ),
                child: const Text('Aggiungi'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Il codice monouso compare una sola volta. Il browser non può '
            'autodichiararsi PC scolastico senza quel codice + conferma server.',
            style: TextStyle(color: AppVisual.ink.withValues(alpha: 0.7)),
          ),
          if (_opsEnabled) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const SchoolPcPairingPage(),
                  ),
                );
              },
              icon: const Icon(Icons.link),
              label: const Text('Apri associazione computer'),
            ),
          ],
          const SizedBox(height: 28),
          Text(
            'Postazioni registrate',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 12),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red)),
          if (!_loading && _items.isEmpty)
            Text(
              'Nessuna postazione.',
              style: TextStyle(color: AppVisual.ink.withValues(alpha: 0.6)),
            ),
          ..._items.map((ws) {
            final active = ws.isActive;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                title: Text(
                  ws.label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  [
                    active ? 'Autorizzata' : 'Revocata',
                    if (ws.lastActivityAt != null)
                      'Ultima attività: ${ws.lastActivityAt!.toLocal()}',
                    'Creata: ${ws.createdAt.toLocal()}',
                  ].join(' · '),
                ),
                isThreeLine: true,
                trailing: Wrap(
                  spacing: 8,
                  children: [
                    if (active)
                      TextButton(
                        onPressed: () => _regrant(ws),
                        child: const Text('Nuovo codice'),
                      ),
                    if (active)
                      TextButton(
                        onPressed: () => _revoke(ws),
                        child: Text(
                          'Revoca',
                          style: TextStyle(
                            color: Colors.red.shade700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
