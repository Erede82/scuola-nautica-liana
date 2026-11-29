import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../data/quiz_question_mapper.dart';
import '../data/supabase/dto/question_row.dart';
import '../data/supabase/postgrest_page.dart';
import '../domain/exam_question_selection.dart';
import '../domain/lesson_sheet_catalog_filter.dart';
import '../models/lesson_quiz_sheet_content.dart';
import '../models/lesson_sheet_completion_snapshot.dart';
import '../models/license_models.dart';
import '../models/quiz_question.dart';

export '../domain/quiz_sheet_slicing.dart';

/// Applica [limit] solo se passato esplicitamente (nessun truncate automatico).
@visibleForTesting
List<QuizQuestion> applyOptionalLessonSheetQuestionLimit(
  List<QuizQuestion> questions, {
  int? limit,
}) {
  if (limit == null || limit < 1) return questions;
  if (questions.length <= limit) return questions;
  return questions.take(limit).toList(growable: false);
}

/// Lettura domande quiz per area studente (`quiz_sets` + `quiz_set_items`).
abstract class StudentQuizRepository {
  Future<LessonQuizSheetContent?> fetchLessonSheetContent({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
  });

  /// Legacy: preferire [fetchLessonSheetContent] (player runtime).
  ///
  /// Senza [limit] restituisce tutte le domande del set (nessun truncate
  /// automatico per categoria). Con [limit] esplicito applica `take(limit)`.
  @Deprecated('Usa fetchLessonSheetContent per il player schede.')
  Future<List<QuizQuestion>> fetchLessonSheetQuestions({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
    int? limit,
  });

  /// Schede con tentativo completo (`quiz_results` + `quiz_attempt_answers` coerenti).
  Future<LessonSheetCompletionSnapshot> fetchLessonSheetCompletion({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
  });

  /// Domande esame raggruppate per `exam_topic_code` (read-only).
  Future<Map<String, List<QuizQuestion>>> fetchExamQuestionsByTopic({
    required LicenseCategoryId categoryId,
  });

  /// Domande Multischeda/Lezioni per categoria e elenco `lesson_number`.
  ///
  /// Esclude naturalmente le domande con `lesson_number IS NULL` (non nel filtro).
  /// Pagina oltre il limite PostgREST (1000) così lista e Multischeda ricevono
  /// lo stesso banco completo usato dal dettaglio di una sola lezione.
  Future<Map<int, List<QuizQuestion>>> fetchQuestionsForLessons({
    required LicenseCategoryId categoryId,
    required List<int> lessonNumbers,
  });

  /// Sheet numbers DISTINCT da `quiz_sets` (kind=lesson) per categoria.
  ///
  /// Chiave = `lesson_number`, valore = lista ordinata di `sheet_number` unici.
  /// Gli unlock per-scheda si applicano client-side (intersect → actionable).
  Future<Map<int, List<int>>> fetchLessonSheetNumbersByLesson({
    required LicenseCategoryId categoryId,
  });
}

class StudentQuizRepositorySupabase implements StudentQuizRepository {
  StudentQuizRepositorySupabase._();

  static final StudentQuizRepositorySupabase instance =
      StudentQuizRepositorySupabase._();

  SupabaseClient get _client {
    if (!SupabaseConfig.isConfigured) {
      throw StateError('Supabase non inizializzato.');
    }
    return Supabase.instance.client;
  }

  static const _questionSelectColumns =
      'id, prompt, option_a, option_b, option_c, correct_option, '
      'lesson_number, license_category, exam_topic_code, source_topic_text, '
      'image_path, explanation';

  static const _sheetSelect =
      'id, license_category, lesson_number, sheet_number, '
      'quiz_set_items(position, questions($_questionSelectColumns))';

