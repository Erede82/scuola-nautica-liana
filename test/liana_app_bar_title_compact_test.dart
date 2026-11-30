import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/widgets/branded_app_bar_title.dart';

void main() {
  test('compact category UI labels', () {
    expect(
      lianaQuizExamAppBarTitle('Entro le 12 miglia motore'),
      'Quiz esame — Entro le 12 M.',
    );
    expect(
      lianaCompactUiCategoryLabel('Oltre le 12 miglia motore'),
      'Oltre le 12 M.',
    );
  });

  testWidgets('lianaAppBar: Scaffold non raddoppia inset (no blu eccessivo)', (
    tester,
  ) async {
    const top = 47.0;
    late double preferred;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          padding: EdgeInsets.only(top: top, bottom: 34),
        ),
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              final bar = lianaAppBar(context: context, title: 'Test');
              preferred = bar.preferredSize.height;
              return Scaffold(appBar: bar, body: const SizedBox.shrink());
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // PreferredSize = toolbar − pull; Scaffold somma padding.top → chrome totale.
    expect(
      preferred,
      closeTo(kLianaAppBarToolbarHeight - kLianaAppBarOpticalPullPx, 0.5),
    );
    final painted = tester.getRect(find.byType(AppBar));
    expect(
      painted.height,
      closeTo(top + kLianaAppBarToolbarHeight - kLianaAppBarOpticalPullPx, 0.5),
    );
    expect(find.text('Test'), findsOneWidget);
  });
}
