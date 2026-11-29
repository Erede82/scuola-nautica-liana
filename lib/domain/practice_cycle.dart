import '../models/quiz_question.dart';
import 'multi_topic_question_selection.dart';

/// Risposta registrata. Una domanda solo visualizzata non è completata.
enum PracticeAnswerKind { correct, wrong }

class PracticeAnswer {
  const PracticeAnswer({
    required this.questionId,
    required this.topic,
    required this.kind,
  });

  final String questionId;
  final int topic;
  final PracticeAnswerKind kind;
}

enum PracticeReviewStatus { active, recovered }

class PracticeReviewItem {
  const PracticeReviewItem({
    required this.studentId,
    required this.questionId,
    required this.topic,
    required this.cycleId,
    required this.wrongCount,
    required this.lastWrongAt,
    required this.status,
    this.recoveredAt,
    this.source = 'multischeda',
  });

  final String studentId;
  final String questionId;
  final int topic;
  final String cycleId;
  final int wrongCount;
  final DateTime lastWrongAt;
  final PracticeReviewStatus status;
  final DateTime? recoveredAt;

  /// `multischeda`, `lesson` oppure `both`. Una sola riga per domanda.
  final String source;

  bool get isActive => status == PracticeReviewStatus.active;
}

class PracticeCycleSnapshot {
  const PracticeCycleSnapshot({
    required this.cycleId,
    required this.studentId,
    required this.licenseCategory,
    required this.completedQuestionIds,
    required this.reviewItems,
    required this.submissionIds,
    this.newCycleRequested = false,
  });

  final String cycleId;
  final String studentId;
  final String licenseCategory;
  final Set<String> completedQuestionIds;
  final List<PracticeReviewItem> reviewItems;
  final Set<String> submissionIds;
  final bool newCycleRequested;

  int activeReviewCount(Iterable<PracticeReviewItem> items) =>
      items.where((item) => item.isActive).length;
}

class PracticeCycleUpdate {
  const PracticeCycleUpdate({required this.snapshot, required this.applied});

  final PracticeCycleSnapshot snapshot;

  /// False se lo stesso invio era già stato registrato.
  final bool applied;
}

/// Schede ancora generabili dal residuo, ultima scheda anche più corta.
int progressiveSheetCount({
  required int remainingQuestions,
  required int questionsPerSheet,
}) {
  if (remainingQuestions <= 0 || questionsPerSheet <= 0) return 0;
  return (remainingQuestions + questionsPerSheet - 1) ~/ questionsPerSheet;
}

int countUnusedPracticeQuestions({
  required Map<int, List<QuizQuestion>> poolByLesson,
  required Iterable<int> selectedLessonNumbers,
  required Set<String> completedQuestionIds,
}) {
  final seen = <String>{};
  for (final lesson in selectedLessonNumbers) {
    for (final question in poolByLesson[lesson] ?? const <QuizQuestion>[]) {
      final id = question.id.trim();
      if (id.isEmpty || completedQuestionIds.contains(id)) continue;
      seen.add(id);
    }
  }
  return seen.length;
}

/// Prossima multischeda: solo domande non completate, senza riuso né duplicati.
///
/// Se il residuo è inferiore al formato, restituisce quel residuo.
/// Se il residuo è vuoto, restituisce null.
MultiTopicSheetPickResult? pickProgressivePracticeSheet({
  required Map<int, List<QuizQuestion>> poolByLesson,
  required List<int> selectedLessonNumbers,
  required int questionsPerSheet,
  required int sheetIndex,
  required Set<String> completedQuestionIds,
}) {
  if (questionsPerSheet <= 0 || selectedLessonNumbers.isEmpty) return null;
  final remaining = countUnusedPracticeQuestions(
    poolByLesson: poolByLesson,
    selectedLessonNumbers: selectedLessonNumbers,
    completedQuestionIds: completedQuestionIds,
  );
  if (remaining <= 0) return null;
  final limit = remaining < questionsPerSheet ? remaining : questionsPerSheet;
  final pick = pickMultiTopicSheetQuestions(
    poolByLesson: poolByLesson,
    selectedLessonNumbers: selectedLessonNumbers,
    questionsPerSheet: limit,
    sheetIndex: sheetIndex,
    usedQuestionIds: completedQuestionIds,
    allowReuse: false,
  );
  if (pick == null || pick.questions.isEmpty) return null;
  final ids = pick.questions.map((question) => question.id).toSet();
  if (ids.length != pick.questions.length) return null;
  return pick;
}

