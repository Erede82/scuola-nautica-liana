import 'package:flutter/material.dart';

import '../data/license_catalog.dart';
import '../debug/quiz_flow_debug.dart';
import '../domain/lesson_quiz_rules.dart';
import '../domain/lesson_sheet_catalog_filter.dart';
import '../domain/multi_topic_client_token.dart';
import '../domain/multi_topic_question_history_usage.dart';
import '../domain/multi_topic_quiz_guards.dart';
import '../domain/multi_topic_quiz_session.dart';
import '../domain/multi_topic_quiz_support.dart';
import '../domain/practice_cycle.dart';
import '../domain/progressive_lesson_sheets.dart';
import '../domain/quiz_license_category.dart';
import '../models/license_models.dart';
import '../models/quiz_question.dart';
import '../repositories/multi_topic_quiz_attempt_repository.dart';
import '../repositories/practice_cycle_repository.dart';
import '../repositories/student_quiz_repository.dart';
import '../repositories/study_access_repository.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/staff_preview_app_bar_badge.dart';
import 'multi_topic_quiz_history_page.dart';
import 'multi_topic_quiz_player_page.dart';
import 'practice_review_player_page.dart';

/// Setup Multischeda: selezione argomenti (≥2).
///
/// Totale schede = domande non completate nel ciclo aperto, divise per il formato.
class MultiTopicQuizSetupPage extends StatefulWidget {
  const MultiTopicQuizSetupPage({
    super.key,
    required this.categoryId,
    @visibleForTesting this.studentQuizRepositoryOverride,
    @visibleForTesting this.studyAccessOverride,
    @visibleForTesting this.attemptRepositoryOverride,
    @visibleForTesting this.practiceRepositoryOverride,
  });

  final LicenseCategoryId categoryId;

  @visibleForTesting
  final StudentQuizRepository? studentQuizRepositoryOverride;

  @visibleForTesting
  final StudyAccessRepository? studyAccessOverride;

  @visibleForTesting
  final MultiTopicQuizAttemptRepository? attemptRepositoryOverride;

  @visibleForTesting
  final PracticeCycleRepository? practiceRepositoryOverride;

  @override
  State<MultiTopicQuizSetupPage> createState() =>
      _MultiTopicQuizSetupPageState();
}

class _EligibleLesson {
  const _EligibleLesson({
    required this.number,
    required this.title,
    required this.totalQuestions,
    required this.completedQuestions,
    required this.remainingQuestions,
    required this.remainingSheets,
  });

  final int number;
  final String title;
  final int totalQuestions;
  final int completedQuestions;
  final int remainingQuestions;
  final int remainingSheets;

  /// Alias legacy per test/UI che cercano ancora "N schede" residue.
  int get sheetCount => remainingSheets;
  int get poolSize => totalQuestions;
}

class _MultiTopicQuizSetupPageState extends State<MultiTopicQuizSetupPage> {
  static const Color _primaryColor = AppVisual.logoBlue;
  static const Color _backgroundColor = AppVisual.canvas;
  static const Color _cardColor = Color(0xFFFFFFFF);
  static const Color _textPrimaryColor = AppVisual.ink;

  bool _loading = true;
  bool _historyRefreshing = false;
  bool _starting = false;
  bool _requestBusy = false;
  String? _requestError;
  String? _loadError;

  /// Storico attempts affidabile solo se true (successo esplicito).
  /// false = loading / failed → remaining non usabile, Start off.
  bool _historyReady = false;
  bool _historyFailed = false;
  bool _practiceReady = false;
  bool _practiceFailed = false;
  Set<String> _practiceCompleted = const {};
  List<PracticeReviewItem> _reviewItems = const [];
  String? _requestStatus;

  List<_EligibleLesson> _eligible = const [];
  Map<int, List<QuizQuestion>> _poolByLesson = const {};
  final Set<int> _selected = {};

  /// Generazione load: scarta risposte stale di fetch async precedenti.
  int _loadGeneration = 0;

