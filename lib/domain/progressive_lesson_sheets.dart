import '../models/license_models.dart';
import '../models/quiz_question.dart';
import 'lesson_quiz_rules.dart';
import 'practice_cycle.dart';

/// Una scheda progressiva di lezione nel ciclo corrente.
class ProgressiveLessonSheet {
  const ProgressiveLessonSheet({
    required this.sheetIndex,
    required this.questions,
    required this.completedInCycle,
  });

  /// 1-based nel ciclo corrente (non il vecchio `sheet_number` catalogo).
  final int sheetIndex;
  final List<QuizQuestion> questions;
  final bool completedInCycle;

  int get questionCount => questions.length;
}

/// Rimuove dal pool gli ID esclusi dal banco progressivo (gemelle storiche).
List<QuizQuestion> applyPracticeBankExclusions({
  required List<QuizQuestion> lessonPool,
  required Set<String> excludedQuestionIds,
}) {
  if (excludedQuestionIds.isEmpty) {
    return List<QuizQuestion>.from(lessonPool);
  }
  return [
    for (final q in lessonPool)
      if (!excludedQuestionIds.contains(q.id.trim())) q,
  ];
}

/// Domande ancora da esercitare nella lezione (id non in [completedQuestionIds]).
/// Deduplica per id; non inventa quesiti.
List<QuizQuestion> remainingLessonQuestions({
  required List<QuizQuestion> lessonPool,
  required Set<String> completedQuestionIds,
  Set<String> excludedQuestionIds = const {},
}) {
  final pool = applyPracticeBankExclusions(
    lessonPool: lessonPool,
    excludedQuestionIds: excludedQuestionIds,
  );
  final out = <QuizQuestion>[];
  final seen = <String>{};
  for (final q in pool) {
    final id = q.id.trim();
    if (id.isEmpty || !seen.add(id)) continue;
    if (completedQuestionIds.contains(id)) continue;
    out.add(q);
  }
  return out;
}

/// Schede progressive: max [questionsPerSheet], ultima anche più corta.
/// Non include domande già esercitate nel ciclo.
List<ProgressiveLessonSheet> buildProgressiveLessonSheets({
  required List<QuizQuestion> lessonPool,
  required Set<String> completedQuestionIds,
  required int questionsPerSheet,
  Set<String> excludedQuestionIds = const {},
}) {
  if (questionsPerSheet <= 0) return const [];
  final remaining = remainingLessonQuestions(
    lessonPool: lessonPool,
    completedQuestionIds: completedQuestionIds,
    excludedQuestionIds: excludedQuestionIds,
  );
  if (remaining.isEmpty) return const [];

  final sheets = <ProgressiveLessonSheet>[];
  for (var i = 0; i < remaining.length; i += questionsPerSheet) {
    final end = (i + questionsPerSheet).clamp(0, remaining.length);
    final slice = remaining.sublist(i, end);
    sheets.add(
      ProgressiveLessonSheet(
        sheetIndex: sheets.length + 1,
        questions: List<QuizQuestion>.from(slice),
        completedInCycle: false,
      ),
    );
  }
  return sheets;
}

int questionsPerSheetForLicenseCategory(LicenseCategoryId categoryId) {
  final rules = lessonQuizRulesForCategory(categoryId);
  return rules?.questionsPerSheet ?? LessonQuizRules.a12.questionsPerSheet;
}

int progressiveLessonSheetCount({
  required int remainingQuestionsInLesson,
  required int questionsPerSheet,
}) => progressiveSheetCount(
  remainingQuestions: remainingQuestionsInLesson,
  questionsPerSheet: questionsPerSheet,
);

/// Riepilogo banco progressivo di una lezione nel ciclo corrente.
///
/// Fonte unica per elenco Lezioni, dettaglio e Multischeda.
class ProgressiveLessonBankSummary {
  const ProgressiveLessonBankSummary({
    required this.totalQuestions,
    required this.completedQuestions,
    required this.remainingQuestions,
    required this.remainingSheets,
  });

  final int totalQuestions;
  final int completedQuestions;
  final int remainingQuestions;
  final int remainingSheets;
}

ProgressiveLessonBankSummary summarizeProgressiveLessonBank({
  required List<QuizQuestion> lessonPool,
  required Set<String> completedQuestionIds,
  required int questionsPerSheet,
  Set<String> excludedQuestionIds = const {},
}) {
  final pool = applyPracticeBankExclusions(
    lessonPool: lessonPool,
    excludedQuestionIds: excludedQuestionIds,
  );
  final uniqueIds = <String>{};
  for (final q in pool) {
    final id = q.id.trim();
    if (id.isNotEmpty) uniqueIds.add(id);
  }
  final completed = uniqueIds.where(completedQuestionIds.contains).length;
  final remaining = remainingLessonQuestions(
    lessonPool: pool,
    completedQuestionIds: completedQuestionIds,
  ).length;
  return ProgressiveLessonBankSummary(
    totalQuestions: uniqueIds.length,
    completedQuestions: completed,
    remainingQuestions: remaining,
    remainingSheets: progressiveLessonSheetCount(
      remainingQuestionsInLesson: remaining,
      questionsPerSheet: questionsPerSheet,
    ),
  );
}
