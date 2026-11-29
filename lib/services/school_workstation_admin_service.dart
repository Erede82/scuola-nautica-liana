import 'dart:math';

import '../domain/device_login/school_workstation.dart';

/// Contratto admin postazioni. Live Edge: `school-workstation-admin` (draft, non deployato).
abstract class SchoolWorkstationAdminService {
  Future<List<SchoolWorkstation>> listWorkstations();

  Future<SchoolWorkstationGrantCode> createWorkstation({
    required String label,
  });

  /// Nuovo codice monouso per riassociare un PC a postazione già attiva.
  Future<SchoolWorkstationGrantCode> issueGrant({
    required String workstationId,
  });

  Future<void> revokeWorkstation({required String workstationId});

  /// Browser PC: scambia codice monouso → proof temporanea (mai JWT).
  Future<SchoolWorkstationProof> claimWithCode({required String code});
}

/// Solo test locali / injection. Percorso operativo UI → [SchoolWorkstationEdgeClient].
class SchoolWorkstationAdminMemoryService
    implements SchoolWorkstationAdminService {
  final _items = <String, SchoolWorkstation>{};
  final _openGrants = <String, _Grant>{};
  final _rng = Random();

  @override
  Future<List<SchoolWorkstation>> listWorkstations() async {
    final list = _items.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  @override
  Future<SchoolWorkstationGrantCode> createWorkstation({
    required String label,
  }) async {
    final id = _id();
    final now = DateTime.now().toUtc();
    _items[id] = SchoolWorkstation(
      id: id,
      label: label.trim().isEmpty ? 'Postazione' : label.trim(),
      status: SchoolWorkstationStatus.active,
      createdAt: now,
    );
    return issueGrant(workstationId: id);
  }

  @override
  Future<SchoolWorkstationGrantCode> issueGrant({
    required String workstationId,
  }) async {
    final ws = _items[workstationId];
    if (ws == null || !ws.isActive) {
      throw StateError('workstation_not_active');
    }
    final code = _code();
    final expires = DateTime.now().toUtc().add(const Duration(minutes: 15));
    _openGrants[code] = _Grant(
      workstationId: workstationId,
      expiresAt: expires,
    );
    return SchoolWorkstationGrantCode(
      workstationId: workstationId,
      code: code,
      expiresAt: expires,
    );
  }

  @override
  Future<void> revokeWorkstation({required String workstationId}) async {
    final ws = _items[workstationId];
    if (ws == null) return;
    _items[workstationId] = SchoolWorkstation(
      id: ws.id,
      label: ws.label,
      status: SchoolWorkstationStatus.revoked,
      createdAt: ws.createdAt,
      expiresAt: ws.expiresAt,
      revokedAt: DateTime.now().toUtc(),
      lastActivityAt: ws.lastActivityAt,
    );
    _openGrants.removeWhere((_, g) => g.workstationId == workstationId);
  }

  @override
  Future<SchoolWorkstationProof> claimWithCode({required String code}) async {
    final g = _openGrants.remove(code.trim().toUpperCase());
    if (g == null) throw StateError('invalid_code');
    if (!g.expiresAt.isAfter(DateTime.now().toUtc())) {
      throw StateError('code_expired');
    }
    final ws = _items[g.workstationId];
    if (ws == null || !ws.isActive) throw StateError('workstation_revoked');
    final proof = 'proof_${_id()}';
    final expires = DateTime.now().toUtc().add(const Duration(days: 180));
    return SchoolWorkstationProof(
      workstationId: ws.id,
      proof: proof,
      expiresAt: expires,
      label: ws.label,
    );
  }

  String _id() =>
      List.generate(8, (_) => _rng.nextInt(16).toRadixString(16)).join();

  String _code() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    return List.generate(8, (_) => alphabet[_rng.nextInt(alphabet.length)])
        .join();
  }
}

class _Grant {
  const _Grant({required this.workstationId, required this.expiresAt});
  final String workstationId;
  final DateTime expiresAt;
}