  @override
  Future<LessonQuizSheetContent?> fetchLessonSheetContent({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
  }) async {
    final dbCategory = _dbLicenseCategory(categoryId);
    if (dbCategory == null) return null;

    final res = await _client
        .from('quiz_sets')
        .select(_sheetSelect)
        .eq('kind', 'lesson')
        .eq('license_category', dbCategory)
        .eq('lesson_number', lessonNumber)
        .eq('sheet_number', sheetNumber)
        .maybeSingle();

    if (res == null) return null;

    final map = Map<String, dynamic>.from(res as Map);
    final quizSetId = map['id']?.toString();
    if (quizSetId == null || quizSetId.isEmpty) return null;

    final rawItems = map['quiz_set_items'];
    if (rawItems is! List || rawItems.isEmpty) {
      return LessonQuizSheetContent(
        quizSetId: quizSetId,
        categoryId: categoryId,
        lessonNumber: lessonNumber,
        sheetNumber: sheetNumber,
        questions: const [],
      );
    }

    final sortedItems =
        List<Map<String, dynamic>>.from(
          rawItems.map((e) => Map<String, dynamic>.from(e as Map)),
        )..sort(
          (a, b) => ((a['position'] as num?)?.toInt() ?? 0).compareTo(
            (b['position'] as num?)?.toInt() ?? 0,
          ),
        );

    final questions = <QuizQuestion>[];
    for (final item in sortedItems) {
      final questionJson = item['questions'];
      if (questionJson is! Map) continue;
      try {
        final row = QuestionRow.fromJson(
          Map<String, dynamic>.from(questionJson),
        );
        final question = QuizQuestionMapper.fromRow(row);
        if (question != null) questions.add(question);
      } catch (err, st) {
        debugPrint(
          'StudentQuizRepository.fetchLessonSheetContent: domanda non mappabile: '
          '$err\n$st',
        );
      }
    }

    return LessonQuizSheetContent(
      quizSetId: quizSetId,
      categoryId: categoryId,
      lessonNumber: lessonNumber,
      sheetNumber: sheetNumber,
      questions: questions,
    );
  }

  @override
  Future<List<QuizQuestion>> fetchLessonSheetQuestions({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
    int? limit,
  }) async {
    final content = await fetchLessonSheetContent(
      categoryId: categoryId,
      lessonNumber: lessonNumber,
      sheetNumber: sheetNumber,
    );
    return applyOptionalLessonSheetQuestionLimit(
      content?.questions ?? const [],
      limit: limit,
    );
  }

  @override
  Future<LessonSheetCompletionSnapshot> fetchLessonSheetCompletion({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
  }) async {
    final dbCategory = _dbLicenseCategory(categoryId);
    if (dbCategory == null) return LessonSheetCompletionSnapshot.empty;

    final setsRes = await _client
        .from('quiz_sets')
        .select('id, sheet_number')
        .eq('kind', 'lesson')
        .eq('license_category', dbCategory)
        .eq('lesson_number', lessonNumber)
        .order('sheet_number', ascending: true);

    final quizSetIdBySheet = <int, String>{};
    for (final row in setsRes as List<dynamic>) {
      final map = Map<String, dynamic>.from(row as Map);
      final sheetNumber = (map['sheet_number'] as num?)?.toInt();
      final quizSetId = map['id']?.toString();
      if (sheetNumber == null || quizSetId == null || quizSetId.isEmpty) {
        continue;
      }
      quizSetIdBySheet[sheetNumber] = quizSetId;
    }

    if (quizSetIdBySheet.isEmpty) {
      return LessonSheetCompletionSnapshot.empty;
    }

    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      return buildLessonSheetCompletionSnapshot(
        quizSetIdBySheet: quizSetIdBySheet,
        completedQuizSetIds: const {},
      );
    }

    final resultsRes = await _client
        .from('quiz_results')
        .select('id, quiz_set_id, total_questions')
        .eq('user_id', userId)
        .inFilter('quiz_set_id', quizSetIdBySheet.values.toList());

