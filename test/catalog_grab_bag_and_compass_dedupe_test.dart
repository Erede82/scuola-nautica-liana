import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/progressive_lesson_sheets.dart';
import 'package:scuola_nautica_liana/models/quiz_question.dart';

QuizQuestion _q(String id, {int lesson = 3}) => QuizQuestion(
      id: id,
      prompt: id,
      optionA: 'A',
      optionB: 'B',
      optionC: 'C',
      correctOption: QuizAnswerOption.a,
      lessonNumber: lesson,
      licenseCategory: 'A12',
    );

void main() {
  const grabBag = 'd967948c-ea06-49a8-8d2b-ca37446e6c2a';
  const compassCanonical = '9a6a5a70-e9ce-4324-9dd7-f5f2abcc4be9';
  const compassExcluded = '6b2f8990-d6cb-406f-a75c-3b087348c67c';

  test('migrazione assegna Grab Bag a lezione 3 e esclude solo la gemella', () {
    final sql = File(
      'supabase/migrations/20261109170000_catalog_grab_bag_lesson3_and_compass_dedupe.sql',
    ).readAsStringSync();
    expect(sql, contains(grabBag));
    expect(sql, contains('lesson_number = 3'));
    expect(sql, contains(compassExcluded));
    expect(sql, contains(compassCanonical));
    expect(sql, contains('practice_question_bank_exclusions'));
    expect(sql, contains('request_new_practice_cycle'));
    expect(sql, isNot(contains('DELETE FROM public.questions')));
    expect(sql, isNot(contains('DELETE FROM public.quiz_results')));
  });

  test('banco progressivo esclude la gemella e tiene il canonico', () {
    final pool = [
      _q(compassCanonical, lesson: 12),
      _q(compassExcluded, lesson: 12),
      _q('other', lesson: 12),
    ];
    final remaining = remainingLessonQuestions(
      lessonPool: pool,
      completedQuestionIds: const {},
      excludedQuestionIds: {compassExcluded},
    );
    expect(remaining.map((q) => q.id), [compassCanonical, 'other']);
  });

  test('Grab Bag in lezione 3 entra nelle schede progressive', () {
    final pool = [_q(grabBag, lesson: 3), ...List.generate(19, (i) => _q('l3-$i'))];
    final sheets = buildProgressiveLessonSheets(
      lessonPool: pool,
      completedQuestionIds: const {},
      questionsPerSheet: 20,
    );
    expect(sheets, hasLength(1));
    expect(sheets.single.questions.any((q) => q.id == grabBag), isTrue);
  });

  test('varianti con id diversi restano entrambe se non escluse', () {
    final pool = [_q('fig-a'), _q('fig-b')];
    final remaining = remainingLessonQuestions(
      lessonPool: pool,
      completedQuestionIds: const {},
    );
    expect(remaining, hasLength(2));
  });
}
