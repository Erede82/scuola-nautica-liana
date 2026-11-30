import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/widgets/backoffice/backoffice_horizontal_section_bar.dart';

Future<void> _asAdmin() async {
  staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
    isLoading: false,
    hasAuthSession: true,
    staffRole: StaffSchoolRole.schoolAdmin,
    clearError: true,
  );
}

Future<void> _pumpAdmin(WidgetTester tester, Size viewport) async {
  await _asAdmin();
  addTearDown(() {
    staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
      isLoading: false,
      hasAuthSession: false,
      clearError: true,
    );
  });
  await tester.binding.setSurfaceSize(viewport);
  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
  });
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: viewport),
      child: const MaterialApp(home: AdminHomePage()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openAllievi(WidgetTester tester) async {
  await tester.tap(find.text('Allievi').first);
  await tester.pumpAndSettle();
}

void main() {
  group('BO-MOBILE.4-A navigazione admin semplificata', () {
    testWidgets('390×844: AppBar unica, Home e drawer, no carosello', (
      tester,
    ) async {
      await _pumpAdmin(tester, const Size(390, 844));
      await _openAllievi(tester);

      expect(find.byType(BackofficeHorizontalSectionBar), findsNothing);
      expect(
        find.byKey(const ValueKey('backoffice-section-scroll-right')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('admin-module-home')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Allievi'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Apri il menu').last);
      await tester.pumpAndSettle();
      expect(find.text('Home admin'), findsOneWidget);
      expect(find.text('QR Code'), findsOneWidget);
      await tester.tap(find.text('Home admin'));
      await tester.pumpAndSettle();
      expect(find.text('Pannello amministrativo'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('430×932: Home da Pratiche torna al pannello', (tester) async {
      await _pumpAdmin(tester, const Size(430, 932));
      // Mobile 1 colonna: Pratiche è la 2ª card del carosello moduli.
      await tester.tap(find.byKey(const ValueKey('admin-modules-next')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pratiche').first);
      await tester.pumpAndSettle();
      expect(find.byType(BackofficeHorizontalSectionBar), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Pratiche'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('admin-module-home')));
      await tester.pumpAndSettle();
      expect(find.text('Pannello amministrativo'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('1366×768: nessun tab carosello moduli', (tester) async {
      await _pumpAdmin(tester, const Size(1366, 768));
      await _openAllievi(tester);
      expect(find.byType(BackofficeHorizontalSectionBar), findsNothing);
      expect(
        find.byKey(const ValueKey('admin-module-tab-students')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