  StudentQuizRepository get _quizRepo =>
      widget.studentQuizRepositoryOverride ?? studentQuizRepository;

  StudyAccessRepository get _access =>
      widget.studyAccessOverride ?? studyAccessRepository;

  MultiTopicQuizAttemptRepository get _attemptRepo =>
      widget.attemptRepositoryOverride ?? multiTopicQuizAttemptRepository;

  PracticeCycleRepository get _practiceRepo =>
      widget.practiceRepositoryOverride ?? practiceCycleRepository;

  bool get _countsReady =>
      _historyReady && _practiceReady && !_historyFailed && !_practiceFailed;

  @override
  void initState() {
    super.initState();
    qfLog('route: MultiTopicQuizSetupPage categoryId=${widget.categoryId}');
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _historyRefreshing = false;
      _loadError = null;
      _historyReady = false;
      _historyFailed = false;
      _practiceReady = false;
      _practiceFailed = false;
      _requestError = null;
    });

    if (!isMultiTopicCategorySupported(widget.categoryId)) {
      if (!_isCurrentGeneration(generation)) return;
      setState(() {
        _loading = false;
        _eligible = const [];
        _loadError = 'Multischeda non disponibile per questa categoria.';
      });
      return;
    }

    final dbCategory = dbLicenseCategoryFor(widget.categoryId);
    if (dbCategory == null) {
      if (!_isCurrentGeneration(generation)) return;
      setState(() {
        _loading = false;
        _eligible = const [];
        _loadError = 'Multischeda non disponibile per questa categoria.';
      });
      return;
    }

    try {
      final category = LicenseCatalog.byId(widget.categoryId);
      final lessonNumbers = [
        for (final lesson in category.lessons) lesson.number,
      ];

      final poolsFuture = lessonNumbers.isEmpty
          ? Future.value(<int, List<QuizQuestion>>{})
          : _quizRepo.fetchQuestionsForLessons(
              categoryId: widget.categoryId,
              lessonNumbers: lessonNumbers,
            );
      final sheetNumbersFuture = _quizRepo.fetchLessonSheetNumbersByLesson(
        categoryId: widget.categoryId,
      );

      final catalogResults = await Future.wait([
        poolsFuture,
        sheetNumbersFuture,
      ]);
      if (!_isCurrentGeneration(generation)) return;

      final pools = catalogResults[0] as Map<int, List<QuizQuestion>>;
      final sheetNumbersByLesson = catalogResults[1] as Map<int, List<int>>;
      final actionableCounts = actionableLessonSheetCountsByLesson(
        sheetNumbersByLesson: sheetNumbersByLesson,
        isSheetUnlocked: (lessonNumber, sheetNumber) => _access
            .lessonQuizSheet(
              categoryId: widget.categoryId,
              lessonNumber: lessonNumber,
              sheetNumber: sheetNumber,
            )
            .isUnlocked,
      );

      var historyReady = false;
      var historyFailed = false;
      try {
        // Entrambi obbligatori: failure ≠ empty history.
        await _attemptRepo.fetchCurrentUserAttempts(
          category: widget.categoryId,
        );
        await _attemptRepo.fetchCurrentUserQuestionUsage(
          category: widget.categoryId,
        );
        historyReady = true;
      } catch (err, st) {
        debugPrint('MultiTopicQuizSetupPage history load error: $err\n$st');
        historyFailed = true;
        historyReady = false;
      }

      var practiceReady = false;
      var practiceFailed = false;
      var practiceCompleted = const <String>{};
      var reviewItems = const <PracticeReviewItem>[];
      String? requestStatus;
      try {
        final cycle = await _practiceRepo.load(category: widget.categoryId);
        practiceCompleted = cycle.completedQuestionIds;
        reviewItems = cycle.reviewItems;
        requestStatus = cycle.requestStatus;
        practiceReady = true;
      } catch (err, st) {
        debugPrint('MultiTopicQuizSetupPage practice load error: $err\n$st');
        practiceFailed = true;
      }

      final perSheet =
          questionsPerSheetForLicenseCategory(widget.categoryId);
      final eligible = <_EligibleLesson>[];
      for (final lesson in category.lessons) {
        final pool = pools[lesson.number] ?? const <QuizQuestion>[];
        final hasPool = pool.isNotEmpty;
        // Unlock resta sul catalogo study_access ∩ quiz_sets (gate autorizzativo).
        final unlocked = (actionableCounts[lesson.number] ?? 0) > 0;
        if (!isLessonEligibleForMultiTopic(
          categoryId: widget.categoryId,
          hasQuestionPool: hasPool,
          isUnlocked: unlocked,
        )) {
          continue;
        }
        final summary = summarizeProgressiveLessonBank(
          lessonPool: pool,
          completedQuestionIds: practiceCompleted,
          questionsPerSheet: perSheet,
        );
        eligible.add(
          _EligibleLesson(
            number: lesson.number,
            title: lesson.title,
            totalQuestions: summary.totalQuestions,
            completedQuestions: summary.completedQuestions,
            remainingQuestions: summary.remainingQuestions,
            remainingSheets: summary.remainingSheets,
          ),
        );
      }

      if (!_isCurrentGeneration(generation)) return;
      setState(() {
        _poolByLesson = pools;
        _historyReady = historyReady;
        _historyFailed = historyFailed;
        _practiceReady = practiceReady;
        _practiceFailed = practiceFailed;
        _practiceCompleted = practiceCompleted;
        _reviewItems = reviewItems;
        _requestStatus = requestStatus;
        _eligible = eligible;
        _loading = false;
        _selected.removeWhere(
          (n) => !eligible.any((lesson) => lesson.number == n),
        );
      });
    } catch (err, st) {
      debugPrint('MultiTopicQuizSetupPage load error: $err\n$st');
      if (!_isCurrentGeneration(generation)) return;
      setState(() {
        _loading = false;
        _loadError = 'Impossibile caricare gli argomenti. Riprova.';
        _eligible = const [];
        _historyReady = false;
        _historyFailed = false;
        _practiceReady = false;
        _practiceFailed = true;
        _practiceCompleted = const {};
        _reviewItems = const [];
        _requestStatus = null;
        _selected.clear();
      });
    }
  }

  /// Retry solo dello storico (catalogo già in memoria).
  Future<void> _retryHistory() async {
    final generation = ++_loadGeneration;
    setState(() {
      _historyRefreshing = true;
      _historyReady = false;
      // Mantieni `_historyFailed` finché non c'è successo: la UI Riprova resta visibile.
    });

    try {
      await _attemptRepo.fetchCurrentUserAttempts(category: widget.categoryId);
      await _attemptRepo.fetchCurrentUserQuestionUsage(
        category: widget.categoryId,
      );
      final cycle = await _practiceRepo.load(category: widget.categoryId);
      if (!_isCurrentGeneration(generation)) return;
      setState(() {
        _historyReady = true;
        _historyFailed = false;
        _practiceReady = true;
        _practiceFailed = false;
        _practiceCompleted = cycle.completedQuestionIds;
        _reviewItems = cycle.reviewItems;
        _requestStatus = cycle.requestStatus;
        _historyRefreshing = false;
      });
    } catch (err, st) {
      debugPrint('MultiTopicQuizSetupPage history retry error: $err\n$st');
      if (!_isCurrentGeneration(generation)) return;
      setState(() {
        _historyReady = false;
        _historyFailed = true;
        _practiceReady = false;
        _practiceFailed = true;
        _practiceCompleted = const {};
        _reviewItems = const [];
        _historyRefreshing = false;
      });
    }
  }

  bool _isCurrentGeneration(int generation) =>
      mounted && generation == _loadGeneration;

  LessonQuizRules? get _rules => lessonQuizRulesForCategory(widget.categoryId);

  /// Schede ancora generabili dalle domande non ancora risposte.
  ///
  /// Non usa il conteggio statico del catalogo sintetico.
  int? get _totalSheetsOrNull {
    if (!_countsReady || _selected.length < 2) return null;
    final rules = _rules;
    if (rules == null) return 0;
    final remaining = countUnusedPracticeQuestions(
      poolByLesson: _poolByLesson,
      selectedLessonNumbers: _selected,
      completedQuestionIds: _practiceCompleted,
    );
    return progressiveSheetCount(
      remainingQuestions: remaining,
      questionsPerSheet: rules.questionsPerSheet,
    );
  }

  void _toggleLesson(int lessonNumber) {
    setState(() {
      if (_selected.contains(lessonNumber)) {
        _selected.remove(lessonNumber);
      } else {
        _selected.add(lessonNumber);
      }
    });
  }

  int get _completedInSelection {
    final selected = _selected.toSet();
    var count = 0;
    final seen = <String>{};
    for (final lesson in selected) {
      for (final question in _poolByLesson[lesson] ?? const []) {
        if (!_practiceCompleted.contains(question.id)) continue;
        if (seen.add(question.id)) count++;
      }
    }
    return count;
  }

  Set<String> get _loadedPoolIds {
    final ids = <String>{};
    for (final questions in _poolByLesson.values) {
      for (final question in questions) {
        final id = question.id.trim();
        if (id.isNotEmpty) ids.add(id);
      }
    }
    return ids;
  }

  bool get _categoryPathComplete {
    final ids = _loadedPoolIds;
    if (!_countsReady || ids.isEmpty) return false;
    return ids.every(_practiceCompleted.contains);
  }

  bool get _requestPending => _requestStatus == 'pending';

  Future<void> _requestNewCycle() async {
    if (_requestBusy || _requestPending || !_categoryPathComplete) return;
    setState(() {
      _requestBusy = true;
      _requestError = null;
    });
    try {
      final result = await _practiceRepo.requestNewCycle(
        category: widget.categoryId,
      );
      if (!mounted) return;
      if (!result.pending) {
        setState(() {
          _requestBusy = false;
          _requestError =
              'La richiesta non è stata registrata. Il percorso non risulta completato.';
        });
        return;
      }
      setState(() {
        _requestBusy = false;
        _requestStatus = 'pending';
        _requestError = null;
      });
    } catch (err, st) {
      debugPrint('MultiTopicQuizSetupPage request error: $err\n$st');
      if (!mounted) return;
      setState(() {
        _requestBusy = false;
        _requestError =
            'Connessione non disponibile. La richiesta non è stata registrata.';
      });
    }
  }

  Future<void> _openReview() async {
    final rules = _rules;
    final questions = buildReviewSheet(
      pool: [for (final lesson in _poolByLesson.values) ...lesson],
      activeItems: _reviewItems,
      questionsPerSheet: rules?.questionsPerSheet ?? 20,
    );
    if (questions.isEmpty) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => PracticeReviewPlayerPage(
          categoryId: widget.categoryId,
          questions: questions,
          repository: _practiceRepo,
        ),
      ),
    );
    if (mounted) await _load();
  }

  String? get _selectionHint {
    if (_loadError != null) return _loadError;
    if (_historyFailed) {
      return 'Impossibile preparare una nuova scheda. Riprova.';
    }
    if (!_countsReady && !_historyFailed && !_practiceFailed) {
      return 'Calcolo delle schede residue in corso…';
    }
    if (_practiceFailed) {
      return 'Impossibile leggere il ciclo di allenamento. Riprova.';
    }
    if (_selected.length < 2) {
      return 'Seleziona almeno 2 argomenti per continuare.';
    }
    final selectedHavePool = _selected.any(
      (n) => (_poolByLesson[n] ?? const <QuizQuestion>[]).isNotEmpty,
    );
    if (!selectedHavePool) {
      return 'Nessuna domanda disponibile per gli argomenti selezionati.';
    }
    final total = _totalSheetsOrNull ?? 0;
    if (total < 1 && _categoryPathComplete) {
      return 'PERCORSO COMPLETATO\n'
          'Hai esercitato tutte le domande disponibili.\n'
          'Per iniziare un nuovo ciclo di allenamento, richiedi '
          'l\'attivazione di nuove schede alla Scuola Nautica Liana.';
    }
    if (total < 1) {
      return 'Gli argomenti selezionati non hanno altre domande nuove.';
    }
    if (_rules == null) return 'Categoria non supportata.';
    return null;
  }

  bool get _startEnabled {
    if (_loadError != null) return false;
    if (!_countsReady) return false;
    if (_selected.length < 2) return false;
    final total = _totalSheetsOrNull;
    return total != null && total >= 1 && _rules != null;
  }

  Future<void> _startSession() async {
    if (!multiTopicStartSessionMayProceed(
      starting: _starting,
      startEnabled: _startEnabled,
    )) {
      return;
    }
    final rules = _rules;
    if (rules == null) return;

    final total = _totalSheetsOrNull;
    if (total == null || total < 1) return;

    setState(() => _starting = true);

    final selected = _selected.toList()..sort();
    final session = MultiTopicQuizSession.withHistory(
      sessionId: generateMultiTopicUuid(),
      licenseCategory: widget.categoryId,
      selectedLessonNumbers: selected,
      totalSheets: total,
      poolByLesson: {
        for (final lesson in selected)
          lesson: List<QuizQuestion>.from(
            _poolByLesson[lesson] ?? const <QuizQuestion>[],
          ),
      },
      questionHistory: MultiTopicQuestionHistoryUsage(
        seenQuestionIds: _practiceCompleted,
        usageCounts: {for (final id in _practiceCompleted) id: 1},
        lastSeenAt: const {},
      ),
    );

    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(
          builder: (_) => MultiTopicQuizPlayerPage(session: session),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _starting = false);
        // Ricarica residue dopo la sessione (attempts aggiornati).
        await _load();
      }
    }
  }

  void _openHistory() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            MultiTopicQuizHistoryPage(categoryId: widget.categoryId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = LicenseCatalog.byId(widget.categoryId);

    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        title: const Text('Multischede argomento'),
        centerTitle: true,
        actions: [
          if (isMultiTopicCategorySupported(widget.categoryId))
            IconButton(
              tooltip: 'Storico Multischeda',
              onPressed: _openHistory,
              icon: const Icon(Icons.history_rounded),
            ),
          const StaffPreviewAppBarBadge(),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(theme, category.name),
    );
  }

  Widget _buildBody(ThemeData theme, String categoryName) {
    if (!isMultiTopicCategorySupported(widget.categoryId)) {
      return AppEmptyState(
        title: 'Non disponibile',
        message:
            'La Multischeda è disponibile solo per Patente Motore (A12) e D1.',
        icon: Icons.block_rounded,
        primaryActionLabel: 'Indietro',
        primaryActionIcon: Icons.arrow_back_rounded,
        onPrimaryActionPressed: () => Navigator.maybePop(context),
      );
    }

    if (_loadError != null) {
      return AppEmptyState(
        title: 'Errore',
        message: _loadError!,
        icon: Icons.error_outline_rounded,
        primaryActionLabel: 'Riprova',
        primaryActionIcon: Icons.refresh_rounded,
        onPrimaryActionPressed: _load,
      );
    }

    if (_eligible.isEmpty) {
      return AppEmptyState(
        title: 'Nessun argomento disponibile',
        message:
            'Non ci sono lezioni sbloccate con schede e domande disponibili '
            'per la Multischeda ($categoryName). '
            'Quando la scuola abiliterà le schede, potrai combinare gli argomenti.',
        icon: Icons.lock_outline_rounded,
        tagLabel: 'Abilitazione scuola',
        primaryActionLabel: 'Vedi storico',
        primaryActionIcon: Icons.history_rounded,
        onPrimaryActionPressed: _openHistory,
      );
    }

    final rules = _rules;
    final hint = _selectionHint;
    final total = _totalSheetsOrNull;
    final canStart = multiTopicStartSessionMayProceed(
      starting: _starting,
      startEnabled: _startEnabled,
    );
    final historyBusy =
        _historyRefreshing || (!_historyReady && !_historyFailed);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        Text(
          'Combina più argomenti e allenati con schede miste ($categoryName).',
          style: theme.textTheme.bodyMedium?.copyWith(color: _textPrimaryColor),
        ),
        if (rules != null) ...[
          const SizedBox(height: 6),
          Text(
            'Ogni scheda contiene fino a ${rules.questionsPerSheet} domande.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: _textPrimaryColor.withValues(alpha: 0.75),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          'Argomenti',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: _textPrimaryColor,
          ),
        ),
        const SizedBox(height: 8),
        ..._eligible.map((lesson) {
          final selected = _selected.contains(lesson.number);
          return Card(
            color: _cardColor,
            margin: const EdgeInsets.only(bottom: 10),
            elevation: 1,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: selected
                  ? const BorderSide(color: _primaryColor, width: 1.5)
                  : BorderSide.none,
            ),
            child: CheckboxListTile(
              value: selected,
              onChanged: (_starting || _historyRefreshing)
                  ? null
                  : (_) => _toggleLesson(lesson.number),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              title: Text(
                'Lezione ${lesson.number}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: _textPrimaryColor,
                ),
              ),
              subtitle: Text(
                '${lesson.title} · '
                '${lesson.totalQuestions} domande · '
                '${lesson.completedQuestions} esercitate · '
                '${lesson.remainingQuestions} residue · '
                '${lesson.remainingSheets} schede',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: _textPrimaryColor.withValues(alpha: 0.8),
                ),
              ),
              controlAffinity: ListTileControlAffinity.leading,
              activeColor: _primaryColor,
            ),
          );
        }),
        const SizedBox(height: 12),
        Text(
          'Schede da svolgere',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: _textPrimaryColor,
          ),
        ),
        const SizedBox(height: 8),
        Card(
          key: const Key('multi_topic_total_sheets'),
          color: _cardColor,
          elevation: 1,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: _buildTotalSheetsLabel(theme, total, historyBusy),
          ),
        ),
        if (_countsReady && _selected.length >= 2 && total != null) ...[
          const SizedBox(height: 8),
          _PracticeProgressLines(
            remaining: countUnusedPracticeQuestions(
              poolByLesson: _poolByLesson,
              selectedLessonNumbers: _selected,
              completedQuestionIds: _practiceCompleted,
            ),
            completed: _completedInSelection,
            activeReview: _reviewItems.where((item) => item.isActive).length,
            questionsPerSheet: _rules?.questionsPerSheet ?? 20,
          ),
        ],
        if (_practiceFailed && _selected.length >= 2) ...[
          const SizedBox(height: 8),
          Text(
            key: const Key('practice_review_unavailable'),
            'RIPASSO ERRORI non disponibile',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: const Color(0xFFB45309),
            ),
          ),
        ],
        if (_countsReady &&
            _selected.length >= 2 &&
            _reviewItems.any((item) => item.isActive)) ...[
          const SizedBox(height: 8),
          Text(
            'Hai ancora domande da ripassare',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: _textPrimaryColor,
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const Key('practice_review_open'),
            onPressed: _openReview,
            child: const Text('APRI RIPASSO ERRORI'),
          ),
        ],
        if (_countsReady && _categoryPathComplete && _selected.length >= 2) ...[
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('practice_request_new_cycle'),
            onPressed: (_requestPending || _requestBusy)
                ? null
                : _requestNewCycle,
            child: Text(
              _requestBusy
                  ? 'Invio in corso…'
                  : _requestPending
                  ? 'Richiesta inviata — In attesa di approvazione'
                  : 'RICHIEDI NUOVO ALLENAMENTO',
            ),
          ),
          if (_requestError != null) ...[
            const SizedBox(height: 8),
            Text(
              _requestError!,
              key: const Key('practice_request_error'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFFB45309),
              ),
            ),
          ],
        ],
        if (_historyFailed || _practiceFailed) ...[
          const SizedBox(height: 12),
          Text(
            key: const Key('multi_topic_history_error'),
            'Impossibile preparare una nuova scheda. Riprova.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: const Color(0xFFB45309),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('multi_topic_history_retry'),
            // Sempre abilitato: una nuova richiesta invalida la precedente (generation).
            onPressed: _retryHistory,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(_historyRefreshing ? 'RICARICO…' : 'Riprova'),
          ),
        ] else if (hint != null) ...[
          const SizedBox(height: 12),
          Text(
            hint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: _startEnabled
                  ? _textPrimaryColor.withValues(alpha: 0.75)
                  : const Color(0xFFB45309),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          key: const Key('multi_topic_start_button'),
          onPressed: canStart ? _startSession : null,
          style: FilledButton.styleFrom(
            backgroundColor: _primaryColor,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
          child: Text(_starting ? 'AVVIO…' : 'INIZIA MULTISCHEDA'),
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _openHistory,
          icon: const Icon(Icons.history_rounded),
          label: const Text('Storico Multischeda'),
        ),
      ],
    );
  }

  Widget _buildTotalSheetsLabel(ThemeData theme, int? total, bool historyBusy) {
    final style = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w800,
      color: _textPrimaryColor,
    );
    if (_selected.length < 2) {
      return Text(
        'Seleziona almeno 2 argomenti',
        textAlign: TextAlign.center,
        style: style,
      );
    }
    if (historyBusy || (!_historyReady && !_historyFailed)) {
      return Text(
        key: const Key('multi_topic_total_sheets_loading'),
        'Calcolo in corso…',
        textAlign: TextAlign.center,
        style: style,
      );
    }
    if (_historyFailed || _practiceFailed || !_countsReady || total == null) {
      return Text(
        key: const Key('multi_topic_total_sheets_unavailable'),
        'Conteggio non disponibile',
        textAlign: TextAlign.center,
        style: style,
      );
    }
    return Text(
      total == 1 ? '1 scheda da svolgere' : '$total schede da svolgere',
      key: Key('multi_topic_total_sheets_value_$total'),
      textAlign: TextAlign.center,
      style: style,
    );
  }
}

