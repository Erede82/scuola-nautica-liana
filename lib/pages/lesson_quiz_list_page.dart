import 'package:flutter/material.dart';

import '../data/license_catalog.dart';
import '../debug/quiz_flow_debug.dart';
import '../domain/progressive_lesson_sheets.dart';
import '../models/license_models.dart';
import '../models/quiz_question.dart';
import '../repositories/practice_cycle_repository.dart';
import '../repositories/student_quiz_repository.dart';
import '../repositories/study_access_repository.dart';
import '../theme/app_visual_tokens.dart';
import '../widgets/app_empty_state.dart';
import 'progressive_lesson_sheet_page.dart';

/// Elenco schede progressive della lezione (ciclo practice, non le 328 quiz_sets).
class LessonQuizListPage extends StatefulWidget {
  const LessonQuizListPage({
    super.key,
    required this.lessonNumber,
    this.categoryId = LicenseCategoryId.motore,
    @visibleForTesting this.studentQuizRepositoryOverride,
    @visibleForTesting this.practiceRepositoryOverride,
  });

  final int lessonNumber;
  final LicenseCategoryId categoryId;

  @visibleForTesting
  final StudentQuizRepository? studentQuizRepositoryOverride;

  @visibleForTesting
  final PracticeCycleRepository? practiceRepositoryOverride;

  @override
  State<LessonQuizListPage> createState() => _LessonQuizListPageState();
}

class _LessonQuizListPageState extends State<LessonQuizListPage> {
  static const Color _primaryColor = AppVisual.logoBlue;
  static const Color _backgroundColor = AppVisual.canvas;
  static const Color _textPrimary = AppVisual.ink;

  List<QuizQuestion> _pool = const [];
  List<ProgressiveLessonSheet> _sheets = const [];
  PracticeProgressSummaryLite? _cycleSummary;
  bool _loading = true;
  String? _loadError;
  bool _pathComplete = false;

  StudentQuizRepository get _quizRepo =>
      widget.studentQuizRepositoryOverride ?? studentQuizRepository;
  PracticeCycleRepository get _practice =>
      widget.practiceRepositoryOverride ?? practiceCycleRepository;

