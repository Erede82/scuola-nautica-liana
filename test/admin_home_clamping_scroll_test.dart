import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/widgets/welcome_static_shell_layout.dart';

Future<void> _pumpAdminIos(WidgetTester tester) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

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
}

void _clearPlatformOverride() {
  debugDefaultTargetPlatformOverride = null;
}

void main() {
  testWidgets(
    'AdminHome iOS: griglia fissa senza scroll, Impostazioni visibile',
    (tester) async {
      try {
        await _pumpAdminIos(tester);

        expect(find.byType(CustomScrollView), findsNothing);
        final grid = tester.widget<GridView>(find.byType(GridView));
        expect(grid.physics, isA<NeverScrollableScrollPhysics>());

        expect(find.text('Pannello amministrativo'), findsOneWidget);
        expect(find.text('Allievi'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('admin-module-settings')).hitTestable(),
          findsOneWidget,
        );
        expect(find.text('Impostazioni'), findsOneWidget);

        // Drag non deve spostare offset (nessuno scroll).
        final scrollable = find.byType(Scrollable);
        if (scrollable.evaluate().isNotEmpty) {
          final position = tester.state<ScrollableState>(scrollable.first).position;
          final before = position.pixels;
          await tester.drag(find.byType(GridView), const Offset(0, -120));
          await tester.pump();
          expect(position.pixels, before);
        }

        final capriBoxes = tester
            .widgetList<ColoredBox>(find.byType(ColoredBox))
            .where((w) => w.color == WelcomeStaticShellLayout.fallbackBg);
        expect(capriBoxes, isEmpty);
      } finally {
        _clearPlatformOverride();
      }
    },
  );

  test('index.html mantiene underlay e splash solo all\'avvio', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html.contains('liana-canvas-underlay'), isTrue);
    expect(html.contains('#liana-splash'), isTrue);
    expect(html.contains('background-color: #00BFFF'), isTrue);
    expect(html.contains('background-color: #C7B299'), isTrue);
  });
}
