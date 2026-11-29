import 'package:flutter/material.dart';

import '../config/supabase_config.dart';
import '../data/license_catalog.dart';
import '../data/supabase/quiz_attempt_history_data_source.dart';
import '../debug/quiz_flow_debug.dart';
import '../domain/progressive_lesson_sheets.dart';
import '../domain/quiz_license_category.dart';
import '../models/license_models.dart';
import '../repositories/practice_cycle_repository.dart';
import '../repositories/student_quiz_repository.dart';
import 'lesson_quiz_list_page.dart';
import '../widgets/app_empty_state.dart';
import '../widgets/staff_preview_app_bar_badge.dart';
import '../theme/app_visual_tokens.dart';

class LessonListPage extends StatefulWidget {
  const LessonListPage({
    super.key,
    this.categoryId = LicenseCategoryId.motore,
    @visibleForTesting this.historyDataSourceOverride,
  });

  final LicenseCategoryId categoryId;

  /// Solo test: catalogo `quiz_sets` in-memory.
  @visibleForTesting
  final QuizAttemptHistoryDataSource? historyDataSourceOverride;

  @override
  State<LessonListPage> createState() => _LessonListPageState();
}

class _LessonListPageState extends State<LessonListPage> {
  static const Color _primaryColor = AppVisual.logoBlue;
  static const Color _secondaryColor = Color(0xFF44BBCA);
  static const Color _backgroundColor = AppVisual.canvas;
  static const Color _cardColor = Color(0xFFFFFFFF);
  static const Color _textPrimaryColor = AppVisual.ink;

  bool _loading = true;
  String? _loadError;
  List<LessonItem> _lessons = const [];
  Map<int, int> _sheetCountsByLesson = const {};

  @override
  void initState() {
    super.initState();
    qfLog('route: LessonListPage init categoryId=${widget.categoryId}');
    _loadLessons();
  }

  Future<void> _loadLessons() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    final category = LicenseCatalog.byId(widget.categoryId);
    final dbCategory = dbLicenseCategoryFor(widget.categoryId);

    if (!category.isAvailable || category.lessons.isEmpty) {
      setState(() {
        _lessons = const [];
        _sheetCountsByLesson = const {};
        _loading = false;
      });
      return;
    }

    if (dbCategory == null) {
      setState(() {
        _lessons = const [];
        _sheetCountsByLesson = const {};
        _loading = false;
      });
      return;
    }

    final perSheet = questionsPerSheetForLicenseCategory(widget.categoryId);

    // Demo locale senza Supabase: catalogo statico con densità progressiva.
    if (!SupabaseConfig.isConfigured &&
        widget.historyDataSourceOverride == null) {
      setState(() {
        _lessons = category.lessons;
        _sheetCountsByLesson = {
          for (final lesson in category.lessons)
            lesson.number: progressiveLessonSheetCount(
              remainingQuestionsInLesson: lesson.quizSheets > 0
                  ? lesson.quizSheets * perSheet
                  : 0,
              questionsPerSheet: perSheet,
            ),
        };
        _loading = false;
      });
      return;
    }

