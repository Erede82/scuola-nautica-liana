import 'package:flutter/material.dart';

import '../repositories/practice_cycle_repository.dart';
import '../theme/app_visual_tokens.dart';

/// Richieste di nuovo allenamento. Approva solo lo staff, tramite la funzione protetta.
class PracticeCycleRequestsAdminPage extends StatefulWidget {
  const PracticeCycleRequestsAdminPage({super.key, this.repositoryOverride});

  final PracticeCycleRepository? repositoryOverride;

  @override
  State<PracticeCycleRequestsAdminPage> createState() =>
      _PracticeCycleRequestsAdminPageState();
}

class _PracticeCycleRequestsAdminPageState
    extends State<PracticeCycleRequestsAdminPage> {
  List<PracticeCycleStaffRequest>? _rows;
  Object? _error;
  String? _busyId;

  PracticeCycleRepository get _repo =>
      widget.repositoryOverride ?? practiceCycleRepository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
    });
    try {
      final rows = await _repo.listRequests();
      if (!mounted) return;
      setState(() => _rows = rows);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _rows = null;
        _error = err;
      });
    }
  }

  Future<void> _approve(PracticeCycleStaffRequest row) async {
    setState(() => _busyId = row.id);
    try {
      await _repo.approve(
        studentId: row.studentId,
        licenseCategory: row.licenseCategory,
      );
      if (!mounted) return;
      await _load();
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = err);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _reject(PracticeCycleStaffRequest row) async {
    setState(() => _busyId = row.id);
    try {
      await _repo.reject(requestId: row.id);
      if (!mounted) return;
      await _load();
    } catch (err) {
      if (!mounted) return;
      setState(() => _error = err);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppVisual.canvas,
      appBar: AppBar(
        backgroundColor: AppVisual.logoBlue,
        foregroundColor: Colors.white,
        title: const Text('Richieste nuovo allenamento'),
      ),
      body: _buildBody(theme),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_error != null && _rows == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Impossibile leggere le richieste.',
                key: const Key('practice_requests_error'),
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Riprova')),
            ],
          ),
        ),
      );
    }
    if (_rows == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_rows!.isEmpty) {
      return Center(
        child: Text(
          'Nessuna richiesta di nuovo allenamento.',
          key: const Key('practice_requests_empty'),
          style: theme.textTheme.titleMedium,
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _rows!.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final row = _rows![index];
        final busy = _busyId == row.id;
        final pending = row.status == 'pending';
        return Card(
          key: Key('practice_request_${row.id}'),
          color: AppVisual.ivory,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.studentName, style: theme.textTheme.titleMedium),
                const SizedBox(height: 6),
                Text('Percorso ${row.licenseCategory}'),
                Text('Richiesta ${_format(row.requestedAt)}'),
                Text('Completamento ciclo ${_format(row.cycleCompletedAt)}'),
                Text('Domande completate ${row.completedCount}'),
                Text('Errori ancora da ripassare ${row.activeReviewCount}'),
                Text('Stato ${row.status}'),
                if (pending) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        key: Key('practice_request_approve_${row.id}'),
                        onPressed: busy ? null : () => _approve(row),
                        child: const Text('APPROVA E ATTIVA NUOVO CICLO'),
                      ),
                      OutlinedButton(
                        key: Key('practice_request_reject_${row.id}'),
                        onPressed: busy ? null : () => _reject(row),
                        child: const Text('RIFIUTA RICHIESTA'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  String _format(DateTime? value) {
    if (value == null) return 'non disponibile';
    final local = value.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }
}
