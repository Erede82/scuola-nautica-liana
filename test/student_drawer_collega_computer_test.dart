import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice_enums.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/models/student_session.dart';
import 'package:scuola_nautica_liana/pages/collega_computer_page.dart';
import 'package:scuola_nautica_liana/services/demo_student_enrollment.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/services/student_area_context.dart';
import 'package:scuola_nautica_liana/widgets/student_home_sidebar.dart';

StudentSession _student(StudentRegistrationStatus status) {
  return StudentSession(
    studentId: 'stu-drawer-1',
    firstName: 'Ada',
    lastName: 'Lovelace',
    email: 'ada@example.com',
    enrolledCoursePath: EnrollmentCoursePath.entro12Miglia,
    registrationStatus: status,
  );
}

Future<void> _pumpSidebar(
  WidgetTester tester, {
  required StudentRegistrationStatus? status,
  StaffSchoolRole? staffRole,
  bool isStaffPreview = false,
  bool? offerScannerOverride,
}) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  if (status == null) {
    clearStudentSession();
  } else {
    applyStudentSession(_student(status));
  }
  staffAccessNotifier.value = StaffAccessSnapshot(
    isLoading: false,
    hasAuthSession: true,
    staffRole: staffRole,
  );
  addTearDown(() {
    clearStudentSession();
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: false,
    );
  });

  await tester.pumpWidget(
    MaterialApp(
      home: StudentAreaContext(
        mode: isStaffPreview
            ? StudentAreaMode.staffPreview
            : StudentAreaMode.normal,
        readOnly: isStaffPreview,
        child: Scaffold(
          body: SizedBox(
            width: 300,
            child: StudentHomeSidebar(
              closeDrawerOnNavigate: false,
              onOpenPlaceholder: (title, message, icon) {},
              offerScannerOverride: offerScannerOverride,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('active phone: voce Collega un computer e scanner raggiungibile', (
    tester,
  ) async {
    await _pumpSidebar(
      tester,
      status: StudentRegistrationStatus.active,
      offerScannerOverride: true,
    );
    expect(find.byKey(const Key('drawer_collega_computer')), findsOneWidget);
    expect(find.text('Collega un computer'), findsOneWidget);

    await tester.tap(find.byKey(const Key('drawer_collega_computer')));
    await tester.pumpAndSettle();
    expect(find.byType(CollegaComputerPage), findsOneWidget);
    expect(find.text('Apri scanner'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(CollegaComputerPage), findsNothing);
  });

  testWidgets('active desktop: voce Collega assente', (tester) async {
    await _pumpSidebar(
      tester,
      status: StudentRegistrationStatus.active,
      offerScannerOverride: false,
    );
    expect(find.byKey(const Key('drawer_collega_computer')), findsNothing);
    expect(find.text('Collega un computer'), findsNothing);
  });

  testWidgets('pending: voce assente', (tester) async {
    await _pumpSidebar(
      tester,
      status: StudentRegistrationStatus.pending,
      offerScannerOverride: true,
    );
    expect(find.byKey(const Key('drawer_collega_computer')), findsNothing);
    expect(find.text('Collega un computer'), findsNothing);
  });

  testWidgets('staff: voce assente', (tester) async {
    await _pumpSidebar(
      tester,
      status: StudentRegistrationStatus.active,
      staffRole: StaffSchoolRole.schoolAdmin,
      offerScannerOverride: true,
    );
    expect(find.byKey(const Key('drawer_collega_computer')), findsNothing);
  });

  testWidgets('anteprima staff: voce assente', (tester) async {
    await _pumpSidebar(
      tester,
      status: StudentRegistrationStatus.active,
      isStaffPreview: true,
      offerScannerOverride: true,
    );
    // In preview il blocco account non include la voce QR.
    expect(find.byKey(const Key('drawer_collega_computer')), findsNothing);
    expect(find.text('Collega un computer'), findsNothing);
  });
}
