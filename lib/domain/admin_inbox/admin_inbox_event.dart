import '../backoffice/ids.dart';

/// Tipi evento inbox amministrativa (estendibili in futuro).
abstract final class AdminInboxEventType {
  static const registrationPendingReview = 'registration_pending_review';
}

/// Stato operativo visualizzato in inbox (derivato da read_at / handled_at).
enum AdminInboxDisplayStatus {
  /// read_at IS NULL AND handled_at IS NULL
  daVerificare,

  /// read_at IS NOT NULL AND handled_at IS NULL
  letta,

  /// handled_at IS NOT NULL
  gestita,
}

/// Riga `admin_inbox_events` (+ nome studente per elenco).
final class AdminInboxEvent {
  const AdminInboxEvent({
    required this.id,
    required this.eventType,
    required this.studentId,
    required this.createdAt,
    this.readAt,
    this.handledAt,
    this.readBy,
    this.handledBy,
    this.studentFirstName,
    this.studentLastName,
  });

  final String id;
  final String eventType;
  final StudentId studentId;
  final DateTime createdAt;
  final DateTime? readAt;
  final DateTime? handledAt;
  final String? readBy;
  final String? handledBy;
  final String? studentFirstName;
  final String? studentLastName;

  AdminInboxDisplayStatus get displayStatus {
    if (handledAt != null) return AdminInboxDisplayStatus.gestita;
    if (readAt != null) return AdminInboxDisplayStatus.letta;
    return AdminInboxDisplayStatus.daVerificare;
  }

  /// Contribuisce al badge “da gestire”.
  bool get isOpen => handledAt == null;

  String get studentDisplayName {
    final first = (studentFirstName ?? '').trim();
    final last = (studentLastName ?? '').trim();
    final full = '$first $last'.trim();
    return full.isEmpty ? 'Cliente senza nome' : full;
  }

  String get title {
    switch (eventType) {
      case AdminInboxEventType.registrationPendingReview:
        return 'Nuova registrazione — da verificare';
      default:
        return 'Notifica amministrativa';
    }
  }

  AdminInboxEvent copyWith({
    DateTime? readAt,
    DateTime? handledAt,
    String? readBy,
    String? handledBy,
    bool clearReadAt = false,
    bool clearHandledAt = false,
  }) {
    return AdminInboxEvent(
      id: id,
      eventType: eventType,
      studentId: studentId,
      createdAt: createdAt,
      readAt: clearReadAt ? null : (readAt ?? this.readAt),
      handledAt: clearHandledAt ? null : (handledAt ?? this.handledAt),
      readBy: clearReadAt ? null : (readBy ?? this.readBy),
      handledBy: clearHandledAt ? null : (handledBy ?? this.handledBy),
      studentFirstName: studentFirstName,
      studentLastName: studentLastName,
    );
  }

  static AdminInboxEvent fromRow(Map<String, dynamic> row) {
    final students = row['students'];
    String? first;
    String? last;
    if (students is Map) {
      first = students['first_name'] as String?;
      last = students['last_name'] as String?;
    }
    return AdminInboxEvent(
      id: row['id'] as String,
      eventType: row['event_type'] as String,
      studentId: row['student_id'] as String,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      readAt: row['read_at'] == null
          ? null
          : DateTime.parse(row['read_at'] as String).toLocal(),
      handledAt: row['handled_at'] == null
          ? null
          : DateTime.parse(row['handled_at'] as String).toLocal(),
      readBy: row['read_by'] as String?,
      handledBy: row['handled_by'] as String?,
      studentFirstName: first,
      studentLastName: last,
    );
  }
}
