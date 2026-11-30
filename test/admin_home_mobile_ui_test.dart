import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

Future<void> _pumpAdmin(WidgetTester tester, Size viewport) async {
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

Future<void> _scrollLastModuleIntoView(WidgetTester tester) async {
  // Elenco verticale / griglia: scroll fino a Impostazioni.
  final last = find.text('Impostazioni');
  await tester.scrollUntilVisible(
    last,
    240,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('admin-module-settings')), findsOneWidget);
  expect(last.hitTestable(), findsOneWidget);
}

void main() {
  group('BO-UI.1 pannello amministrativo responsive', () {
    for (final size in const [Size(390, 844), Size(430, 932)]) {
      testWidgets(
        'mobile ${size.width.toInt()}×${size.height.toInt()}: scroll senza overflow',
        (tester) async {
          await _pumpAdmin(tester, size);

          expect(find.text('Pannello amministrativo'), findsOneWidget);
          expect(find.text('Moduli gestionali'), findsOneWidget);
          expect(find.text('Nuova pratica'), findsOneWidget);
          expect(find.text('Allievi'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await _scrollLastModuleIntoView(tester);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('mobile 390: elenco card senza carosello home', (tester) async {
      await _pumpAdmin(tester, const Size(390, 844));
      expect(find.text('Allievi'), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-modules-next')), findsNothing);
      expect(find.byKey(const ValueKey('admin-modules-prev')), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Pratiche'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pratiche'), findsOneWidget);
      await _scrollLastModuleIntoView(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('mobile 390: frecce AppBar tra moduli', (tester) async {
      await _pumpAdmin(tester, const Size(390, 844));
      await tester.tap(find.text('Allievi').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('admin-module-nav-next')), findsOneWidget);
      expect(find.byKey(const ValueKey('admin-module-nav-prev')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('admin-module-nav-next')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Pratiche')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('admin-module-nav-prev')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text('Allievi')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('logo intero sotto la status bar su iPhone', (tester) async {
      const size = Size(390, 844);
      const topInset = 47.0;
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
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      tester.view.padding = const FakeViewPadding(top: topInset, bottom: 34);
      tester.view.viewPadding = const FakeViewPadding(
        top: topInset,
        bottom: 34,
      );
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);

      await tester.pumpWidget(const MaterialApp(home: AdminHomePage()));
      await tester.pumpAndSettle();

      final bar = tester.getRect(find.byType(AppBar));
      final logo = tester.getRect(
        find.descendant(of: find.byType(AppBar), matching: find.byType(Image)),
      );
      // Optical pull: logo sale dentro l'inset ma resta sotto la fascia status (~20).
      expect(logo.top, greaterThanOrEqualTo(topInset - 26));
      expect(logo.top, greaterThanOrEqualTo(18));
      expect(logo.bottom, lessThanOrEqualTo(bar.bottom));
      expect(logo.left, greaterThanOrEqualTo(bar.left));
      expect(logo.right, lessThanOrEqualTo(bar.right));
      expect(logo.height, 26);
      // Chrome dipinto: inset + 44 − pull 26 (Scaffold non raddoppia inset).
      expect(bar.height, closeTo(topInset + 44 - 26, 0.5));
      expect(find.text('Pannello amministrativo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tablet 768×1024: moduli raggiungibili senza overflow', (
      tester,
    ) async {
      await _pumpAdmin(tester, const Size(768, 1024));

      expect(find.text('Pannello amministrativo'), findsOneWidget);
      expect(find.text('Nuova pratica'), findsOneWidget);
      expect(find.text('Allievi'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await _scrollLastModuleIntoView(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('desktop 1366×768: header affiancato e moduli visibili', (
      tester,
    ) async {
      await _pumpAdmin(tester, const Size(1366, 768));

      expect(find.text('Pannello amministrativo'), findsOneWidget);
      expect(find.text('Moduli gestionali'), findsOneWidget);
      expect(find.text('Nuova pratica'), findsOneWidget);
      expect(find.text('Allievi'), findsOneWidget);
      expect(find.text('Impostazioni'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
