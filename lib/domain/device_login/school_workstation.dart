/// Modelli postazioni PC scuola (kiosk). Nessun secret permanente qui.
enum SchoolWorkstationStatus {
  active,
  revoked,
}

class SchoolWorkstation {
  const SchoolWorkstation({
    required this.id,
    required this.label,
    required this.status,
    required this.createdAt,
    this.expiresAt,
    this.revokedAt,
    this.lastActivityAt,
  });

  final String id;
  final String label;
  final SchoolWorkstationStatus status;
  final DateTime createdAt;
  final DateTime? expiresAt;
  final DateTime? revokedAt;

  /// Ultima attività nota (da sessioni PC collegate), solo meta.
  final DateTime? lastActivityAt;

  bool get isActive =>
      status == SchoolWorkstationStatus.active && revokedAt == null;

  factory SchoolWorkstation.fromJson(Map<String, dynamic> json) {
    final statusRaw = (json['status'] as String?) ?? 'active';
    return SchoolWorkstation(
      id: json['id'] as String,
      label: (json['label'] as String?)?.trim().isNotEmpty == true
          ? (json['label'] as String).trim()
          : 'Postazione',
      status: statusRaw == 'revoked'
          ? SchoolWorkstationStatus.revoked
          : SchoolWorkstationStatus.active,
      createdAt: DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      expiresAt: json['expires_at'] != null
          ? DateTime.tryParse(json['expires_at'] as String)
          : null,
      revokedAt: json['revoked_at'] != null
          ? DateTime.tryParse(json['revoked_at'] as String)
          : null,
      lastActivityAt: json['last_activity_at'] != null
          ? DateTime.tryParse(json['last_activity_at'] as String)
          : (json['last_seen_at'] != null
              ? DateTime.tryParse(json['last_seen_at'] as String)
              : null),
    );
  }
}

/// Codice monouso mostrato **una sola volta** all’admin dopo create/grant.
class SchoolWorkstationGrantCode {
  const SchoolWorkstationGrantCode({
    required this.workstationId,
    required this.code,
    required this.expiresAt,
  });

  final String workstationId;

  /// Valore monouso. Non persistire nel widget tree oltre il dialog.
  final String code;
  final DateTime expiresAt;
}

/// Proof locale sul browser dopo pairing (non è un JWT; non mostrare in UI).
class SchoolWorkstationProof {
  const SchoolWorkstationProof({
    required this.workstationId,
    required this.proof,
    required this.expiresAt,
    this.label,
  });

  final String workstationId;
  final String proof;
  final DateTime expiresAt;
  final String? label;

  bool get isExpired => !expiresAt.isAfter(DateTime.now());
}
