import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/data/license_catalog.dart';
import 'package:scuola_nautica_liana/domain/ministerial_sheet_integrity.dart';
import 'package:scuola_nautica_liana/domain/ministerial_sheet_reference.dart';

void main() {
  test('il riferimento SIDA è 14 argomenti e 82 schede', () {
    expect(MinisterialSheetReference.topics, hasLength(14));
    expect(MinisterialSheetReference.totalSheets, 82);
    expect(
      MinisterialSheetReference.topics
          .map((topic) => topic.sheets)
          .fold<int>(0, (sum, count) => sum + count),
      82,
    );
    expect(MinisterialSheetReference.topic(1).sheets, 6);
    expect(MinisterialSheetReference.topic(4).sheets, 7);
    expect(MinisterialSheetReference.topic(14).sheets, 9);
    expect(
      MinisterialSheetReference.topic(1).particularActiveQuestions,
      isNull,
    );
    expect(MinisterialSheetReference.topic(3).particularActiveQuestions, 5);
    expect(
      MinisterialSheetReference.topic(3).emptyPositionsInParticularSheet,
      15,
    );
  });

  test('il catalogo app è la griglia sintetica, non le schede SIDA', () {
    final catalog = {
      for (final lesson in LicenseCatalog.patenteMotore.lessons)
        lesson.number: lesson.quizSheets,
    };
    final report = auditSheetCounts(
      licenseCategory: 'A12',
      sheetsByTopic: catalog,
    );
    expect(report.ok, isFalse);
    expect(
      report.format(),
      contains('argomento 1: riferimento SIDA 6 schede, catalogo 24'),
    );
    expect(
      report.format(),
      contains('argomento 4: riferimento SIDA 7 schede, catalogo 28'),
    );
    expect(report.format(), contains('totale schede 328'));
    expect(
      LicenseCatalog.patenteD1.lessons.map((lesson) => lesson.quizSheets),
      LicenseCatalog.patenteMotore.lessons.map((lesson) => lesson.quizSheets),
    );
  });

  test('un catalogo uguale al riferimento passa il controllo dei conteggi', () {
    final report = auditSheetCounts(
      licenseCategory: 'A12',
      sheetsByTopic: MinisterialSheetReference.sheetsByTopic,
    );
    expect(report.ok, isTrue);
  });

  test('duplicati, scheda particolare e posizioni vuote', () {
    final sheets = [
      for (final topic in MinisterialSheetReference.topics)
        for (var number = 1; number <= topic.sheets; number++)
          ObservedLessonSheet(
            licenseCategory: 'A12',
            topic: topic.topic,
            sheetNumber: number,
            questionIds: [
              'q-$number',
              if (topic.topic == 3 && number == 2) 'q-$number',
            ],
          ),
    ];
    final duplicate = auditObservedSheets(sheets: sheets);
    expect(duplicate.ok, isFalse);
    expect(duplicate.format(), contains('Quesiti duplicati'));

    final clean = [
      for (final sheet in sheets)
        if (!(sheet.topic == 3 && sheet.sheetNumber == 2))
          sheet
        else
          ObservedLessonSheet(
            licenseCategory: 'A12',
            topic: 3,
            sheetNumber: 2,
            questionIds: const ['solo-attivo'],
          ),
    ];
    final particular = auditObservedSheets(
      sheets: clean,
      particularActiveQuestionsByKey: const {'A12|3|2': 5},
    );
    expect(particular.ok, isFalse);
    expect(particular.format(), contains('attesi 5 quesiti attivi, trovati 1'));

    final matched = [
      for (final sheet in clean)
        if (!(sheet.topic == 3 && sheet.sheetNumber == 2))
          sheet
        else
          const ObservedLessonSheet(
            licenseCategory: 'A12',
            topic: 3,
            sheetNumber: 2,
            questionIds: ['a', 'b', 'c', 'd', 'e'],
          ),
    ];
    expect(
      auditObservedSheets(
        sheets: matched,
        particularActiveQuestionsByKey: const {'A12|3|2': 5},
      ).ok,
      isTrue,
    );
  });

  test('un import senza membership ufficiale resta bloccato', () {
    final blocked = auditSheetImport(
      SheetImportPlan(
        licenseCategory: 'D1',
        sheetsByTopic: MinisterialSheetReference.sheetsByTopic,
        officialMembershipVerified: false,
      ),
    );
    expect(blocked.ok, isFalse);
    expect(blocked.format(), contains('import bloccato'));

    final allowed = auditSheetImport(
      const SheetImportPlan(
        licenseCategory: 'D1',
        sheetsByTopic: {
          1: 6,
          2: 6,
          3: 6,
          4: 7,
          5: 5,
          6: 5,
          7: 9,
          8: 5,
          9: 5,
          10: 4,
          11: 7,
          12: 4,
          13: 4,
          14: 9,
        },
        officialMembershipVerified: true,
      ),
    );
    expect(allowed.ok, isTrue);
  });
}
