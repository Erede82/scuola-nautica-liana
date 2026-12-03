import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/admin_home_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';

const _moduleKeys = [
  'admin-module-students',
  'admin-module-practices',
  'admin-module-agenda',
  'admin-module-accounting',
  'admin-module-onlinePayments',
  'admin-module-studyAccess',
  'admin-module-videoCourses',
  'admin-module-settings',
];

const _pageHorizontalPadding = 16.0;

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

int _columnCountFromVisible(WidgetTester tester) {
  final first = tester.getRect(
    find.byKey(const ValueKey<String>('admin-module-students')),
  );
  var columns = 0;
  for (final k in _moduleKeys) {
    final finder = find.byKey(ValueKey<String>(k));
    if (finder.evaluate().isEmpty) break;
    final r = tester.getRect(finder);
    if ((r.top - first.top).abs() < 1.5) {
      columns++;
    } else {
      break;
    }
  }
  return columns;
}

List<Rect> _allModuleRects(WidgetTester tester) {
  return [
    for (final k in _moduleKeys)
      tester.getRect(find.byKey(ValueKey<String>(k))),
  ];
}

void _expectUniformCardSizes(List<Rect> rects) {
  final w0 = rects.first.width;
  final h0 = rects.first.height;
  for (var i = 0; i < rects.length; i++) {
    expect((rects[i].width - w0).abs(), lessThan(1.5), reason: 'larghezza $i');
    expect((rects[i].height - h0).abs(), lessThan(1.5), reason: 'altezza $i');
  }
}

void _expectFourByTwo(List<Rect> rects) {
  expect(rects, hasLength(8));
  final row1Y = rects[0].top;
  final row2Y = rects[4].top;
  expect(row2Y, greaterThan(row1Y + 40));
  for (var i = 0; i < 4; i++) {
    expect((rects[i].top - row1Y).abs(), lessThan(1.5));
    expect((rects[i + 4].top - row2Y).abs(), lessThan(1.5));
  }
  _expectUniformCardSizes(rects);
}

void _expectTwoByFour(List<Rect> rects) {
  expect(rects, hasLength(8));
  expect((rects[0].top - rects[1].top).abs(), lessThan(1.5));
  expect(rects[1].left, greaterThan(rects[0].right));
  expect(rects[2].top, greaterThan(rects[0].top + 30));
  expect(find.byKey(const ValueKey('admin-module-settings')), findsOneWidget);
  _expectUniformCardSizes(rects);
}

void main() {
  group('confini breakpoint viewport (Home fissa)', () {
    for (final case_ in const [
      (Size(390, 844), 2),
      (Size(619, 900), 2),
      (Size(620, 900), 2),
      (Size(979, 900), 2),
      (Size(980, 900), 4),
    ]) {
      final size = case_.$1;
      final expectedCols = case_.$2;
      testWidgets(
        'viewport ${size.width.toInt()}×${size.height.toInt()} → $expectedCols colonne',
        (tester) async {
          await _pumpAdmin(tester, size);

          final cols = _columnCountFromVisible(tester);
          expect(cols, expectedCols);
          expect(AdminHomePage.dashboardColumnCount(size.width), expectedCols);

          final rects = _allModuleRects(tester);
          if (expectedCols == 4) {
            _expectFourByTwo(rects);
          } else {
            _expectTwoByFour(rects);
          }
          expect(find.text('Impostazioni'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  for (final size in const [
    Size(1366, 768),
    Size(1440, 900),
    Size(1920, 1080),
  ]) {
    testWidgets(
      'dashboard desktop ${size.width.toInt()}: 4×2 fissa senza scroll',
      (tester) async {
        await _pumpAdmin(tester, size);
        expect(_columnCountFromVisible(tester), 4);
        final rects = _allModuleRects(tester);
        _expectFourByTwo(rects);
        expect(find.byType(CustomScrollView), findsNothing);
        expect(rects.first.height, greaterThan(100));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('dashboard tablet: 2×4 tutte visibili', (tester) async {
    await _pumpAdmin(tester, const Size(768, 1024));
    expect(_columnCountFromVisible(tester), 2);
    _expectTwoByFour(_allModuleRects(tester));
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(430, 932)]) {
    testWidgets(
      'dashboard mobile ${size.width.toInt()}: 2×4 fissa senza scroll',
      (tester) async {
        await _pumpAdmin(tester, size);
        expect(_columnCountFromVisible(tester), 2);
        _expectTwoByFour(_allModuleRects(tester));
        final grid = tester.widget<GridView>(find.byType(GridView));
        expect(grid.physics, isA<NeverScrollableScrollPhysics>());
        expect(tester.takeException(), isNull);
      },
    );
  }

  test('formula altezza: riempie il body senza scroll', () {
    final short = AdminHomePage.moduleMainAxisExtent(
      columns: 4,
      bodyHeight: 500,
    );
    final mid = AdminHomePage.moduleMainAxisExtent(columns: 4, bodyHeight: 700);
    final tall = AdminHomePage.moduleMainAxisExtent(
      columns: 4,
      bodyHeight: 1200,
    );
    expect(short, greaterThanOrEqualTo(120));
    expect(mid, greaterThan(short));
    expect(tall, greaterThan(mid));
    expect(tall, lessThanOrEqualTo(480));

    final mobile = AdminHomePage.moduleMainAxisExtent(
      columns: 2,
      bodyHeight: 700,
    );
    expect(mobile, greaterThanOrEqualTo(72));
    expect(AdminHomePage.dashboardRowCount(2), 4);
    expect(AdminHomePage.dashboardRowCount(4), 2);
  });
}
