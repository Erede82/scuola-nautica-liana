import 'package:flutter/material.dart';

import '../data/license_catalog.dart';
import '../debug/quiz_flow_debug.dart';
import '../domain/multi_topic_client_token.dart';
import '../domain/quiz_sheet_exit_policy.dart';
import '../domain/quiz_sheet_player_navigation.dart';
import '../models/license_models.dart';
import '../models/quiz_question.dart';
import '../repositories/practice_cycle_repository.dart';
import '../services/student_area_context.dart';
import '../theme/quiz_player_visual_tokens.dart';
import '../widgets/lesson_quiz_sheet_summary_body.dart';
import '../widgets/lesson_style_quiz_player_shell.dart';
import '../widgets/staff_preview_app_bar_badge.dart';

/// Player scheda progressiva: domande dal pool − ciclo; salva su practice_cycles.
class ProgressiveLessonSheetPage extends StatefulWidget {
  const ProgressiveLessonSheetPage({
    super.key,
    required this.lessonNumber,
    required this.sheetIndex,
    required this.categoryId,
    required this.questions,
    this.practiceRepositoryOverride,
  });

  final int lessonNumber;
  final int sheetIndex;
  final LicenseCategoryId categoryId;
  final List<QuizQuestion> questions;

  @visibleForTesting
  final PracticeCycleRepository? practiceRepositoryOverride;

  @override
  State<ProgressiveLessonSheetPage> createState() =>
      _ProgressiveLessonSheetPageState();
}

class _ProgressiveLessonSheetPageState extends State<ProgressiveLessonSheetPage> {
  static const Color _primaryColor = QuizPlayerVisual.accent;
  static const Color _backgroundColor = QuizPlayerVisual.pageBackground;
  static const Color _textPrimaryColor = QuizPlayerVisual.ink;

  late final List<QuizQuestion> _questions;
  late List<QuizAnswerOption?> _userAnswers;
  late final String _submissionId;
  DateTime? _startedAt;
  int _currentIndex = 0;
  bool _showSummary = false;
  bool _closeInProgress = false;
  _SaveStatus _saveStatus = _SaveStatus.idle;
  String? _saveErrorMessage;

  PracticeCycleRepository get _practice =>
      widget.practiceRepositoryOverride ?? practiceCycleRepository;

  int get _correctCount {
    var n = 0;
    for (var i = 0; i < _questions.length; i++) {
      final a = _userAnswers[i];
      if (a != null && a == _questions[i].correctOption) n++;
    }
    return n;
  }

  int get _wrongCount {
    var n = 0;
    for (var i = 0; i < _questions.length; i++) {
      final a = _userAnswers[i];
      if (a != null && a != _questions[i].correctOption) n++;
    }
    return n;
  }

  int get _unansweredCount =>
      _userAnswers.where((a) => a == null).length;

  @override
  void initState() {
    super.initState();
    _questions = List<QuizQuestion>.from(widget.questions);
    _userAnswers = List<QuizAnswerOption?>.filled(_questions.length, null);
    _startedAt = _questions.isEmpty ? null : DateTime.now();
    _submissionId = generateMultiTopicUuid();
    qfLog(
      'route: ProgressiveLessonSheetPage L${widget.lessonNumber} '
      'S${widget.sheetIndex} n=${_questions.length}',
    );
  }

  void _selectAnswer(QuizAnswerOption option) {
    setState(() => _userAnswers[_currentIndex] = option);
  }

  void _goBack() {
    if (_currentIndex <= 0) return;
    setState(() => _currentIndex -= 1);
  }

  void _goForward() {
    if (!QuizSheetPlayerNavigation.canGoForward(
      currentIndex: _currentIndex,
      questionCount: _questions.length,
    )) {
      return;
    }
    setState(() => _currentIndex += 1);
  }

  Future<void> _closeSheet() async {
    if (_closeInProgress) return;
    _closeInProgress = true;
    try {
      setState(() => _showSummary = true);
      await _saveAttempt();
    } finally {
      if (!_showSummary) _closeInProgress = false;
    }
  }

