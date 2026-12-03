import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

void main() {
  testWidgets('AdminHome: drawer solo da hamburger, no edge-drag', (
    tester,
  ) async {
    staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
      isLoading: false,
      hasAuthSession: true,
      staffRole: StaffSchoolRole.schoolAdmin,
      clearError: true,
    );
    addTearDown(() {
      staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
        isLoading: false,
        hasAuthSession: false,
        clearError: true,
      );
    });

    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });

    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(top: 47, bottom: 34),
        ),
        child: MaterialApp(home: AdminHomePage()),
      ),
    );
    await tester.pumpAndSettle();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.drawerEnableOpenDragGesture, isFalse);

    // Hamburger apre ancora il drawer.
    await tester.tap(find.byTooltip('Apri il menu'));
    await tester.pumpAndSettle();
    expect(find.text('Area amministrativa'), findsOneWidget);
  });

  test('index.html blocca overscroll e pinna flutter-view', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html.contains('overscroll-behavior: none'), isTrue);
    expect(html.contains('overscroll-behavior-x: none'), isTrue);
    expect(html.contains('overscroll-behavior-y: none'), isTrue);
    expect(html.contains('liana-canvas-underlay'), isTrue);
    expect(html.contains('flutter-view'), isTrue);
    expect(html.contains('background-color: #C7B299'), isTrue);
    expect(html.contains('position: fixed'), isTrue);
  });
}
