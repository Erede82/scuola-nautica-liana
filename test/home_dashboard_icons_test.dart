import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/widgets/dashboard_action_card.dart';

/// Contratto icone Home allievo: varianti rounded leggibili sul box logoBlue.
void main() {
  test('home_page non usa outlined per Quiz/Guida/Extra', () {
    final src = File('lib/pages/home_page.dart').readAsStringSync();
    expect(src.contains('Icons.directions_boat_outlined'), isFalse);
    expect(src.contains('Icons.explore_outlined'), isFalse);
    expect(src.contains('Icons.videocam_outlined'), isFalse);
    expect(src.contains('Icons.videocam_rounded'), isFalse);
    expect(src.contains('Icons.directions_boat_rounded'), isTrue);
    expect(src.contains('Icons.explore_rounded'), isTrue);
    expect(src.contains('Icons.video_library_rounded'), isTrue);
    expect(src.contains('Icons.qr_code_2_rounded'), isTrue);
  });

  testWidgets('card brand Quiz/Guida/Extra/QR espongono IconData rounded', (
    tester,
  ) async {
    const quiz = Icons.directions_boat_rounded;
    const guida = Icons.explore_rounded;
    const extra = Icons.video_library_rounded;
    const qr = Icons.qr_code_2_rounded;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GridView.count(
            crossAxisCount: 2,
            children: const [
              DashboardActionCard(
                dense: true,
                title: 'Quiz',
                subtitle: 'test',
                useStudentBrandStyle: true,
                icon: quiz,
                onTap: _noop,
              ),
              DashboardActionCard(
                dense: true,
                title: 'Guida',
                subtitle: 'test',
                useStudentBrandStyle: true,
                icon: guida,
                onTap: _noop,
              ),
              DashboardActionCard(
                dense: true,
                title: 'Extra',
                subtitle: 'test',
                useStudentBrandStyle: true,
                icon: extra,
                onTap: _noop,
              ),
              DashboardActionCard(
                dense: true,
                title: 'QR-Code',
                subtitle: 'test',
                useStudentBrandStyle: true,
                icon: qr,
                onTap: _noop,
              ),
            ],
          ),
        ),
      ),
    );

    final cards = tester
        .widgetList<DashboardActionCard>(find.byType(DashboardActionCard))
        .toList();
    expect(cards.map((c) => c.icon), [quiz, guida, extra, qr]);

    for (final iconData in [quiz, guida, extra, qr]) {
      expect(
        find.byWidgetPredicate(
          (w) => w is Icon && w.icon == iconData && w.color == Colors.white,
        ),
        findsOneWidget,
      );
    }
  });
}

void _noop() {}
