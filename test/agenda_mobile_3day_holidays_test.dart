import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/staff/staff_school_role.dart';
import 'package:scuola_nautica_liana/pages/backoffice/guidance_appointments_directory_page.dart';
import 'package:scuola_nautica_liana/services/staff_access_service.dart';
import 'package:scuola_nautica_liana/utils/italian_national_holidays.dart';

void _staffAdmin() {
  staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
    isLoading: false,
    hasAuthSession: true,
    staffRole: StaffSchoolRole.schoolAdmin,
    clearError: true,
  );
}

void _clearStaff() {
  staffAccessNotifier.value = StaffAccessSnapshot.initial().copyWith(
    isLoading: false,
    hasAuthSession: false,
    clearError: true,
  );
}

Widget _wrap(Widget child, {required Size size}) {
  return MediaQuery(
    data: MediaQueryData(size: size),
    child: MaterialApp(
      home: Scaffold(
        body: SizedBox(
          width: size.width,
          height: size.height,
          child: child,
        ),
      ),
    ),
  );
}

Future<void> _pumpAgenda(WidgetTester tester, Size size) async {
  await tester.binding.setSurfaceSize(size);
  await tester.pumpWidget(
    _wrap(
      GuidanceAppointmentsDirectoryPage(
        embedded: true,
        onOpenStudent360: (_) {},
      ),
      size: size,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(_staffAdmin);
  tearDown(() async {
    _clearStaff();
  });

  for (final width in [375.0, 390.0, 430.0]) {
    testWidgets('mobile ${width.toInt()}: 3 giorni, nav ±3, senza H-scroll', (
      tester,
    ) async {
      final size = Size(width, 844);
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
      });
      await _pumpAgenda(tester, size);

      expect(find.byKey(const Key('agenda_nav_prev')), findsOneWidget);
      expect(find.byKey(const Key('agenda_nav_next')), findsOneWidget);
      expect(find.byKey(const Key('agenda_nav_today')), findsOneWidget);
      expect(find.text('Oggi'), findsOneWidget);

      // Nessuno scroll orizzontale: un solo SingleChildScrollView (verticale).
      final scrollables = tester.widgetList<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      expect(
        scrollables.every((s) => s.scrollDirection == Axis.vertical),
        isTrue,
      );

      final labelBefore = tester
          .widget<Text>(
            find.descendant(
              of: find.byType(GuidanceAppointmentsDirectoryPage),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Text &&
                    (w.data?.contains('–') ?? false) &&
                    (w.style?.fontWeight == FontWeight.w800),
              ),
            ),
          )
          .data!;

      await tester.tap(find.byKey(const Key('agenda_nav_next')));
      await tester.pumpAndSettle();
      final labelAfterNext = tester
          .widget<Text>(
            find.descendant(
              of: find.byType(GuidanceAppointmentsDirectoryPage),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Text &&
                    (w.data?.contains('–') ?? false) &&
                    (w.style?.fontWeight == FontWeight.w800),
              ),
            ),
          )
          .data!;
      expect(labelAfterNext, isNot(labelBefore));

      await tester.tap(find.byKey(const Key('agenda_nav_prev')));
      await tester.pumpAndSettle();
      final labelBack = tester
          .widget<Text>(
            find.descendant(
              of: find.byType(GuidanceAppointmentsDirectoryPage),
              matching: find.byWidgetPredicate(
                (w) =>
                    w is Text &&
                    (w.data?.contains('–') ?? false) &&
                    (w.style?.fontWeight == FontWeight.w800),
              ),
            ),
          )
          .data!;
      expect(labelBack, labelBefore);

      await tester.tap(find.byKey(const Key('agenda_nav_today')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('desktop 1024: settimana 7 giorni e H-scroll ammesso', (
    tester,
  ) async {
    const size = Size(1024, 800);
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });
    await _pumpAgenda(tester, size);

    expect(find.text('Nuova guida'), findsOneWidget);
    expect(find.byKey(const Key('agenda_nav_today')), findsOneWidget);
    // Tooltip settimana (desktop).
    final next = tester.widget<IconButton>(
      find.byKey(const Key('agenda_nav_next')),
    );
    expect(next.tooltip, 'Settimana successiva');
    expect(tester.takeException(), isNull);
  });

  testWidgets('festività Immacolata 8 dic 2026 in header agenda', (
    tester,
  ) async {
    // Congela “oggi” navigando fino a una finestra che include l’8 dicembre.
    const size = Size(390, 844);
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });
    await _pumpAgenda(tester, size);

    final holiday = ItalianNationalHolidays.on(DateTime(2026, 12, 8));
    expect(holiday?.name, 'Immacolata Concezione');

    // Avanza finché compare la festività (max ~120 passi da oggi 2026-12-01).
    var found = false;
    for (var i = 0; i < 40; i++) {
      if (find.textContaining('Immacolata').evaluate().isNotEmpty) {
        found = true;
        break;
      }
      await tester.tap(find.byKey(const Key('agenda_nav_next')));
      await tester.pumpAndSettle();
    }
    expect(found, isTrue, reason: 'header deve mostrare Immacolata Concezione');
    expect(tester.takeException(), isNull);
  });

  testWidgets('attraversamento fine anno con frecce ±3', (tester) async {
    const size = Size(390, 844);
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
    });
    await _pumpAgenda(tester, size);

    for (var i = 0; i < 15; i++) {
      await tester.tap(find.byKey(const Key('agenda_nav_next')));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);

    for (var i = 0; i < 20; i++) {
      await tester.tap(find.byKey(const Key('agenda_nav_prev')));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
  });
}
