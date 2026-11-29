import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/practice_cycle.dart';
import 'package:scuola_nautica_liana/domain/progressive_lesson_sheets.dart';
import 'package:scuola_nautica_liana/models/license_models.dart';
import 'package:scuola_nautica_liana/models/quiz_question.dart';

QuizQuestion _q(String id, {int lesson = 1}) {
  return QuizQuestion(
    id: id,
    prompt: 'P$id',
    optionA: 'A',
    optionB: 'B',
    optionC: 'C',
    correctOption: QuizAnswerOption.a,
    lessonNumber: lesson,
    licenseCategory: 'A12',
  );
}

void main() {
  test('A12: schede da massimo 20, ultima parziale', () {
    final pool = [for (var i = 1; i <= 45; i++) _q('a$i')];
    final sheets = buildProgressiveLessonSheets(
      lessonPool: pool,
      completedQuestionIds: const {},
      questionsPerSheet: questionsPerSheetForLicenseCategory(
        LicenseCategoryId.motore,
      ),
    );
    expect(sheets, hasLength(3));
    expect(sheets[0].questionCount, 20);
    expect(sheets[1].questionCount, 20);
    expect(sheets[2].questionCount, 5);
  });

  test('D1: schede da massimo 15, ultima parziale', () {
    final pool = [for (var i = 1; i <= 37; i++) _q('d$i')];
    final sheets = buildProgressiveLessonSheets(
      lessonPool: pool,
      completedQuestionIds: const {},
      questionsPerSheet: questionsPerSheetForLicenseCategory(
        LicenseCategoryId.d1,
      ),
    );
    expect(sheets, hasLength(3));
    expect(sheets[0].questionCount, 15);
    expect(sheets[1].questionCount, 15);
    expect(sheets[2].questionCount, 7);
  });

  test('non riproponedomande già completate nel ciclo', () {
    final pool = [for (var i = 1; i <= 25; i++) _q('q$i')];
    final sheets = buildProgressiveLessonSheets(
      lessonPool: pool,
      completedQuestionIds: {for (var i = 1; i <= 20; i++) 'q$i'},
      questionsPerSheet: 20,
    );
    expect(sheets, hasLength(1));
    expect(sheets.single.questions.map((q) => q.id), ['q21', 'q22', 'q23', 'q24', 'q25']);
  });

  test('deduplica id duplicati nel pool senza inventare domande', () {
    final pool = [_q('same'), _q('same'), _q('other')];
    final remaining = remainingLessonQuestions(
      lessonPool: pool,
      completedQuestionIds: const {},
    );
    expect(remaining.map((q) => q.id), ['same', 'other']);
  });

  test('1471 domande A12 in un unico pool → 74 schede (ceil 20)', () {
    expect(
      progressiveLessonSheetCount(
        remainingQuestionsInLesson: 1471,
        questionsPerSheet: 20,
      ),
      74,
    );
  });

  test('792 domande D1 globali → 53 schede se un unico pool (ceil 15)', () {
    expect(
      progressiveLessonSheetCount(
        remainingQuestionsInLesson: 792,
        questionsPerSheet: 15,
      ),
      53,
    );
  });

  test('Lezione 2: 104 domande, 1 completata → 103 residue, 6 schede', () {
    final pool = [for (var i = 1; i <= 104; i++) _q('l2-$i', lesson: 2)];
    final summary = summarizeProgressiveLessonBank(
      lessonPool: pool,
      completedQuestionIds: {'l2-1'},
      questionsPerSheet: 20,
    );
    expect(summary.totalQuestions, 104);
    expect(summary.completedQuestions, 1);
    expect(summary.remainingQuestions, 103);
    expect(summary.remainingSheets, 6);
    expect(
      buildProgressiveLessonSheets(
        lessonPool: pool,
        completedQuestionIds: {'l2-1'},
        questionsPerSheet: 20,
      ),
      hasLength(6),
    );
  });

  test('elenco e dettaglio condividono summarizeProgressiveLessonBank', () {
    final pool = [for (var i = 1; i <= 123; i++) _q('l4-$i', lesson: 4)];
    final listCount = summarizeProgressiveLessonBank(
      lessonPool: pool,
      completedQuestionIds: const {},
      questionsPerSheet: 20,
    ).remainingSheets;
    final detailCount = buildProgressiveLessonSheets(
      lessonPool: pool,
      completedQuestionIds: const {},
      questionsPerSheet: 20,
    ).length;
    expect(listCount, detailCount);
    expect(listCount, 7); // ceil(123/20)
  });

  test('distribuzione per-lezione A12 somma a 83 schede', () {
    // Lab post Grab Bag L3 + esclusione gemella L12: 103 e 99 selezionabili.
    const perLesson = [101, 104, 103, 123, 87, 102, 175, 120, 62, 61, 104, 99, 64, 166];
    final total = perLesson
        .map(
          (q) => progressiveLessonSheetCount(
            remainingQuestionsInLesson: q,
            questionsPerSheet: 20,
          ),
        )
        .fold<int>(0, (a, b) => a + b);
    expect(total, 83);
    expect(perLesson, hasLength(14));
  });

  test('distribuzione per-lezione D1 somma a 58 schede', () {
    const perLesson = [127, 102, 60, 56, 152, 46, 45, 67, 76, 61];
    final total = perLesson
        .map(
          (q) => progressiveLessonSheetCount(
            remainingQuestionsInLesson: q,
            questionsPerSheet: 15,
          ),
        )
        .fold<int>(0, (a, b) => a + b);
    expect(total, 58);
    expect(perLesson, hasLength(10));
  });

  test('Multischeda L2+L4: unione residue senza ripetere completate', () {
    final poolByLesson = {
      2: [for (var i = 1; i <= 104; i++) _q('l2-$i', lesson: 2)],
      4: [for (var i = 1; i <= 123; i++) _q('l4-$i', lesson: 4)],
    };
    const completed = {'l2-1', 'l4-1', 'l4-2'};
    final remaining = countUnusedPracticeQuestions(
      poolByLesson: poolByLesson,
      selectedLessonNumbers: const [2, 4],
      completedQuestionIds: completed,
    );
    // 103 + 121
    expect(remaining, 224);
    expect(
      progressiveLessonSheetCount(
        remainingQuestionsInLesson: remaining,
        questionsPerSheet: 20,
      ),
      12,
    );
  });
}
