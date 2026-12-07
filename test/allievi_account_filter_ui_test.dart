import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/backoffice_demo_store.dart';
import 'package:scuola_nautica_liana/data/backoffice_mock/school_backoffice_demo_data.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/backoffice/school_management_shell_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

void main() {
  const lucia = SchoolBackofficeDemoData.demoStudentLucia;

  setUp(() {
    staffAccessNotifier.value = const StaffAccessSnapshot(
      isLoading: false,
      hasAuthSession: true,
      staffRole: StaffSchoolRole.schoolAdmin,
    );
    backofficeDemoStore.setStudentTestAccountFlag(
      studentId: lucia,
      isTestAccount: true,
      reason: 'ui filter Gate J.1',
    );
  });

  tearDown(() {
    backofficeDemoStore.setStudentTestAccountFlag(
      studentId: lucia,
      isTestAccount: false,
      reason: 'restore ui filter Gate J.1',
    );
    staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
      isLoading: false,
      hasAuthSession: false,
      clearError: true,
    );
  });

  Future<void> pumpShell(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1366, 768));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(size: Size(1366, 768)),
        child: MaterialApp(
          home: Scaffold(body: SchoolManagementShellPage(embedded: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Ordinari: Lucia TEST assente, Marco presente', (tester) async {
    await pumpShell(tester);
    expect(find.text('Ordinari'), findsWidgets);
    expect(find.text('Marco Verdi'), findsOneWidget);
    expect(find.text('Lucia Bianchi'), findsNothing);
  });

  testWidgets('Test: Lucia visibile, Marco assente', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text('Ordinari').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test').last);
    await tester.pumpAndSettle();
    expect(find.text('Lucia Bianchi'), findsOneWidget);
    expect(find.text('Marco Verdi'), findsNothing);
  });

  testWidgets('Tutti: Lucia e Marco visibili', (tester) async {
    await pumpShell(tester);
    await tester.tap(find.text('Ordinari').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutti').last);
    await tester.pumpAndSettle();
    expect(find.text('Lucia Bianchi'), findsOneWidget);
    expect(find.text('Marco Verdi'), findsOneWidget);
  });
}
