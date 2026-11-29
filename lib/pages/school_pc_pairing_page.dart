import 'package:flutter/material.dart';

import '../services/school_pc_collaudo_gate.dart';
import '../services/school_workstation_admin_service.dart';
import '../services/school_workstation_edge_client.dart';
import '../services/school_workstation_proof_store.dart';
import '../theme/app_visual_tokens.dart';

/// Inserimento codice monouso sul computer scuola → proof locale.
/// Default: Edge reale. Operativo solo con [SchoolPcCollaudoGate.adminOpsEnabled].
class SchoolPcPairingPage extends StatefulWidget {
  const SchoolPcPairingPage({
    super.key,
    this.adminService,
    this.proofStore,
  });

  final SchoolWorkstationAdminService? adminService;
  final SchoolWorkstationProofStore? proofStore;

  @override
  State<SchoolPcPairingPage> createState() => _SchoolPcPairingPageState();
}

class _SchoolPcPairingPageState extends State<SchoolPcPairingPage> {
  final _codeCtrl = TextEditingController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _claim() async {
    if (!SchoolPcCollaudoGate.adminOpsEnabled) {
      setState(() {
        _message =
            'Collaudo OFF: associazione disabilitata su questa build/ambiente.';
      });
      return;
    }
    final code = _codeCtrl.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final admin = widget.adminService ?? SchoolWorkstationEdgeClient();
      final store = widget.proofStore ?? SchoolWorkstationProofStore();
      final proof = await admin.claimWithCode(code: code);
      await store.save(proof);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message =
            'Computer associato come «${proof.label ?? 'postazione'}». '
            'La proof non viene mostrata di nuovo.';
      });
      _codeCtrl.clear();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = 'Associazione non riuscita.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: AppBar(
        backgroundColor: AppVisual.logoBlue,
        foregroundColor: Colors.white,
        title: const Text('Associa computer scuola'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Inserisci il codice monouso fornito dall’amministratore. '
              'Questo browser non può autodichiararsi postazione senza quel codice.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _codeCtrl,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Codice monouso',
                border: OutlineInputBorder(),
              ),
              enabled: !_busy,
              onSubmitted: (_) => _claim(),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _claim,
              style: FilledButton.styleFrom(backgroundColor: AppVisual.logoBlue),
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Associa'),
            ),
            if (_message != null) ...[
              const SizedBox(height: 16),
              Text(_message!),
            ],
          ],
        ),
      ),
    );
  }
}
