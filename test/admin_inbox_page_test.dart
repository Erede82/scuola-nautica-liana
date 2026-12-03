import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/admin_inbox/admin_inbox_event.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_inbox_page.dart';
import 'package:scuola_nautica_liana/repositories/admin_inbox/admin_inbox_registry.dart';
import 'package:scuola_nautica_liana/repositories/admin_inbox/admin_inbox_repository_mock.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/widgets/admin_inbox_bell_action.dart';

void main() {
  tearDown(() {
    setAdminInboxRepositoryOverride(null);
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: false,
    );
  });

  testWidgets('bell mostra badge e apre elenco', (tester) async {
    setAdminInboxRepositoryOverride(
      AdminInboxRepositoryMock(
        seed: [
          AdminInboxEvent(
            id: 'e1',
            eventType: AdminInboxEventType.registrationPendingReview,
            studentId: 's1',
            createdAt: DateTime(2026, 12, 3, 10, 15),
            studentFirstName: 'Luca',
            studentLastName: 'Verdi',
          ),
        ],
      ),
    );
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
      staffRole: StaffSchoolRole.schoolAdmin,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(actions: const [AdminInboxBellAction()]),
          body: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('admin-inbox-bell')), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('admin-inbox-bell')));
    await tester.pumpAndSettle();

    expect(find.text('Nuova registrazione — da verificare'), findsOneWidget);
    expect(find.text('Luca Verdi'), findsOneWidget);
    expect(find.text('Da verificare'), findsOneWidget);
    expect(find.text('Scheda 360'), findsOneWidget);
  });

  testWidgets('studente non vede elenco inbox', (tester) async {
    setAdminInboxRepositoryOverride(
      AdminInboxRepositoryMock(
        seed: [
          AdminInboxEvent(
            id: 'e1',
            eventType: AdminInboxEventType.registrationPendingReview,
            studentId: 's1',
            createdAt: DateTime(2026, 12, 3, 10),
            studentFirstName: 'Luca',
            studentLastName: 'Verdi',
          ),
        ],
      ),
    );
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
    );

    await tester.pumpWidget(const MaterialApp(home: AdminInboxPage()));
    await tester.pumpAndSettle();

    expect(find.text('Luca Verdi'), findsNothing);
    expect(find.text('Nuova registrazione — da verificare'), findsNothing);
  });
}