  @override
  void initState() {
    super.initState();
    qfLog(
      'route: LessonQuizListPage progressive L${widget.lessonNumber} '
      'categoryId=${widget.categoryId}',
    );
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final perSheet = questionsPerSheetForLicenseCategory(widget.categoryId);
      final poolMap = await _quizRepo.fetchQuestionsForLessons(
        categoryId: widget.categoryId,
        lessonNumbers: [widget.lessonNumber],
      );
      final pool = List<QuizQuestion>.from(
        poolMap[widget.lessonNumber] ?? const [],
      );
      PracticeCycleState? cycle;
      try {
        cycle = await _practice.load(category: widget.categoryId);
      } on PracticeCycleException catch (err) {
        if (!err.unavailable) rethrow;
        // Demo locale senza Supabase: ciclo vuoto.
        cycle = null;
      }
      final completed = cycle?.completedQuestionIds ?? const <String>{};
      final summary = summarizeProgressiveLessonBank(
        lessonPool: pool,
        completedQuestionIds: completed,
        questionsPerSheet: perSheet,
      );
      final sheets = buildProgressiveLessonSheets(
        lessonPool: pool,
        completedQuestionIds: completed,
        questionsPerSheet: perSheet,
      );
      if (!mounted) return;
      setState(() {
        _pool = pool;
        _sheets = sheets;
        _pathComplete = pool.isNotEmpty && summary.remainingQuestions == 0;
        _cycleSummary = PracticeProgressSummaryLite(
          remainingInLesson: summary.remainingQuestions,
          completedInLesson: summary.completedQuestions,
          totalInLesson: summary.totalQuestions,
          sheetsAvailable: summary.remainingSheets,
          requestStatus: cycle?.requestStatus,
        );
        _loading = false;
      });
    } catch (err, st) {
      debugPrint('LessonQuizListPage progressive load: $err\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Impossibile caricare le schede progressive.';
        _sheets = const [];
      });
    }
  }

  bool get _lessonUnlocked {
    final category = LicenseCatalog.byId(widget.categoryId);
    LessonItem? lesson;
    for (final l in category.lessons) {
      if (l.number == widget.lessonNumber) {
        lesson = l;
        break;
      }
    }
    final catalogSheets = lesson?.quizSheets ?? 1;
    // Sblocco lezione: almeno la scheda 1 storica abilitata, oppure tutte.
    final first = studyAccessRepository.lessonQuizSheet(
      categoryId: widget.categoryId,
      lessonNumber: widget.lessonNumber,
      sheetNumber: 1,
    );
    if (first.isUnlocked) return true;
    for (var s = 2; s <= catalogSheets; s++) {
      if (studyAccessRepository
          .lessonQuizSheet(
            categoryId: widget.categoryId,
            lessonNumber: widget.lessonNumber,
            sheetNumber: s,
          )
          .isUnlocked) {
        return true;
      }
    }
    return false;
  }

  Future<void> _openSheet(ProgressiveLessonSheet sheet) async {
    if (!_lessonUnlocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Questa lezione sarà disponibile quando la scuola la abiliterà.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final refreshed = await Navigator.push<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => ProgressiveLessonSheetPage(
          lessonNumber: widget.lessonNumber,
          sheetIndex: sheet.sheetIndex,
          categoryId: widget.categoryId,
          questions: sheet.questions,
          practiceRepositoryOverride: widget.practiceRepositoryOverride,
        ),
      ),
    );
    if (!mounted) return;
    if (refreshed == true || refreshed == null) {
      await _load();
    }
  }

  Future<void> _requestNewCycle() async {
    try {
      final result = await _practice.requestNewCycle(
        category: widget.categoryId,
      );
      if (!mounted) return;
      final msg = result.ok
          ? (result.status == 'pending'
                ? 'Richiesta inviata: attendi l’attivazione della scuola.'
                : 'Richiesta registrata.')
          : (result.status == 'incomplete'
                ? 'Completa prima tutte le domande del ciclo.'
                : 'Richiesta non disponibile (${result.status}).');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );
      await _load();
    } catch (err) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Errore richiesta: $err'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: studyAccessListenable,
      builder: (context, _) => _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final category = LicenseCatalog.byId(widget.categoryId);

    if (!category.isAvailable) {
      return Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          title: Text('Schede Lezione ${widget.lessonNumber}'),
        ),
        body: AppEmptyState(
          title: 'Disponibile prossimamente',
          message: 'Contenuti non ancora disponibili per questa categoria.',
          icon: Icons.lock_outline_rounded,
          primaryActionLabel: 'Torna indietro',
          primaryActionIcon: Icons.arrow_back_rounded,
          onPrimaryActionPressed: () => Navigator.maybePop(context),
        ),
      );
    }

    if (_loading) {
      return Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          title: Text('Schede Lezione ${widget.lessonNumber}'),
        ),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null) {
      return Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          title: Text('Schede Lezione ${widget.lessonNumber}'),
        ),
        body: AppEmptyState(
          title: 'Errore',
          message: _loadError!,
          icon: Icons.error_outline_rounded,
          primaryActionLabel: 'Riprova',
          primaryActionIcon: Icons.refresh_rounded,
          onPrimaryActionPressed: _load,
        ),
      );
    }

    if (_pool.isEmpty) {
      return Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          title: Text('Schede Lezione ${widget.lessonNumber}'),
        ),
        body: AppEmptyState(
          title: 'Nessuna domanda',
          message:
              'In questa lezione non ci sono domande nel banco per la categoria.',
          icon: Icons.quiz_rounded,
          primaryActionLabel: 'Torna alle lezioni',
          primaryActionIcon: Icons.arrow_back_rounded,
          onPrimaryActionPressed: () => Navigator.maybePop(context),
        ),
      );
    }

    final summary = _cycleSummary!;
    final locked = !_lessonUnlocked;

    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        title: Text('Schede Lezione ${widget.lessonNumber}'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ciclo corrente',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Domande da esercitare: ${summary.remainingInLesson} · '
                    'Completate: ${summary.completedInLesson}/${summary.totalInLesson} · '
                    'Schede disponibili: ${summary.sheetsAvailable}',
                    style: textTheme.bodyMedium?.copyWith(color: _textPrimary),
                  ),
                  if (summary.requestStatus != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Richiesta nuovo ciclo: ${summary.requestStatus}',
                      style: textTheme.bodySmall,
                    ),
                  ],
                  if (locked) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Lezione non ancora abilitata dalla scuola.',
                      style: textTheme.bodySmall?.copyWith(
                        color: const Color(0xFFC62828),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_pathComplete) ...[
            Card(
              color: const Color(0xFFE8F5EC),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Percorso completato',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Hai esercitato tutte le domande di questa lezione nel ciclo. '
                      'Puoi richiedere un nuovo ciclo alla scuola.',
                      style: textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _requestNewCycle,
                      child: const Text('Richiedi nuovo ciclo'),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            for (final sheet in _sheets)
              Card(
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(
                    'Scheda ${sheet.sheetIndex}',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    '${sheet.questionCount} domande · da esercitare',
                  ),
                  trailing: Icon(
                    locked ? Icons.lock_outline : Icons.play_arrow_rounded,
                    color: _primaryColor,
                  ),
                  onTap: locked ? null : () => _openSheet(sheet),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class PracticeProgressSummaryLite {
  const PracticeProgressSummaryLite({
    required this.remainingInLesson,
    required this.completedInLesson,
    required this.totalInLesson,
    required this.sheetsAvailable,
    this.requestStatus,
  });

  final int remainingInLesson;
  final int completedInLesson;
  final int totalInLesson;
  final int sheetsAvailable;
  final String? requestStatus;
}