    try {
      final lessonNumbers = category.lessons.map((l) => l.number).toList();
      final byLesson = await studentQuizRepository.fetchQuestionsForLessons(
        categoryId: widget.categoryId,
        lessonNumbers: lessonNumbers,
      );

      PracticeCycleState? cycle;
      try {
        cycle = await practiceCycleRepository.load(
          category: widget.categoryId,
        );
      } on PracticeCycleException catch (err) {
        if (!err.unavailable) rethrow;
      }

      final completed = cycle?.completedQuestionIds ?? const <String>{};
      final counts = <int, int>{};
      final filtered = <LessonItem>[];
      for (final lesson in category.lessons) {
        final questions = byLesson[lesson.number] ?? const [];
        // Mostra tutte le lezioni con banco progressivo, anche se residue = 0.
        if (questions.isEmpty) continue;
        filtered.add(lesson);
        final summary = summarizeProgressiveLessonBank(
          lessonPool: questions,
          completedQuestionIds: completed,
          questionsPerSheet: perSheet,
        );
        // Fonte identica al dettaglio: schede residue nel ciclo corrente.
        counts[lesson.number] = summary.remainingSheets;
      }

      if (!mounted) return;
      setState(() {
        _lessons = filtered;
        _sheetCountsByLesson = counts;
        _loading = false;
      });
    } catch (err, st) {
      debugPrint('LessonListPage progressive catalog load error: $err\n$st');
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Impossibile caricare le lezioni con schede quiz.';
        _lessons = const [];
        _sheetCountsByLesson = const {};
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = LicenseCatalog.byId(widget.categoryId);
    final hasActiveLessons = category.isAvailable && _lessons.isNotEmpty;

    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        title: const Text('Lezioni e schede'),
        centerTitle: false,
        actions: const [StaffPreviewAppBarBadge()],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? AppEmptyState(
              title: 'Errore',
              message: _loadError!,
              icon: Icons.error_outline_rounded,
              primaryActionLabel: 'Riprova',
              primaryActionIcon: Icons.refresh_rounded,
              onPrimaryActionPressed: _loadLessons,
            )
          : hasActiveLessons
          ? LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;
                final twoCol = constraints.maxWidth >= 700;
                final contentMaxW = wide
                    ? 1120.0
                    : twoCol
                    ? 920.0
                    : constraints.maxWidth;
                final intro = widget.categoryId == LicenseCategoryId.d1
                    ? 'Percorso D1: apri una lezione per le schede progressive del ciclo corrente '
                          '(stesso progresso delle Multischede). '
                          'Le abilitazioni seguono quanto impostato dalla scuola.'
                    : 'Apri una lezione per le schede progressive del ciclo corrente '
                          '(stesso progresso delle Multischede).';

                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: contentMaxW),
                    child: CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 24 : 16,
                            16,
                            wide ? 24 : 16,
                            8,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Text(
                              intro,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: _textPrimaryColor.withValues(
                                  alpha: 0.88,
                                ),
                                height: 1.35,
                              ),
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            wide ? 24 : 16,
                            8,
                            wide ? 24 : 16,
                            24,
                          ),
                          sliver: SliverGrid(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: twoCol ? 2 : 1,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: twoCol
                                      ? (wide ? 2.55 : 2.2)
                                      : 3.2,
                                ),
                            delegate: SliverChildBuilderDelegate((
                              context,
                              index,
                            ) {
                              final lesson = _lessons[index];
                              final sheets =
                                  _sheetCountsByLesson[lesson.number] ?? 0;
                              return _LessonGridCard(
                                lesson: lesson,
                                sheetCount: sheets,
                                onTap: () async {
                                  await Navigator.push<void>(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => LessonQuizListPage(
                                        lessonNumber: lesson.number,
                                        categoryId: category.id,
                                      ),
                                    ),
                                  );
                                  if (mounted) await _loadLessons();
                                },
                              );
                            }, childCount: _lessons.length),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            )
          : _LessonsEmptyState(
              categoryId: category.id,
              categoryName: category.name,
              isAvailable: category.isAvailable,
              onChooseAnotherCategory: () => Navigator.maybePop(context),
            ),
    );
  }
}

class _LessonGridCard extends StatefulWidget {
  const _LessonGridCard({
    required this.lesson,
    required this.sheetCount,
    required this.onTap,
  });

  final LessonItem lesson;
  final int sheetCount;
  final VoidCallback onTap;

  @override
  State<_LessonGridCard> createState() => _LessonGridCardState();
}

class _LessonGridCardState extends State<_LessonGridCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: _LessonListPageState._cardColor,
      elevation: _pressed ? 0.5 : 1.5,
      shadowColor: Colors.black.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => _pressed = v),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _LessonListPageState._primaryColor.withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  widget.lesson.icon,
                  color: _LessonListPageState._primaryColor,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.lesson.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: _LessonListPageState._textPrimaryColor,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${widget.sheetCount} schede',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: _LessonListPageState._textPrimaryColor
                            .withValues(alpha: 0.72),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 16,
                color: _LessonListPageState._secondaryColor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LessonsEmptyState extends StatelessWidget {
  const _LessonsEmptyState({
    required this.categoryId,
    required this.categoryName,
    required this.isAvailable,
    required this.onChooseAnotherCategory,
  });

  final LicenseCategoryId categoryId;
  final String categoryName;
  final bool isAvailable;
  final VoidCallback onChooseAnotherCategory;

  @override
  Widget build(BuildContext context) {
    final tagLabel = isAvailable
        ? 'Nessun contenuto'
        : 'Disponibile prossimamente';
    final message = isAvailable
        ? 'Nessuna lezione con schede quiz disponibile per questa categoria.'
        : (categoryId == LicenseCategoryId.vela
              ? 'Contenuti vela in preparazione. Le lezioni e le schede saranno disponibili '
                    'non appena completati i materiali didattici.'
              : 'Contenuti lezioni in arrivo. Questa categoria sarà disponibile presto.');

    return AppEmptyState(
      title: categoryName,
      message: message,
      icon: _iconForCategory(categoryId),
      tagLabel: tagLabel,
      primaryActionLabel: 'Scegli un altra categoria',
      primaryActionIcon: Icons.arrow_back_rounded,
      onPrimaryActionPressed: onChooseAnotherCategory,
    );
  }

  static IconData _iconForCategory(LicenseCategoryId id) {
    switch (id) {
      case LicenseCategoryId.motore:
        return Icons.directions_boat_rounded;
      case LicenseCategoryId.vela:
        return Icons.sailing_rounded;
      case LicenseCategoryId.d1:
        return Icons.badge_rounded;
    }
  }
}