PracticeCycleUpdate recordPracticeSheet({
  required PracticeCycleSnapshot snapshot,
  required String submissionId,
  required List<PracticeAnswer> answers,
  required DateTime at,
}) {
  final token = submissionId.trim();
  if (token.isEmpty) {
    throw ArgumentError('submissionId vuoto');
  }
  if (snapshot.submissionIds.contains(token)) {
    return PracticeCycleUpdate(snapshot: snapshot, applied: false);
  }
  final completed = {...snapshot.completedQuestionIds};
  final reviews = [...snapshot.reviewItems];
  final seenInSheet = <String>{};
  for (final answer in answers) {
    final id = answer.questionId.trim();
    if (id.isEmpty || !seenInSheet.add(id)) continue;
    completed.add(id);
    if (answer.kind == PracticeAnswerKind.wrong) {
      final next = _bumpReview(
        reviews: reviews,
        snapshot: snapshot,
        questionId: id,
        topic: answer.topic,
        at: at,
      );
      reviews.removeWhere(
        (item) => item.questionId == id && item.cycleId == snapshot.cycleId,
      );
      reviews.add(next);
    } else {
      // Scenario D: risposta corretta in scheda recupera errori attivi.
      for (var i = 0; i < reviews.length; i++) {
        final item = reviews[i];
        if (item.questionId != id ||
            item.cycleId != snapshot.cycleId ||
            !item.isActive) {
          continue;
        }
        reviews[i] = PracticeReviewItem(
          studentId: item.studentId,
          questionId: item.questionId,
          topic: item.topic,
          cycleId: item.cycleId,
          wrongCount: item.wrongCount,
          lastWrongAt: item.lastWrongAt,
          status: PracticeReviewStatus.recovered,
          recoveredAt: at,
          source: item.source,
        );
      }
    }
  }
  return PracticeCycleUpdate(
    applied: true,
    snapshot: PracticeCycleSnapshot(
      cycleId: snapshot.cycleId,
      studentId: snapshot.studentId,
      licenseCategory: snapshot.licenseCategory,
      completedQuestionIds: completed,
      reviewItems: reviews,
      submissionIds: {...snapshot.submissionIds, token},
      newCycleRequested: snapshot.newCycleRequested,
    ),
  );
}

PracticeReviewItem _bumpReview({
  required List<PracticeReviewItem> reviews,
  required PracticeCycleSnapshot snapshot,
  required String questionId,
  required int topic,
  required DateTime at,
}) {
  PracticeReviewItem? previous;
  for (final item in reviews) {
    if (item.questionId == questionId && item.cycleId == snapshot.cycleId) {
      previous = item;
      break;
    }
  }
  return PracticeReviewItem(
    studentId: snapshot.studentId,
    questionId: questionId,
    topic: topic,
    cycleId: snapshot.cycleId,
    wrongCount: (previous?.wrongCount ?? 0) + 1,
    lastWrongAt: at,
    status: PracticeReviewStatus.active,
    recoveredAt: previous?.recoveredAt,
    source: previous == null
        ? 'multischeda'
        : (previous.source == 'lesson' ? 'both' : previous.source),
  );
}

/// Ripasso: corretta esce dalla coda attiva, errata resta e incrementa il conteggio.
PracticeCycleSnapshot recordReviewAnswer({
  required PracticeCycleSnapshot snapshot,
  required String questionId,
  required PracticeAnswerKind kind,
  required DateTime at,
}) {
  final id = questionId.trim();
  final reviews = <PracticeReviewItem>[];
  var found = false;
  for (final item in snapshot.reviewItems) {
    if (item.questionId != id ||
        item.cycleId != snapshot.cycleId ||
        !item.isActive) {
      reviews.add(item);
      continue;
    }
    found = true;
    if (kind == PracticeAnswerKind.correct) {
      reviews.add(
        PracticeReviewItem(
          studentId: item.studentId,
          questionId: item.questionId,
          topic: item.topic,
          cycleId: item.cycleId,
          wrongCount: item.wrongCount,
          lastWrongAt: item.lastWrongAt,
          status: PracticeReviewStatus.recovered,
          recoveredAt: at,
          source: item.source,
        ),
      );
    } else {
      reviews.add(
        PracticeReviewItem(
          studentId: item.studentId,
          questionId: item.questionId,
          topic: item.topic,
          cycleId: item.cycleId,
          wrongCount: item.wrongCount + 1,
          lastWrongAt: at,
          status: PracticeReviewStatus.active,
          recoveredAt: item.recoveredAt,
          source: item.source,
        ),
      );
    }
  }
  if (!found) return snapshot;
  return PracticeCycleSnapshot(
    cycleId: snapshot.cycleId,
    studentId: snapshot.studentId,
    licenseCategory: snapshot.licenseCategory,
    completedQuestionIds: snapshot.completedQuestionIds,
    reviewItems: reviews,
    submissionIds: snapshot.submissionIds,
    newCycleRequested: snapshot.newCycleRequested,
  );
}

