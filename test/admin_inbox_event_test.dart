import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/admin_inbox/admin_inbox_event.dart';
import 'package:scuola_nautica_liana/repositories/admin_inbox/admin_inbox_repository_mock.dart';

void main() {
  group('AdminInboxEvent displayStatus', () {
    final base = AdminInboxEvent(
      id: 'e1',
      eventType: AdminInboxEventType.registrationPendingReview,
      studentId: 's1',
      createdAt: DateTime(2026, 12, 3, 10),
      studentFirstName: 'Mario',
      studentLastName: 'Rossi',
    );

    test('Da verificare quando non letta e non gestita', () {
      expect(base.displayStatus, AdminInboxDisplayStatus.daVerificare);
      expect(base.isOpen, isTrue);
      expect(base.title, 'Nuova registrazione — da verificare');
      expect(base.studentDisplayName, 'Mario Rossi');
    });

    test('Letta distinta da Gestita', () {
      final letta = base.copyWith(readAt: DateTime(2026, 12, 3, 11));
      expect(letta.displayStatus, AdminInboxDisplayStatus.letta);
      expect(letta.isOpen, isTrue);

      final gestita = letta.copyWith(handledAt: DateTime(2026, 12, 3, 12));
      expect(gestita.displayStatus, AdminInboxDisplayStatus.gestita);
      expect(gestita.isOpen, isFalse);
    });

    test('fromRow parse students join', () {
      final e = AdminInboxEvent.fromRow({
        'id': 'e2',
        'event_type': AdminInboxEventType.registrationPendingReview,
        'student_id': 's2',
        'created_at': '2026-12-03T09:00:00.000Z',
        'read_at': null,
        'handled_at': null,
        'read_by': null,
        'handled_by': null,
        'students': {'first_name': 'Anna', 'last_name': 'Bianchi'},
      });
      expect(e.studentDisplayName, 'Anna Bianchi');
      expect(e.displayStatus, AdminInboxDisplayStatus.daVerificare);
    });
  });

  group('AdminInboxRepositoryMock lifecycle', () {
    test('markRead non marca gestita; markHandled e reopen', () async {
      final repo = AdminInboxRepositoryMock(
        seed: [
          AdminInboxEvent(
            id: 'e1',
            eventType: AdminInboxEventType.registrationPendingReview,
            studentId: 's1',
            createdAt: DateTime(2026, 12, 3, 10),
          ),
        ],
      );

      expect(await repo.countOpen(), 1);

      final afterRead = await repo.markRead('e1');
      expect(afterRead.displayStatus, AdminInboxDisplayStatus.letta);
      expect(await repo.countOpen(), 1);

      // Seconda lettura: idempotente, resta Letta.
      final again = await repo.markRead('e1');
      expect(again.readAt, afterRead.readAt);
      expect(again.handledAt, isNull);

      final handled = await repo.markHandled('e1');
      expect(handled.displayStatus, AdminInboxDisplayStatus.gestita);
      expect(await repo.countOpen(), 0);

      final reopened = await repo.reopen('e1');
      expect(reopened.handledAt, isNull);
      expect(reopened.readAt, isNotNull);
      expect(reopened.displayStatus, AdminInboxDisplayStatus.letta);
      expect(await repo.countOpen(), 1);
    });
  });
}