    final attempts = <LessonQuizResultAttempt>[];
    final resultIds = <String>[];
    for (final row in resultsRes as List<dynamic>) {
      final map = Map<String, dynamic>.from(row as Map);
      final id = map['id']?.toString();
      final quizSetId = map['quiz_set_id']?.toString();
      final totalQuestions = (map['total_questions'] as num?)?.toInt() ?? 0;
      if (id == null || id.isEmpty || quizSetId == null || quizSetId.isEmpty) {
        continue;
      }
      attempts.add(
        LessonQuizResultAttempt(
          id: id,
          quizSetId: quizSetId,
          totalQuestions: totalQuestions,
        ),
      );
      resultIds.add(id);
    }

    final answerCountByResultId = <String, int>{};
    if (resultIds.isNotEmpty) {
      final answersRes = await _client
          .from('quiz_attempt_answers')
          .select('quiz_result_id')
          .inFilter('quiz_result_id', resultIds);

      for (final row in answersRes as List<dynamic>) {
        final map = Map<String, dynamic>.from(row as Map);
        final resultId = map['quiz_result_id']?.toString();
        if (resultId == null || resultId.isEmpty) continue;
        answerCountByResultId[resultId] =
            (answerCountByResultId[resultId] ?? 0) + 1;
      }
    }

    final completedQuizSetIds = completedQuizSetIdsFromAttempts(
      results: attempts,
      answerCountByResultId: answerCountByResultId,
    );

    return buildLessonSheetCompletionSnapshot(
      quizSetIdBySheet: quizSetIdBySheet,
      completedQuizSetIds: completedQuizSetIds,
    );
  }

  @override
  Future<Map<String, List<QuizQuestion>>> fetchExamQuestionsByTopic({
    required LicenseCategoryId categoryId,
  }) async {
    final dbCategory = _dbLicenseCategory(categoryId);
    if (dbCategory == null) return {};

    final quotas = examTopicQuotasForCategory(dbCategory);
    if (quotas == null || quotas.isEmpty) return {};

    final poolByTopic = <String, List<QuizQuestion>>{};
    for (final topic in quotas.keys) {
      final res = await _client
          .from('questions')
          .select(_questionSelectColumns)
          .eq('license_category', dbCategory)
          .eq('exam_topic_code', topic);

      final questions = <QuizQuestion>[];
      for (final row in res as List<dynamic>) {
        try {
          final map = Map<String, dynamic>.from(row as Map);
          final questionRow = QuestionRow.fromJson(map);
          final question = QuizQuestionMapper.fromRow(questionRow);
          if (question != null) questions.add(question);
        } catch (err, st) {
          debugPrint(
            'StudentQuizRepository.fetchExamQuestionsByTopic: skip row: '
            '$err\n$st',
          );
        }
      }
      if (questions.isNotEmpty) {
        poolByTopic[topic] = questions;
      }
    }

    return poolByTopic;
  }

  @override
  Future<Map<int, List<int>>> fetchLessonSheetNumbersByLesson({
    required LicenseCategoryId categoryId,
  }) async {
    final dbCategory = _dbLicenseCategory(categoryId);
    if (dbCategory == null) return {};

    final res = await _client
        .from('quiz_sets')
        .select('lesson_number, sheet_number')
        .eq('kind', 'lesson')
        .eq('license_category', dbCategory)
        .order('lesson_number', ascending: true)
        .order('sheet_number', ascending: true);

    final pairs = <(int, int)>[];
    for (final row in res as List<dynamic>) {
      if (row is! Map) continue;
      final map = Map<String, dynamic>.from(row);
      final lessonNumber = (map['lesson_number'] as num?)?.toInt() ?? 0;
      final sheetNumber = (map['sheet_number'] as num?)?.toInt() ?? 0;
      if (lessonNumber <= 0 || sheetNumber <= 0) continue;
      pairs.add((lessonNumber, sheetNumber));
    }
    return distinctLessonSheetNumbersFromPairs(pairs);
  }

  Future<Set<String>> _fetchPracticeBankExclusionIds() async {
    try {
      final res = await _client
          .from('practice_question_bank_exclusions')
          .select('question_id');
      final out = <String>{};
      for (final row in res as List<dynamic>) {
        if (row is! Map) continue;
        final id = row['question_id']?.toString().trim() ?? '';
        if (id.isNotEmpty) out.add(id);
      }
      return out;
    } catch (err, st) {
      debugPrint(
        'StudentQuizRepository.practice_bank_exclusions: $err\n$st',
      );
      return const {};
    }
  }

  @override
  Future<Map<int, List<QuizQuestion>>> fetchQuestionsForLessons({
    required LicenseCategoryId categoryId,
    required List<int> lessonNumbers,
  }) async {
    final dbCategory = _dbLicenseCategory(categoryId);
    if (dbCategory == null) return {};
    final lessons = lessonNumbers.where((n) => n > 0).toSet().toList()..sort();
    if (lessons.isEmpty) return {};

    final excluded = await _fetchPracticeBankExclusionIds();
    final pages = await collectPostgrestPages(
      fetchPage: (from, to) async {
        final res = await _client
            .from('questions')
            .select(_questionSelectColumns)
            .eq('license_category', dbCategory)
            .inFilter('lesson_number', lessons)
            .order('lesson_number', ascending: true)
            .order('id', ascending: true)
            .range(from, to);
        return res as List<dynamic>;
      },
    );

    final poolByLesson = <int, List<QuizQuestion>>{
      for (final lesson in lessons) lesson: <QuizQuestion>[],
    };
    for (final map in pages) {
      try {
        final questionRow = QuestionRow.fromJson(map);
        final question = QuizQuestionMapper.fromRow(questionRow);
        if (question == null) continue;
        final id = question.id.trim();
        if (id.isEmpty || excluded.contains(id)) continue;
        final lesson = question.lessonNumber;
        if (!poolByLesson.containsKey(lesson)) continue;
        poolByLesson[lesson]!.add(question);
      } catch (err, st) {
        debugPrint(
          'StudentQuizRepository.fetchQuestionsForLessons: skip row: '
          '$err\n$st',
        );
      }
    }
    return poolByLesson;
  }
}

