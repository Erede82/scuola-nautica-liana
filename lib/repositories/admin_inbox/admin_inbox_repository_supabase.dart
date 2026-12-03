import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/admin_inbox/admin_inbox_event.dart';
import 'admin_inbox_repository.dart';

final class AdminInboxRepositorySupabase implements AdminInboxRepository {
  AdminInboxRepositorySupabase(this._client);

  final SupabaseClient _client;

  static const _select =
      'id, event_type, student_id, created_at, read_at, handled_at, '
      'read_by, handled_by, students(first_name, last_name)';

  String? get _uid => _client.auth.currentUser?.id;

  @override
  Future<List<AdminInboxEvent>> listEvents({int limit = 100}) async {
    final rows = await _client
        .from('admin_inbox_events')
        .select(_select)
        .eq('event_type', AdminInboxEventType.registrationPendingReview)
        .order('created_at', ascending: false)
        .limit(limit);
    return (rows as List)
        .cast<Map<String, dynamic>>()
        .map(AdminInboxEvent.fromRow)
        .toList();
  }

  @override
  Future<int> countOpen() async {
    final rows = await _client
        .from('admin_inbox_events')
        .select('id')
        .eq('event_type', AdminInboxEventType.registrationPendingReview)
        .isFilter('handled_at', null);
    return (rows as List).length;
  }

  @override
  Future<AdminInboxEvent> markRead(String eventId) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('not_authenticated');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    // Solo se ancora non letta: apertura ≠ gestita.
    final rows = await _client
        .from('admin_inbox_events')
        .update({'read_at': now, 'read_by': uid})
        .eq('id', eventId)
        .isFilter('read_at', null)
        .select(_select);
    final list = rows as List;
    if (list.isNotEmpty) {
      return AdminInboxEvent.fromRow(Map<String, dynamic>.from(list.first as Map));
    }
    return _fetchOne(eventId);
  }

  @override
  Future<AdminInboxEvent> markHandled(String eventId) async {
    final uid = _uid;
    if (uid == null) {
      throw StateError('not_authenticated');
    }
    final now = DateTime.now().toUtc().toIso8601String();
    final current = await _fetchOne(eventId);
    final patch = <String, dynamic>{
      'handled_at': now,
      'handled_by': uid,
    };
    if (current.readAt == null) {
      patch['read_at'] = now;
      patch['read_by'] = uid;
    }
    final rows = await _client
        .from('admin_inbox_events')
        .update(patch)
        .eq('id', eventId)
        .select(_select);
    final list = rows as List;
    if (list.isEmpty) {
      throw StateError('inbox_event_not_found');
    }
    return AdminInboxEvent.fromRow(Map<String, dynamic>.from(list.first as Map));
  }

  @override
  Future<AdminInboxEvent> reopen(String eventId) async {
    final rows = await _client
        .from('admin_inbox_events')
        .update({'handled_at': null, 'handled_by': null})
        .eq('id', eventId)
        .select(_select);
    final list = rows as List;
    if (list.isEmpty) {
      throw StateError('inbox_event_not_found');
    }
    return AdminInboxEvent.fromRow(Map<String, dynamic>.from(list.first as Map));
  }

  Future<AdminInboxEvent> _fetchOne(String eventId) async {
    final row = await _client
        .from('admin_inbox_events')
        .select(_select)
        .eq('id', eventId)
        .maybeSingle();
    if (row == null) {
      throw StateError('inbox_event_not_found');
    }
    return AdminInboxEvent.fromRow(Map<String, dynamic>.from(row));
  }
}
