import 'dart:io';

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
      data: MediaQueryData(
        size: viewport,
        // iPhone PWA: inset top tipico (sentinel/layout 47).
        padding: const EdgeInsets.only(top: 47, bottom: 34),
      ),
      child: const MaterialApp(home: AdminHomePage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('anti-regressione layout/nav', () {
    for (final size in const [
      Size(375, 812),
      Size(390, 844),
      Size(430, 932),
    ]) {
      testWidgets('admin ${size.width.toInt()}: drawer + logo + PopScope', (
        tester,
      ) async {
        await _pumpAdmin(tester, size);
        expect(tester.takeException(), isNull);

        final pop = tester.widget<PopScope<dynamic>>(find.byType(PopScope));
        expect(pop.canPop, isFalse);

        await tester.tap(find.byTooltip('Apri il menu'));
        await tester.pumpAndSettle();

        final drawer = tester.widget<Drawer>(find.byType(Drawer));
        expect(drawer.width, isNotNull);
        expect(drawer.width!, lessThanOrEqualTo(304));
        expect(drawer.width!, greaterThanOrEqualTo(280));
        expect(drawer.width!, lessThanOrEqualTo(size.width * 0.85));
        expect(find.text('Area amministrativa'), findsOneWidget);
        expect(find.textContaining('Scuola Nautica'), findsWidgets);
        expect(find.text('QR Code'), findsOneWidget);
        expect(find.byType(BackofficeHorizontalSectionBar), findsNothing);
        // Header drawer: logo salito nell'inset (niente banda blu vuota da SafeArea).
        final drawerLogo = tester.getRect(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.byType(Image),
          ).first,
        );
        expect(drawerLogo.top, lessThan(47), reason: '${size.width}');
        expect(drawerLogo.top, greaterThanOrEqualTo(12), reason: '${size.width}');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('admin modulo: AppBar unica + Home, no overflow', (
      tester,
    ) async {
      await _pumpAdmin(tester, const Size(390, 844));
      await tester.tap(find.text('Allievi').first);
      await tester.pumpAndSettle();
      expect(find.byType(BackofficeHorizontalSectionBar), findsNothing);
      expect(find.byKey(const ValueKey('admin-module-home')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    test('Home studente sorgente: PopScope canPop false', () {
      final src = File(
        '${Directory.current.path}/lib/pages/home_page.dart',
      ).readAsStringSync();
      expect(src, contains('PopScope('));
      expect(src, contains('canPop: false'));
    });
  });
}