List<QuizQuestion> buildReviewSheet({
  required List<QuizQuestion> pool,
  required List<PracticeReviewItem> activeItems,
  required int questionsPerSheet,
}) {
  if (questionsPerSheet <= 0) return const [];
  final activeIds = <String>{
    for (final item in activeItems)
      if (item.isActive) item.questionId,
  };
  final picked = <QuizQuestion>[];
  final seen = <String>{};
  for (final question in pool) {
    if (picked.length >= questionsPerSheet) break;
    if (!activeIds.contains(question.id) || !seen.add(question.id)) continue;
    picked.add(question);
  }
  return picked;
}

class PracticeProgressSummary {
  const PracticeProgressSummary({
    required this.remaining,
    required this.completed,
    required this.activeReview,
    required this.available,
    required this.sheetsRemaining,
    required this.percent,
    required this.pathComplete,
    required this.reviewClear,
  });

  final int remaining;
  final int completed;
  final int activeReview;
  final int available;
  final int sheetsRemaining;
  final int percent;
  final bool pathComplete;
  final bool reviewClear;
}

PracticeProgressSummary summarizePracticeProgress({
  required int availableQuestions,
  required Set<String> completedQuestionIds,
  required List<PracticeReviewItem> reviewItems,
  required int questionsPerSheet,
}) {
  final completed = completedQuestionIds.length.clamp(0, availableQuestions);
  final remaining = availableQuestions - completed;
  final active = reviewItems.where((item) => item.isActive).length;
  final percent = availableQuestions <= 0
      ? 0
      : ((completed * 100) / availableQuestions).round();
  return PracticeProgressSummary(
    remaining: remaining < 0 ? 0 : remaining,
    completed: completed,
    activeReview: active,
    available: availableQuestions,
    sheetsRemaining: progressiveSheetCount(
      remainingQuestions: remaining < 0 ? 0 : remaining,
      questionsPerSheet: questionsPerSheet,
    ),
    percent: percent,
    pathComplete: availableQuestions > 0 && remaining <= 0,
    reviewClear: active == 0,
  );
}

PracticeCycleSnapshot requestNewPracticeCycle(PracticeCycleSnapshot snapshot) {
  return PracticeCycleSnapshot(
    cycleId: snapshot.cycleId,
    studentId: snapshot.studentId,
    licenseCategory: snapshot.licenseCategory,
    completedQuestionIds: snapshot.completedQuestionIds,
    reviewItems: snapshot.reviewItems,
    submissionIds: snapshot.submissionIds,
    newCycleRequested: true,
  );
}

/// Solo lo staff può aprire un ciclo nuovo. Lo storico del ciclo precedente resta.
PracticeCycleSnapshot? activatePracticeCycle({
  required PracticeCycleSnapshot current,
  required String newCycleId,
  required bool callerIsStaff,
}) {
  if (!callerIsStaff || newCycleId.trim().isEmpty) return null;
  if (newCycleId == current.cycleId) return null;
  return PracticeCycleSnapshot(
    cycleId: newCycleId.trim(),
    studentId: current.studentId,
    licenseCategory: current.licenseCategory,
    completedQuestionIds: const {},
    reviewItems: current.reviewItems,
    submissionIds: const {},
    newCycleRequested: false,
  );
}

/// Risposta con opzione registrata. Senza opzione non entra in questo elenco.
class VerifiablePracticeAnswer {
  const VerifiablePracticeAnswer({
    required this.questionId,
    required this.topic,
    required this.correct,
    required this.at,
    required this.origin,
    this.eventId,
  });

  final String questionId;
  final int topic;
  final bool correct;
  final DateTime at;

  /// `lesson` oppure `multischeda`.
  final String origin;

  /// Identità stabile dell'evento. Lo stesso id non viene contato due volte.
  final String? eventId;
}

class PracticeReviewMerge {
  const PracticeReviewMerge({
    required this.items,
    required this.importedEventIds,
    this.completedQuestionIds = const {},
  });

  final List<PracticeReviewItem> items;
  final Set<String> importedEventIds;

  /// Domande con risposta registrata importate in questo merge (ciclo corrente).
  final Set<String> completedQuestionIds;
}

String _eventIdentity(VerifiablePracticeAnswer answer) {
  final explicit = answer.eventId?.trim() ?? '';
  if (explicit.isNotEmpty) return explicit;
  return '${answer.origin}|${answer.questionId.trim()}|'
      '${answer.at.toUtc().toIso8601String()}|${answer.correct}';
}

