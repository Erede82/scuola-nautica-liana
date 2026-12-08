import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/backoffice/backoffice_enums.dart';
import 'package:scuola_nautica_liana/domain/course_taxonomy.dart';
import 'package:scuola_nautica_liana/models/student_session.dart';
import 'package:scuola_nautica_liana/pages/collega_computer_page.dart';
import 'package:scuola_nautica_liana/services/demo_student_enrollment.dart';
import 'package:scuola_nautica_liana/services/device_login_challenge_memory.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

void main() {
  tearDown(() {
    studentSession.value = null;
    staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
      isLoading: false,
      hasAuthSession: false,
    );
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    required bool offerScanner,
  }) async {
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
          offerScannerOverride: offerScanner,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('smartphone: scanner + idle 5m, senza elenco/revoca', (
    tester,
  ) async {
    await pumpPage(tester, offerScanner: true);

    expect(find.text('Collega un computer'), findsWidgets);
    expect(find.byKey(const Key('collega_phone_copy')), findsOneWidget);
    expect(
      find.textContaining('Inquadra il QR mostrato sul computer'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('collega_open_scanner')), findsOneWidget);
    expect(find.text('Apri scanner'), findsOneWidget);
    expect(find.byKey(const Key('collega_open_pc_qr')), findsNothing);
    expect(find.byKey(const Key('collega_idle_hint')), findsOneWidget);
    expect(find.textContaining('5 minuti'), findsOneWidget);

    expect(find.text('Computer collegati'), findsNothing);
    expect(find.textContaining('Gestisci e revoca'), findsNothing);
    expect(find.text('Revoca'), findsNothing);
    expect(find.byKey(const Key('collega_pc_sessions_title')), findsNothing);
    expect(find.byKey(const Key('collega_pc_sessions_expand')), findsNothing);
    expect(find.text('Incolla'), findsNothing);
    expect(find.text('Verifica codice'), findsNothing);
  });

  testWidgets('desktop: no scanner, CTA mostra QR PC', (tester) async {
    await pumpPage(tester, offerScanner: false);

    expect(find.byKey(const Key('collega_desktop_copy')), findsOneWidget);
    expect(find.byKey(const Key('collega_open_scanner')), findsNothing);
    expect(find.text('Apri scanner'), findsNothing);
    expect(find.byKey(const Key('collega_open_pc_qr')), findsOneWidget);
    expect(
      find.text('Mostra QR allievi su questo computer'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('collega_idle_hint')), findsOneWidget);
  });

  testWidgets('navigazione diretta desktop: nessun scanner improprio', (
    tester,
  ) async {
    await pumpPage(tester, offerScanner: false);
    expect(find.byType(CollegaComputerPage), findsOneWidget);
    expect(find.byKey(const Key('collega_open_scanner')), findsNothing);
    expect(find.byKey(const Key('collega_confirm')), findsNothing);
  });
}
