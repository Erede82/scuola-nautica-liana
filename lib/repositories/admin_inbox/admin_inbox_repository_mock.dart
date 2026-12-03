import '../../domain/admin_inbox/admin_inbox_event.dart';
import 'admin_inbox_repository.dart';

/// Mock in-memory per demo locale senza Supabase.
final class AdminInboxRepositoryMock implements AdminInboxRepository {
  AdminInboxRepositoryMock({List<AdminInboxEvent>? seed})
    : _events = List<AdminInboxEvent>.from(seed ?? const []);

  final List<AdminInboxEvent> _events;

  @override
  Future<List<AdminInboxEvent>> listEvents({int limit = 100}) async {
    final sorted = List<AdminInboxEvent>.from(_events)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sorted.take(limit).toList();
  }

  @override
  Future<int> countOpen() async => _events.where((e) => e.isOpen).length;

  @override
  Future<AdminInboxEvent> markRead(String eventId) async {
    final i = _indexOf(eventId);
    final current = _events[i];
    if (current.readAt != null) return current;
    final updated = current.copyWith(
      readAt: DateTime.now(),
      readBy: 'mock-staff',
    );
    _events[i] = updated;
    return updated;
  }

  @override
  Future<AdminInboxEvent> markHandled(String eventId) async {
    final i = _indexOf(eventId);
    final current = _events[i];
    final now = DateTime.now();
    final updated = current.copyWith(
      readAt: current.readAt ?? now,
      readBy: current.readBy ?? 'mock-staff',
      handledAt: now,
      handledBy: 'mock-staff',
    );
    _events[i] = updated;
    return updated;
  }

  @override
  Future<AdminInboxEvent> reopen(String eventId) async {
    final i = _indexOf(eventId);
    final updated = _events[i].copyWith(clearHandledAt: true);
    _events[i] = updated;
    return updated;
  }

  int _indexOf(String eventId) {
    final i = _events.indexWhere((e) => e.id == eventId);
    if (i < 0) throw StateError('inbox_event_not_found');
    return i;
  }
}
