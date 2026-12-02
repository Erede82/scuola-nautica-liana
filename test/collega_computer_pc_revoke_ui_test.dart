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
  final sessions = <Map<String, dynamic>>[
    {
      'id': 'pc-session-test-001',
      'session_mode': 'standard',
      'created_at': '2026-12-02T00:01:03.696807+00:00',
      'revoked_at': null,
    },
  ];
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

  testWidgets('allievo vede sessioni PC e invia Revoca', (tester) async {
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

    final fake = _FakePcSessions();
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

    expect(find.byKey(const Key('collega_pc_sessions_title')), findsOneWidget);
    expect(
      find.byKey(const Key('collega_pc_session_pc-session-test-001')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('collega_pc_revoke_pc-session-test-001')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('collega_pc_revoke_pc-session-test-001')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collega_pc_revoke_confirm')), findsOneWidget);
    await tester.tap(find.byKey(const Key('collega_pc_revoke_confirm')));
    await tester.pumpAndSettle();

    expect(fake.revoked, ['pc-session-test-001']);
    expect(find.byKey(const Key('collega_pc_sessions_empty')), findsOneWidget);
    expect(
      find.textContaining('Sessione computer revocata'),
      findsOneWidget,
    );
  });
}