String _combineSource(String current, Set<String> origins) {
  final hasLesson =
      current == 'lesson' || current == 'both' || origins.contains('lesson');
  final hasMulti =
      current == 'multischeda' ||
      current == 'both' ||
      origins.contains('multischeda');
  if (hasLesson && hasMulti) return 'both';
  if (hasLesson) return 'lesson';
  return 'multischeda';
}

/// Una riga per domanda. Ogni [VerifiablePracticeAnswer.eventId] entra una sola volta.
/// Un errore nuovo, anche dopo un recupero, riapre la coda e aumenta il conteggio.
PracticeReviewMerge mergeVerifiableReviewAnswers({
  required String studentId,
  required String cycleId,
  required List<PracticeReviewItem> existing,
  required List<VerifiablePracticeAnswer> answers,
  Set<String> importedEventIds = const {},
}) {
  final seen = {...importedEventIds};
  final fresh = <String, List<VerifiablePracticeAnswer>>{};
  final completed = <String>{};
  for (final answer in answers) {
    final id = answer.questionId.trim();
    if (id.isEmpty) continue;
    final eventId = _eventIdentity(answer);
    if (!seen.add(eventId)) continue;
    fresh.putIfAbsent(id, () => []).add(answer);
    completed.add(id);
  }
  final byId = <String, PracticeReviewItem>{
    for (final item in existing)
      if (item.cycleId == cycleId) item.questionId: item,
  };
  for (final entry in fresh.entries) {
    final rows = [...entry.value]
      ..sort((a, b) {
        final byTime = a.at.compareTo(b.at);
        if (byTime != 0) return byTime;
        return _eventIdentity(a).compareTo(_eventIdentity(b));
      });
    final wrongs = rows.where((row) => !row.correct).toList(growable: false);
    final latest = rows.last;
    final origins = rows.map((row) => row.origin).toSet();
    final previous = byId[entry.key];
    if (previous == null) {
      if (wrongs.isEmpty) continue;
      byId[entry.key] = PracticeReviewItem(
        studentId: studentId,
        questionId: entry.key,
        topic: wrongs.last.topic,
        cycleId: cycleId,
        wrongCount: wrongs.length,
        lastWrongAt: wrongs.last.at,
        status: latest.correct
            ? PracticeReviewStatus.recovered
            : PracticeReviewStatus.active,
        recoveredAt: latest.correct ? latest.at : null,
        source: _combineSource('', origins),
      );
      continue;
    }
    if (wrongs.isEmpty) {
      // Solo corrette: recuperano un eventuale item attivo già presente.
      if (previous.isActive && latest.correct) {
        byId[entry.key] = PracticeReviewItem(
          studentId: previous.studentId,
          questionId: previous.questionId,
          topic: previous.topic,
          cycleId: previous.cycleId,
          wrongCount: previous.wrongCount,
          lastWrongAt: previous.lastWrongAt,
          status: PracticeReviewStatus.recovered,
          recoveredAt: latest.at,
          source: _combineSource(previous.source, origins),
        );
      }
      continue;
    }
    byId[entry.key] = PracticeReviewItem(
      studentId: previous.studentId,
      questionId: previous.questionId,
      topic: wrongs.last.topic,
      cycleId: previous.cycleId,
      wrongCount: previous.wrongCount + wrongs.length,
      lastWrongAt: wrongs.last.at.isAfter(previous.lastWrongAt)
          ? wrongs.last.at
          : previous.lastWrongAt,
      status: latest.correct
          ? PracticeReviewStatus.recovered
          : PracticeReviewStatus.active,
      recoveredAt: latest.correct ? latest.at : previous.recoveredAt,
      source: _combineSource(previous.source, origins),
    );
  }
  return PracticeReviewMerge(
    items: byId.values.toList(),
    importedEventIds: seen,
    completedQuestionIds: completed,
  );
}

/// Nuovo inizio staff: ciclo vuoto, storico precedente intatto fuori da questo snapshot.
PracticeCycleSnapshot openFreshPracticeCycleSnapshot({
  required PracticeCycleSnapshot current,
  required String newCycleId,
  required bool callerIsStaff,
}) {
  if (!callerIsStaff || newCycleId.trim().isEmpty) {
    throw ArgumentError('Solo lo staff può aprire un ciclo pulito.');
  }
  if (newCycleId.trim() == current.cycleId) {
    throw ArgumentError('Il nuovo ciclo deve avere un id diverso.');
  }
  return PracticeCycleSnapshot(
    cycleId: newCycleId.trim(),
    studentId: current.studentId,
    licenseCategory: current.licenseCategory,
    completedQuestionIds: const {},
    reviewItems: const [],
    submissionIds: const {},
    newCycleRequested: false,
  );
}