String? _dbLicenseCategory(LicenseCategoryId categoryId) {
  switch (categoryId) {
    case LicenseCategoryId.motore:
      return 'A12';
    case LicenseCategoryId.d1:
      return 'D1';
    case LicenseCategoryId.vela:
      return null;
  }
}

class StudentQuizRepositoryEmpty implements StudentQuizRepository {
  const StudentQuizRepositoryEmpty();

  @override
  Future<LessonQuizSheetContent?> fetchLessonSheetContent({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
  }) async => null;

  @override
  Future<List<QuizQuestion>> fetchLessonSheetQuestions({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
    required int sheetNumber,
    int? limit,
  }) async => const [];

  @override
  Future<LessonSheetCompletionSnapshot> fetchLessonSheetCompletion({
    required LicenseCategoryId categoryId,
    required int lessonNumber,
  }) async => LessonSheetCompletionSnapshot.empty;

  @override
  Future<Map<String, List<QuizQuestion>>> fetchExamQuestionsByTopic({
    required LicenseCategoryId categoryId,
  }) async => {};

  @override
  Future<Map<int, List<QuizQuestion>>> fetchQuestionsForLessons({
    required LicenseCategoryId categoryId,
    required List<int> lessonNumbers,
  }) async => {};

  @override
  Future<Map<int, List<int>>> fetchLessonSheetNumbersByLesson({
    required LicenseCategoryId categoryId,
  }) async => {};
}

StudentQuizRepository get studentQuizRepository {
  if (SupabaseConfig.isConfigured) {
    return StudentQuizRepositorySupabase.instance;
  }
  return const StudentQuizRepositoryEmpty();
}
