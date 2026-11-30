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
}
