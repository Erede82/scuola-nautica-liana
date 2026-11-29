import 'package:flutter_test/flutter_test.dart';
import 'package:scuola_nautica_liana/domain/multi_topic_quiz_attempt_submission.dart';
import 'package:scuola_nautica_liana/models/license_models.dart';
import 'package:scuola_nautica_liana/models/quiz_question.dart';

QuizQuestion _q(String id, {int lesson = 1}) => QuizQuestion(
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
  test('ultima scheda Multischeda progressiva corta è persistibile', () {
    final questions = [_q('a', lesson: 1), _q('b', lesson: 2), _q('c', lesson: 1)];
    final submission = buildMultiTopicQuizAttemptSubmission(
      clientSubmissionId: 'partial-1',
      sessionId: 'session-1',
      licenseCategory: LicenseCategoryId.motore,
      lessonNumbers: const [1, 2],
      sheetIndex: 3,
      totalSheets: 3,
      startedAt: DateTime.utc(2026, 11, 9),
      completedAt: DateTime.utc(2026, 11, 9, 0, 1),
      questions: questions,
      userAnswers: const [
        QuizAnswerOption.a,
        QuizAnswerOption.b,
        null,
      ],
    );
    expect(submission.answers, hasLength(3));
  });

  test('oltre il massimo formato resta rifiutata', () {
    final questions = List.generate(21, (i) => _q('x$i', lesson: i.isEven ? 1 : 2));
    expect(
      () => buildMultiTopicQuizAttemptSubmission(
        clientSubmissionId: 'over',
        sessionId: 's',
        licenseCategory: LicenseCategoryId.motore,
        lessonNumbers: const [1, 2],
        sheetIndex: 1,
        totalSheets: 1,
        startedAt: DateTime.utc(2026, 11, 9),
        completedAt: DateTime.utc(2026, 11, 9, 0, 1),
        questions: questions,
        userAnswers: List<QuizAnswerOption?>.filled(21, QuizAnswerOption.a),
      ),
      throwsA(isA<ArgumentError>()),
    );
  });
}
