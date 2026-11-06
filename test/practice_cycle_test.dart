import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/practice_cycle.dart';
import 'package:scuola_nautica_liana/models/quiz_question.dart';

QuizQuestion _q(String id, int lesson) {
  return QuizQuestion(
    id: id,
    prompt: id,
    optionA: 'A',
    optionB: 'B',
    optionC: 'C',
    correctOption: QuizAnswerOption.a,
    lessonNumber: lesson,
    licenseCategory: 'A12',
  );
}

PracticeCycleSnapshot _cycle(String student) {
  return PracticeCycleSnapshot(
    cycleId: 'cycle-1',
    studentId: student,
    licenseCategory: 'A12',
    completedQuestionIds: const {},
    reviewItems: const [],
    submissionIds: const {},
  );
}

void main() {
  test('gli errori di scheda lezione verificabili entrano una sola volta', () {
    final merged = mergeVerifiableReviewAnswers(
      studentId: 'ada',
      cycleId: 'c1',
      existing: const [],
      answers: [
        VerifiablePracticeAnswer(
          questionId: 'q1',
          topic: 2,
          correct: false,
          at: DateTime.utc(2026, 1, 1),
          origin: 'lesson',
          eventId: 'lesson-1',
        ),
        VerifiablePracticeAnswer(
          questionId: 'q1',
          topic: 2,
          correct: false,
          at: DateTime.utc(2026, 1, 2),
          origin: 'lesson',
          eventId: 'lesson-2',
        ),
        VerifiablePracticeAnswer(
          questionId: 'q2',
          topic: 3,
          correct: true,
          at: DateTime.utc(2026, 1, 3),
          origin: 'lesson',
        ),
      ],
    );
    expect(merged.items, hasLength(1));
    expect(merged.items.single.questionId, 'q1');
    expect(merged.items.single.wrongCount, 2);
    expect(merged.items.single.source, 'lesson');
    expect(merged.items.single.isActive, isTrue);

    final again = mergeVerifiableReviewAnswers(
      studentId: 'ada',
      cycleId: 'c1',
      existing: merged.items,
      importedEventIds: merged.importedEventIds,
      answers: [
        VerifiablePracticeAnswer(
          questionId: 'q1',
          topic: 2,
          correct: false,
          at: DateTime.utc(2026, 2, 1),
          origin: 'lesson',
          eventId: 'lesson-3',
        ),
      ],
    );
    expect(again.items.single.wrongCount, 3);
    expect(again.items.single.isActive, isTrue);

    final repeated = mergeVerifiableReviewAnswers(
      studentId: 'ada',
      cycleId: 'c1',
      existing: again.items,
      importedEventIds: again.importedEventIds,
      answers: [
        VerifiablePracticeAnswer(
          questionId: 'q1',
          topic: 2,
          correct: false,
          at: DateTime.utc(2026, 2, 1),
          origin: 'lesson',
          eventId: 'lesson-3',
        ),
      ],
    );
    expect(repeated.items.single.wrongCount, 3);
  });

  test(
    'una correzione successiva nello storico lascia il ripasso recuperato',
    () {
      final merged = mergeVerifiableReviewAnswers(
        studentId: 'ada',
        cycleId: 'c1',
        existing: const [],
        answers: [
          VerifiablePracticeAnswer(
            questionId: 'q1',
            topic: 2,
            correct: false,
            at: DateTime.utc(2026, 1, 1),
            origin: 'lesson',
          ),
          VerifiablePracticeAnswer(
            questionId: 'q1',
            topic: 2,
            correct: true,
            at: DateTime.utc(2026, 1, 2),
            origin: 'lesson',
          ),
        ],
      );
      expect(merged.items.single.status, PracticeReviewStatus.recovered);
      expect(
        buildReviewSheet(
          pool: [_q('q1', 2)],
          activeItems: merged.items,
          questionsPerSheet: 20,
        ),
        isEmpty,
      );
      final recoveredAt = merged.items.single.recoveredAt;
      final reopened = mergeVerifiableReviewAnswers(
        studentId: 'ada',
        cycleId: 'c1',
        existing: merged.items,
        importedEventIds: merged.importedEventIds,
        answers: [
          VerifiablePracticeAnswer(
            questionId: 'q1',
            topic: 2,
            correct: false,
            at: DateTime.utc(2026, 3, 1),
            origin: 'lesson',
            eventId: 'lesson-after-recovery',
          ),
        ],
      );
      expect(reopened.items.single.isActive, isTrue);
      expect(reopened.items.single.wrongCount, 2);
      expect(reopened.items.single.recoveredAt, recoveredAt);
      expect(
        buildReviewSheet(
          pool: [_q('q1', 2), _q('q1', 2)],
          activeItems: reopened.items,
          questionsPerSheet: 20,
        ),
        hasLength(1),
      );
    },
  );

  test('una multischeda completata toglie le domande da esercitare', () {
    final pool = {
      1: [_q('a', 1), _q('b', 1)],
      2: [_q('c', 2)],
    };
    final first = recordPracticeSheet(
      snapshot: _cycle('s1'),
      submissionId: 'sub-1',
      at: DateTime.utc(2026, 11, 5),
      answers: const [
        PracticeAnswer(
          questionId: 'a',
          topic: 1,
          kind: PracticeAnswerKind.correct,
        ),
        PracticeAnswer(
          questionId: 'b',
          topic: 1,
          kind: PracticeAnswerKind.wrong,
        ),
      ],
    );
    expect(first.applied, isTrue);
    expect(
      countUnusedPracticeQuestions(
        poolByLesson: pool,
        selectedLessonNumbers: const [1, 2],
        completedQuestionIds: first.snapshot.completedQuestionIds,
      ),
      1,
    );
    expect(first.snapshot.reviewItems.single.questionId, 'b');
    expect(first.snapshot.reviewItems.single.isActive, isTrue);
    expect(first.snapshot.reviewItems.single.wrongCount, 1);
  });

  test('un invio ripetuto non duplica il progresso', () {
    final once = recordPracticeSheet(
      snapshot: _cycle('s1'),
      submissionId: 'sub-1',
      at: DateTime.utc(2026, 11, 5),
      answers: const [
        PracticeAnswer(
          questionId: 'a',
          topic: 1,
          kind: PracticeAnswerKind.wrong,
        ),
      ],
    );
    final twice = recordPracticeSheet(
      snapshot: once.snapshot,
      submissionId: 'sub-1',
      at: DateTime.utc(2026, 11, 5, 1),
      answers: const [
        PracticeAnswer(
          questionId: 'a',
          topic: 1,
          kind: PracticeAnswerKind.wrong,
        ),
      ],
    );
    expect(twice.applied, isFalse);
    expect(twice.snapshot.reviewItems.single.wrongCount, 1);
  });

  test('errore corretto esce, errore ripetuto resta', () {
    final recorded = recordPracticeSheet(
      snapshot: _cycle('s1'),
      submissionId: 'sub-1',
      at: DateTime.utc(2026, 11, 5),
      answers: const [
        PracticeAnswer(
          questionId: 'b',
          topic: 1,
          kind: PracticeAnswerKind.wrong,
        ),
      ],
    );
    final recovered = recordReviewAnswer(
      snapshot: recorded.snapshot,
      questionId: 'b',
      kind: PracticeAnswerKind.correct,
      at: DateTime.utc(2026, 11, 6),
    );
    expect(recovered.reviewItems.single.status, PracticeReviewStatus.recovered);
    expect(recovered.reviewItems.single.recoveredAt, isNotNull);
    expect(
      buildReviewSheet(
        pool: [_q('b', 1)],
        activeItems: recovered.reviewItems,
        questionsPerSheet: 20,
      ),
      isEmpty,
    );

    final again = recordPracticeSheet(
      snapshot: recovered,
      submissionId: 'sub-2',
      at: DateTime.utc(2026, 11, 7),
      answers: const [
        PracticeAnswer(
          questionId: 'b',
          topic: 1,
          kind: PracticeAnswerKind.wrong,
        ),
      ],
    );
    expect(again.snapshot.reviewItems.single.isActive, isTrue);
    expect(again.snapshot.reviewItems.single.wrongCount, 2);
  });

  test('due allievi restano isolati e il ciclo nuovo conserva lo storico', () {
    final ada = recordPracticeSheet(
      snapshot: _cycle('ada'),
      submissionId: 'a',
      at: DateTime.utc(2026, 11, 5),
      answers: const [
        PracticeAnswer(
          questionId: 'a',
          topic: 1,
          kind: PracticeAnswerKind.wrong,
        ),
      ],
    ).snapshot;
    final bio = _cycle('bio');
    expect(ada.studentId, isNot(bio.studentId));
    expect(bio.completedQuestionIds, isEmpty);

    expect(
      activatePracticeCycle(
        current: ada,
        newCycleId: 'cycle-2',
        callerIsStaff: false,
      ),
      isNull,
    );
    final next = activatePracticeCycle(
      current: requestNewPracticeCycle(ada),
      newCycleId: 'cycle-2',
      callerIsStaff: true,
    );
    expect(next, isNotNull);
    expect(next!.completedQuestionIds, isEmpty);
    expect(next.reviewItems, ada.reviewItems);
    expect(next.cycleId, 'cycle-2');
    expect(next.newCycleRequested, isFalse);
  });

  test('niente duplicati e ultima scheda più corta', () {
    final pool = {
      1: [_q('a', 1), _q('a', 1), _q('b', 1), _q('c', 1)],
      2: [_q('d', 2)],
    };
    final pick = pickProgressivePracticeSheet(
      poolByLesson: pool,
      selectedLessonNumbers: const [1, 2],
      questionsPerSheet: 20,
      sheetIndex: 1,
      completedQuestionIds: const {},
    );
    expect(pick, isNotNull);
    final ids = pick!.questions.map((question) => question.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids.length, 4);
    expect(
      progressiveSheetCount(remainingQuestions: 4, questionsPerSheet: 20),
      1,
    );
    expect(
      progressiveSheetCount(remainingQuestions: 21, questionsPerSheet: 20),
      2,
    );
    expect(
      progressiveSheetCount(remainingQuestions: 0, questionsPerSheet: 15),
      0,
    );
  });

  test('il percorso completato è distinto dal ripasso ancora aperto', () {
    final summary = summarizePracticeProgress(
      availableQuestions: 2,
      completedQuestionIds: const {'a', 'b'},
      reviewItems: [
        PracticeReviewItem(
          studentId: 's1',
          questionId: 'b',
          topic: 1,
          cycleId: 'cycle-1',
          wrongCount: 1,
          lastWrongAt: DateTime.utc(2026, 11, 5),
          status: PracticeReviewStatus.active,
        ),
      ],
      questionsPerSheet: 20,
    );
    expect(summary.pathComplete, isTrue);
    expect(summary.reviewClear, isFalse);
    expect(summary.percent, 100);
    expect(summary.sheetsRemaining, 0);
    expect(summary.activeReview, 1);
  });
}
