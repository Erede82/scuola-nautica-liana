import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/repositories/backoffice/backoffice_repository_mock.dart';
import 'package:scuola_nautica_liana/services/device_login_scheda_qr_status.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/widgets/backoffice/student_360_qr_access_section.dart';

StudentAdmin360View _view({
  required StudentRegistrationStatus status,
  bool isTest = false,
  String? authId = 'auth-demo',
}) {
  return StudentAdmin360View(
    profile: StudentProfile(
      id: 'stu-qr-test',
      firstName: 'Rossi',
      lastName: 'Vin',
      enrolledCoursePath: EnrollmentCoursePath.entro12Miglia,
      registrationStatus: status,
      linkedAuthUserId: authId,
      isTestAccount: isTest,
    ),
    studyProgress: const StudentStudyProgressBundle(
      studentId: 'stu-qr-test',
      assignedLessons: [],
      sheetUnlocks: [],
      examAccessByCategory: [],
      errorReviewAssignments: [],
    ),
    appointments: const [],
    examSummary: const StudentExamSummary(
      studentId: 'stu-qr-test',
      theoryAttempts: [],
      practicalAttempts: [],
    ),
    financialSummary: const StudentFinancialSummary(
      studentId: 'stu-qr-test',
      registrationFeeCents: 0,
      currencyCode: 'EUR',
      totalPaidCents: 0,
      remainingBalanceCents: 0,
    ),
    payments: const [],
  );
}

Future<void> _pump(
  WidgetTester tester, {
  required StudentAdmin360View view,
  StudentSchedaQrSessionsCapability sessions =
      StudentSchedaQrSessionsCapability.unsupportedByStaffApi,
  int? activeSessions,
  DateTime? lastLink,
  Future<void> Function()? onRevoke,
  StaffSchoolRole? role = StaffSchoolRole.schoolAdmin,
}) async {
  staffAccessNotifier.value = StaffAccessSnapshot(
    isLoading: false,
    hasAuthSession: true,
    staffRole: role,
  );
  addTearDown(() {
    staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
      isLoading: false,
      hasAuthSession: false,
      clearError: true,
    );
  });

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Student360QrAccessSection(
            view: view,
            repository: BackofficeRepositoryMock(),
            onRefreshDetail: ([_]) async {},
            sessionsCapability: sessions,
            activePcSessionCount: activeSessions,
            lastPcLinkAt: lastLink,
            onRevokePcSessions: onRevoke,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pending + TEST mostra non disponibile e motivo', (tester) async {
    await _pump(
      tester,
      view: _view(
        status: StudentRegistrationStatus.pending,
        isTest: true,
      ),
    );
    expect(find.text('Accesso QR computer'), findsOneWidget);
    expect(find.byKey(const ValueKey('student-360-qr-status')), findsOneWidget);
    expect(find.text('Non disponibile'), findsWidgets);
    expect(find.byKey(const ValueKey('student-360-qr-reason')), findsOneWidget);
    expect(find.textContaining('non attiva'), findsOneWidget);
    expect(find.textContaining('Sì (non blocca il QR)'), findsOneWidget);
    expect(find.byKey(const ValueKey('student-360-qr-activate')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('student-360-qr-sessions-unsupported')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('student-360-qr-revoke')), findsNothing);
  });

  testWidgets('active mostra disponibile; no activate', (tester) async {
    await _pump(
      tester,
      view: _view(status: StudentRegistrationStatus.active, isTest: true),
    );
    expect(find.text('Disponibile'), findsWidgets);
    expect(find.byKey(const ValueKey('student-360-qr-reason')), findsNothing);
    expect(find.byKey(const ValueKey('student-360-qr-activate')), findsNothing);
  });

  testWidgets('iscrizione non idonea (sospeso) senza CTA activate', (
    tester,
  ) async {
    await _pump(
      tester,
      view: _view(status: StudentRegistrationStatus.suspended),
    );
    expect(find.text('Non disponibile'), findsWidgets);
    expect(find.byKey(const ValueKey('student-360-qr-activate')), findsNothing);
  });

  testWidgets('sessioni + revoca solo con capability staff e callback', (
    tester,
  ) async {
    var revoked = false;
    await _pump(
      tester,
      view: _view(status: StudentRegistrationStatus.active),
      sessions: StudentSchedaQrSessionsCapability.staffListAndRevoke,
      activeSessions: 2,
      lastLink: DateTime(2026, 12, 1),
      onRevoke: () async {
        revoked = true;
      },
    );
    expect(find.byKey(const ValueKey('student-360-qr-sessions')), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.byKey(const ValueKey('student-360-qr-revoke')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('student-360-qr-revoke')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('student-360-qr-confirm-revoke')));
    await tester.pumpAndSettle();
    expect(revoked, isTrue);
  });

  testWidgets('staff senza ruolo privilegiato: niente activate escalate', (
    tester,
  ) async {
    await _pump(
      tester,
      view: _view(status: StudentRegistrationStatus.pending),
      role: null,
    );
    expect(find.byKey(const ValueKey('student-360-qr-activate')), findsNothing);
  });
}
