import '../../domain/admin_inbox/admin_inbox_event.dart';

/// Accesso inbox amministrativa (solo staff/admin via RLS).
abstract class AdminInboxRepository {
  /// Eventi più recenti prima. Include gestite (per riapertura).
  Future<List<AdminInboxEvent>> listEvents({int limit = 100});

  /// Conteggio badge: handled_at IS NULL.
  Future<int> countOpen();

  /// Segna Letta se ancora non letta. Non marca Gestita.
  Future<AdminInboxEvent> markRead(String eventId);

  /// Segna Gestita (e Letta se mancava).
  Future<AdminInboxEvent> markHandled(String eventId);

  /// Riapre una gestita: azzera handled_at/handled_by (mantiene read_at).
  Future<AdminInboxEvent> reopen(String eventId);
}
