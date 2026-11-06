import 'package:flutter/material.dart';

import '../domain/multi_topic_client_token.dart';
import '../models/license_models.dart';
import '../models/quiz_question.dart';
import '../repositories/practice_cycle_repository.dart';
import '../theme/quiz_player_visual_tokens.dart';
import '../widgets/lesson_style_quiz_player_shell.dart';

/// Scheda di ripasso costruita solo con errori ancora attivi.
class PracticeReviewPlayerPage extends StatefulWidget {
  const PracticeReviewPlayerPage({
    super.key,
    required this.categoryId,
    required this.questions,
    required this.repository,
  });

  final LicenseCategoryId categoryId;
  final List<QuizQuestion> questions;
  final PracticeCycleRepository repository;

  @override
  State<PracticeReviewPlayerPage> createState() =>
      _PracticeReviewPlayerPageState();
}

class _PracticeReviewPlayerPageState extends State<PracticeReviewPlayerPage> {
  late final String _submissionId = generateMultiTopicUuid();
  late final List<QuizAnswerOption?> _answers = List<QuizAnswerOption?>.filled(
    widget.questions.length,
    null,
  );
  int _index = 0;
  bool _saving = false;
  bool _saved = false;
  String? _error;

  int get _correctCount {
    var count = 0;
    for (var i = 0; i < widget.questions.length; i++) {
      final answer = _answers[i];
      if (answer != null && answer == widget.questions[i].correctOption) {
        count++;
      }
    }
    return count;
  }

  int get _wrongCount {
    var count = 0;
    for (var i = 0; i < widget.questions.length; i++) {
      final answer = _answers[i];
      if (answer != null && answer != widget.questions[i].correctOption) {
        count++;
      }
    }
    return count;
  }

  Future<void> _save() async {
    if (_saving || _saved) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.recordReview(
        category: widget.categoryId,
        submissionId: _submissionId,
        answers: [
          for (var i = 0; i < widget.questions.length; i++)
            PracticeRecordedAnswer(
              questionId: widget.questions[i].id,
              topic: widget.questions[i].lessonNumber,
              selectedOption: _answers[i]?.letter,
            ),
        ],
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = true;
      });
    } on PracticeCycleException catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = err.message;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error =
            'Connessione non disponibile. Il ripasso non è stato registrato.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.questions.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ripasso errori')),
        body: const Center(child: Text('Il ripasso errori è completo.')),
      );
    }
    if (_saved) {
      return Scaffold(
        backgroundColor: QuizPlayerVisual.pageBackground,
        appBar: AppBar(
          backgroundColor: QuizPlayerVisual.accent,
          foregroundColor: Colors.white,
          title: const Text('Ripasso errori'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Ripasso registrato. Corrette $_correctCount, '
                  'ancora da recuperare $_wrongCount.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('CHIUDI'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final canForward = _index < widget.questions.length - 1;
    return LessonStyleQuizPlayerShell(
      appBar: AppBar(
        backgroundColor: QuizPlayerVisual.accent,
        foregroundColor: Colors.white,
        title: const Text('Ripasso errori'),
      ),
      questions: widget.questions,
      userAnswers: _answers,
      currentIndex: _index,
      correctCount: _correctCount,
      wrongCount: _wrongCount,
      unansweredCount: _answers.where((answer) => answer == null).length,
      progressHeader:
          _error ?? 'Domanda ${_index + 1} di ${widget.questions.length}',
      onSelectAnswer: (option) {
        setState(() => _answers[_index] = option);
      },
      onGoBack: _index > 0 ? () => setState(() => _index--) : null,
      onGoForward: canForward ? () => setState(() => _index++) : null,
      onPrimaryAction: canForward ? () => setState(() => _index++) : _save,
      canPop: !_saving,
      onPopInvoked: (didPop, _) {},
    );
  }
}
