import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/widgets/branded_app_bar_title.dart';

void main() {
  testWidgets('titoli lunghi restano su una sola riga su iPhone stretto', (
    tester,
  ) async {
    const titles = ['Guide / Agenda', 'Contabilità', 'Allievi'];

    for (final title in titles) {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            padding: EdgeInsets.only(top: 47, bottom: 34),
          ),
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                return Scaffold(
                  appBar: lianaAppBar(
                    context: context,
                    title: title,
                    automaticallyImplyLeading: false,
                    leading: IconButton(
                      icon: const Icon(Icons.menu_rounded),
                      onPressed: () {},
                    ),
                    moduleNavPrev: IconButton(
                      onPressed: () {},
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    moduleNavNext: IconButton(
                      onPressed: () {},
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                    actions: [
                      IconButton(
                        onPressed: () {},
                        icon: const Icon(Icons.notifications_outlined),
                      ),
                    ],
                  ),
                  body: const SizedBox.shrink(),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final text = tester.widget<Text>(find.text(title));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);

      final rect = tester.getRect(find.text(title));
      // Una sola riga: altezza testo compatibile con toolbar, non due linee.
      expect(rect.height, lessThan(28));
    }
  });
}