  Future<void> _saveAttempt() async {
    if (StudentAreaContext.blocksWrites(context)) return;
    if (_saveStatus == _SaveStatus.saved || _saveStatus == _SaveStatus.saving) {
      return;
    }
    setState(() {
      _saveStatus = _SaveStatus.saving;
      _saveErrorMessage = null;
    });
    try {
      await _practice.recordSheet(
        category: widget.categoryId,
        submissionId: _submissionId,
        answers: [
          for (var i = 0; i < _questions.length; i++)
            PracticeRecordedAnswer(
              questionId: _questions[i].id,
              topic: widget.lessonNumber,
              selectedOption: _userAnswers[i]?.letter,
            ),
        ],
      );
      if (!mounted) return;
      setState(() => _saveStatus = _SaveStatus.saved);
    } on PracticeCycleException catch (err) {
      if (!mounted) return;
      setState(() {
        _saveStatus = _SaveStatus.failed;
        _saveErrorMessage = err.message;
      });
    } catch (err, st) {
      debugPrint('ProgressiveLessonSheet save: $err\n$st');
      if (!mounted) return;
      setState(() {
        _saveStatus = _SaveStatus.failed;
        _saveErrorMessage = 'Salvataggio non riuscito. Riprova.';
      });
    }
  }

  bool get _allowsImmediatePop => allowsImmediateQuizSheetExit(_userAnswers);

  Future<void> _leaveSheet() async {
    if (_allowsImmediatePop) {
      if (!mounted) return;
      Navigator.of(context).pop();
      return;
    }
    await _closeSheet();
  }

  String get _title {
    final name = LicenseCatalog.byId(widget.categoryId).name;
    return 'Lezione ${widget.lessonNumber} · Scheda ${widget.sheetIndex} · $name';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    if (_questions.isEmpty) {
      return Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          title: Text(_title),
          actions: const [StaffPreviewAppBarBadge()],
        ),
        body: const Center(child: Text('Nessuna domanda disponibile.')),
      );
    }

    if (_showSummary) {
      return Scaffold(
        backgroundColor: _backgroundColor,
        appBar: AppBar(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          title: const Text('Riepilogo scheda'),
          actions: const [StaffPreviewAppBarBadge()],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LessonQuizSheetSummaryBody(
                categoryId: widget.categoryId,
                totalQuestions: _questions.length,
                correctCount: _correctCount,
                wrongCount: _wrongCount,
                unansweredCount: _unansweredCount,
              ),
              const SizedBox(height: 12),
              Text(
                _saveStatus == _SaveStatus.saved
                    ? 'Progresso ciclo aggiornato.'
                    : (_saveStatus == _SaveStatus.failed
                          ? (_saveErrorMessage ?? 'Salvataggio non riuscito.')
                          : 'Salvataggio in corso…'),
                textAlign: TextAlign.center,
                style: textTheme.bodyMedium?.copyWith(color: _textPrimaryColor),
              ),
              if (_saveStatus == _SaveStatus.failed) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _saveAttempt,
                  child: const Text('Riprova salvataggio'),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Torna alle schede'),
              ),
              if (_startedAt != null) const SizedBox(height: 8),
              Text(
                'Le domande visualizzate senza risposta restano da esercitare.',
                textAlign: TextAlign.center,
                style: textTheme.bodySmall?.copyWith(
                  color: _textPrimaryColor.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final canForward = QuizSheetPlayerNavigation.canGoForward(
      currentIndex: _currentIndex,
      questionCount: _questions.length,
    );

    return LessonStyleQuizPlayerShell(
      appBar: AppBar(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        title: Text(_title),
        centerTitle: true,
        actions: const [StaffPreviewAppBarBadge()],
      ),
      questions: _questions,
      userAnswers: _userAnswers,
      currentIndex: _currentIndex,
      correctCount: _correctCount,
      wrongCount: _wrongCount,
      unansweredCount: _unansweredCount,
      onSelectAnswer: _selectAnswer,
      onGoBack: _currentIndex > 0 ? _goBack : null,
      onGoForward: canForward ? _goForward : null,
      onPrimaryAction: canForward ? _goForward : _closeSheet,
      canPop: _allowsImmediatePop,
      onPopInvoked: (didPop, _) async {
        if (didPop) return;
        await _leaveSheet();
      },
      progressHeader:
          'Scheda progressiva ${widget.sheetIndex} · ${_questions.length} domande',
    );
  }
}

enum _SaveStatus { idle, saving, saved, failed }
