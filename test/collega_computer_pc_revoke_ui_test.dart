import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice_enums.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/models/student_session.dart';
import 'package:scuola_nautica_liana/pages/collega_computer_page.dart';
import 'package:scuola_nautica_liana/services/demo_student_enrollment.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge_memory.dart';
import 'package:scuola_nautica_liana/services/device_login_edge_client.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

class _FakePcSessions implements DeviceLoginPcSessionControl {
  _FakePcSessions(this.sessions);

  final List<Map<String, dynamic>> sessions;
  final revoked = <String>[];

  @override
  Future<List<Map<String, dynamic>>> listPcSessions() async =>
      List<Map<String, dynamic>>.from(sessions);

  @override
  Future<void> revokePcSession(String pcSessionId) async {
    revoked.add(pcSessionId);
    sessions.removeWhere((s) => s['id'] == pcSessionId);
  }
}

void main() {
  tearDown(() {
    studentSession.value = null;
    staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
      isLoading: false,
      hasAuthSession: false,
    );
  });

  Future<void> pumpStudentPage(
    WidgetTester tester,
    DeviceLoginPcSessionControl fake,
  ) async {
    studentSession.value = StudentSession(
      studentId: 'stu-1',
      firstName: 'Ada',
      lastName: 'Lovelace',
      email: 'ada@example.com',
      enrolledCoursePath: EnrollmentCoursePath.entro12Miglia,
      registrationStatus: StudentRegistrationStatus.active,
    );
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
    );

    final store = DeviceLoginChallengeMemoryStore();
    final service = DeviceLoginChallengeMemoryService(store: store);

    await tester.pumpWidget(
      MaterialApp(
        home: CollegaComputerPage(
          service: service,
          pcSessionControl: fake,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('nasconde sessioni scadute e non mostra sezione vuota', (
    tester,
  ) async {
    final fake = _FakePcSessions([
      {
        'id': 'old-nov',
        'session_mode': 'standard',
        'created_at': '2026-11-29T10:00:00.000Z',
        'expires_at': '2026-11-29T22:00:00.000Z',
        'revoked_at': null,
      },
    ]);
    await pumpStudentPage(tester, fake);

    expect(find.byKey(const Key('collega_open_scanner')), findsOneWidget);
    expect(find.byKey(const Key('collega_pc_sessions_title')), findsNothing);
    expect(find.byKey(const Key('collega_pc_sessions_empty')), findsNothing);
    expect(find.byKey(const Key('collega_pc_session_old-nov')), findsNothing);
  });

  testWidgets('mostra solo sessioni valide e consente Revoca espansa', (
    tester,
  ) async {
    final future = DateTime.now().toUtc().add(const Duration(hours: 6));
    final fake = _FakePcSessions([
      {
        'id': 'pc-live-001',
        'session_mode': 'standard',
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'expires_at': future.toIso8601String(),
        'revoked_at': null,
      },
      {
        'id': 'pc-expired-001',
        'session_mode': 'standard',
        'created_at': '2026-11-27T08:00:00.000Z',
        'expires_at': '2026-11-27T20:00:00.000Z',
        'revoked_at': null,
      },
    ]);
    await pumpStudentPage(tester, fake);

    expect(find.byKey(const Key('collega_pc_sessions_title')), findsOneWidget);
    expect(find.text('Computer collegati'), findsOneWidget);
    expect(find.byKey(const Key('collega_pc_sessions_expand')), findsOneWidget);

    await tester.tap(find.byKey(const Key('collega_pc_sessions_expand')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('collega_pc_session_pc-live-001')), findsOneWidget);
    expect(
      find.byKey(const Key('collega_pc_session_pc-expired-001')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('collega_pc_revoke_pc-live-001')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collega_pc_revoke_confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('collega_pc_revoke_confirm')));
    await tester.pumpAndSettle();

    expect(fake.revoked, ['pc-live-001']);
    expect(find.byKey(const Key('collega_pc_sessions_title')), findsNothing);
    expect(find.textContaining('Computer scollegato'), findsOneWidget);
  });
}