class _PracticeProgressLines extends StatelessWidget {
  const _PracticeProgressLines({
    required this.remaining,
    required this.completed,
    required this.activeReview,
    required this.questionsPerSheet,
  });

  final int remaining;
  final int completed;
  final int activeReview;
  final int questionsPerSheet;

  @override
  Widget build(BuildContext context) {
    final completedIds = {for (var i = 0; i < completed; i++) 'completed-$i'};
    final summary = summarizePracticeProgress(
      availableQuestions: remaining + completed,
      completedQuestionIds: completedIds,
      reviewItems: [
        for (var i = 0; i < activeReview; i++)
          PracticeReviewItem(
            studentId: 'summary',
            questionId: 'review-$i',
            topic: 0,
            cycleId: 'summary',
            wrongCount: 1,
            lastWrongAt: DateTime.utc(2026),
            status: PracticeReviewStatus.active,
          ),
      ],
      questionsPerSheet: questionsPerSheet,
    );
    final style = Theme.of(context).textTheme.bodyMedium;
    return Column(
      key: const Key('practice_progress_summary'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('DA ESERCITARE  ${summary.remaining}', style: style),
        Text('COMPLETATE  ${summary.completed}', style: style),
        Text(
          'RIPASSO ERRORI  ${summary.activeReview}',
          key: const Key('practice_review_count'),
          style: style,
        ),
        Text('PROGRESSO  ${summary.percent}%', style: style),
        Text(
          'MULTISCHEDE DISPONIBILI  ${summary.sheetsRemaining}',
          style: style,
        ),
        if (summary.reviewClear)
          Text('Il ripasso errori è completo.', style: style),
      ],
    );
  }
}
