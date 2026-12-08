import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/app_root_navigator.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';
import 'package:scuola_nautica_liana/pages/home_page.dart';
import 'package:scuola_nautica_liana/services/demo_student_enrollment.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/widgets/device_login/device_login_admin_pc_qr_panel.dart';
import 'package:scuola_nautica_liana/widgets/student_home_sidebar.dart';

void main() {
  tearDown(() {
    staffAccessNotifier.value = StaffAccessSnapshot.initial();
    studentSession.value = null;
  });

  testWidgets(
    'navigateAdminPcAfterLogin: pop fino alla root, nessuna AdminHome standalone',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: appRootNavigatorKey,
          home: const Scaffold(body: Text('ROOT_GATE', key: Key('root_gate'))),
        ),
      );

      final nav = appRootNavigatorKey.currentState!;
      nav.push(
        MaterialPageRoute<void>(
          builder: (_) =>
              const Scaffold(body: Text('QR_ADMIN', key: Key('qr_admin'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('qr_admin')), findsOneWidget);

      navigateAdminPcAfterLogin(
        tester.element(find.byKey(const Key('qr_admin'))),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('root_gate')), findsOneWidget);
      expect(find.byKey(const Key('qr_admin')), findsNothing);
      expect(find.byType(AdminHomePage), findsNothing);
      expect(nav.canPop(), isFalse);
    },
  );

  testWidgets(
    'Accesso non consentito senza sessione: CTA non apre HomePage allievo',
    (tester) async {
      staffAccessNotifier.value = const StaffAccessSnapshot(
        isLoading: false,
        hasAuthSession: false,
        staffRole: null,
      );
      studentSession.value = null;

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: appRootNavigatorKey,
          home: const Scaffold(
            body: Text('PUBLIC_WELCOME', key: Key('public_welcome')),
          ),
        ),
      );

      // Simula AdminHome fuori gate (regressione K.5A) sopra la root pubblica.
      appRootNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const AdminHomePage()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Accesso non consentito'), findsOneWidget);
      expect(
        find.byKey(const Key('admin_access_denied_home_cta')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('admin_access_denied_home_cta')));
      await tester.pumpAndSettle();

      expect(find.byType(HomePage), findsNothing);
      expect(find.byType(AdminHomePage), findsNothing);
      expect(find.byKey(const Key('public_welcome')), findsOneWidget);
    },
  );

  testWidgets(
    'Esci sidebar senza sessione: nessun placeholder "Non risulti collegato"',
    (tester) async {
      staffAccessNotifier.value = const StaffAccessSnapshot(
        isLoading: false,
        hasAuthSession: false,
        staffRole: null,
      );
      studentSession.value = null;

      var placeholderOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: appRootNavigatorKey,
          home: Scaffold(
            body: StudentHomeSidebar(
              closeDrawerOnNavigate: false,
              onOpenPlaceholder: (title, message, icon) {
                placeholderOpened = true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('student-drawer-logout')));
      await tester.pumpAndSettle();

      expect(placeholderOpened, isFalse);
      expect(find.textContaining('Non risulti collegato'), findsNothing);
    },
  );

  test('staff school_admin resta distinto da nessuno (sanity ruolo)', () {
    expect(StaffSchoolRole.schoolAdmin, isNot(StaffSchoolRole.staff));
  });
}
