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
  // Deve avvenire prima della verifica invarianti del binding (non solo tearDown).
  debugDefaultTargetPlatformOverride = null;
}

String _physicsChain(ScrollPhysics physics) {
  final chain = <String>[];
  ScrollPhysics? p = physics;
  while (p != null) {
    chain.add(p.runtimeType.toString());
    p = p.parent;
  }
  return chain.join(' > ');
}

void main() {
  testWidgets(
    'AdminHome iOS: ClampingScrollPhysics e scroll fino a Impostazioni',
    (tester) async {
      try {
        await _pumpAdminIos(tester);

        final csv = tester.widget<CustomScrollView>(
          find.byType(CustomScrollView),
        );
        final ctx = tester.element(find.byType(CustomScrollView));
        final behavior = ScrollConfiguration.of(ctx).getScrollPhysics(ctx);
        final effective = csv.physics!.applyTo(behavior);
        final chain = _physicsChain(effective);

        expect(behavior, isA<ClampingScrollPhysics>());
        expect(chain.contains('ClampingScrollPhysics'), isTrue);
        expect(
          chain.contains('BouncingScrollPhysics'),
          isFalse,
          reason: 'Home admin non deve bounce su iOS (rivela Capri sotto)',
        );

        expect(find.text('Pannello amministrativo'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Impostazioni'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('admin-module-settings')).hitTestable(),
          findsOneWidget,
        );
      } finally {
        _clearPlatformOverride();
      }
    },
  );

  testWidgets(
    'AdminHome iOS: drag oltre i limiti non crea overscroll elastico',
    (tester) async {
      try {
        await _pumpAdminIos(tester);

        final scrollableFinder = find.byType(Scrollable).first;
        final position = tester.state<ScrollableState>(scrollableFinder).position;

        await tester.drag(scrollableFinder, const Offset(0, 400));
        await tester.pump();
        expect(position.pixels, greaterThanOrEqualTo(0.0));
        expect(position.pixels, lessThanOrEqualTo(position.maxScrollExtent));

        await tester.scrollUntilVisible(
          find.text('Impostazioni'),
          240,
          scrollable: scrollableFinder,
        );
        await tester.pumpAndSettle();
        await tester.drag(scrollableFinder, const Offset(0, -500));
        await tester.pump();
        expect(position.pixels, greaterThanOrEqualTo(0.0));
        expect(position.pixels, lessThanOrEqualTo(position.maxScrollExtent));

        final capriBoxes = tester
            .widgetList<ColoredBox>(find.byType(ColoredBox))
            .where((w) => w.color == WelcomeStaticShellLayout.fallbackBg);
        expect(capriBoxes, isEmpty);
      } finally {
        _clearPlatformOverride();
      }
    },
  );

  test('index.html pin viewport e underlay anti-Capri', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html.contains('position: fixed'), isTrue);
    expect(html.contains('overscroll-behavior-y: none'), isTrue);
    expect(html.contains('liana-canvas-underlay'), isTrue);
    expect(html.contains('touch-action: manipulation'), isTrue);
    expect(html.contains('background-color: #C7B299'), isTrue);
    expect(html.contains('#liana-splash'), isTrue);
    expect(html.contains('background-color: #00BFFF'), isTrue);
  });
}
