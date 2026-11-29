import 'package:flutter/material.dart';

import '../../data/backoffice_mock/school_backoffice_demo_data.dart';
import '../../data/license_catalog.dart';
import '../../domain/backoffice/backoffice.dart';
import '../../repositories/assigned_quiz_repository.dart';
import '../../repositories/backoffice/backoffice_repository.dart';
import '../../services/app_update/update_protected_mutation.dart';
import 'assigned_quiz_staff_section.dart';
import 'lesson_study_access_ui.dart';
import 'backoffice_formatters.dart';
import 'backoffice_ui_tokens.dart';
import 'student_backoffice_dialogs.dart';
import 'student_360_documents_section.dart';
import 'student_360_scheda_section.dart';
import 'student_record_dialogs.dart';
import '../../theme/app_visual_tokens.dart';

/// Pannello dettaglio studente (vista 360) — desktop-oriented con azioni staff.
class Student360DetailView extends StatelessWidget {
  const Student360DetailView({
    super.key,
    required this.view,
    required this.repository,
    required this.onRefreshDetail,
    this.initialTabIndex = tabIndexScheda,
    this.isStaffPreview = false,
    this.assignedQuizzes,
  });

  final StudentAdmin360View view;
  final BackofficeRepository repository;
  final BackofficeDetailRefresh onRefreshDetail;

  /// Indice tab iniziale (`DefaultTabController`).
  final int initialTabIndex;

  /// Demo/mock Backoffice: nessun fetch Supabase per i quiz assegnati.
  ///
  /// Autorevole quando il shell usa il repository mock (`!SupabaseConfig.isConfigured`).
  final bool isStaffPreview;

  /// Override test / DI; in preview il default è [AssignedQuizRepositoryEmpty].
  final AssignedQuizRepository? assignedQuizzes;

  static const int tabIndexScheda = 0;
  static const int tabIndexDocumenti = 1;
  static const int tabIndexStudio = 2;
  static const int tabIndexGuide = 3;
  static const int tabIndexContabilita = 5;

  static const Color _primary = AppVisual.logoBlue;
  static const Color _accent = AppVisual.brandAzure;
  static const Color _bg = AppVisual.canvas;
  static const Color _neutral = AppVisual.chipFill;
  static const Color _text = AppVisual.ink;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    final tabIndex = initialTabIndex.clamp(0, 5);
    return DefaultTabController(
      length: 6,
      initialIndex: tabIndex,
      child: ColoredBox(
        color: _bg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, c) {
                final compact = c.maxWidth < 720;
                final stackBadge = c.maxWidth < 420;
                final pathBadge = Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 8 : 10,
                    vertical: compact ? 3 : 4,
                  ),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: _neutral),
                  ),
                  child: Text(
                    BackofficeFormatters.enrollmentCoursePath(
                      view.profile.enrolledCoursePath,
                    ),
                    style: textTheme.labelMedium?.copyWith(
                      color: _primary,
                      fontWeight: FontWeight.w800,
                      fontSize: compact ? 11 : 12,
                    ),
                  ),
                );
                final name = Text(
                  view.profile.displayName,
                  style: textTheme.titleMedium?.copyWith(
                    color: _text,
                    fontWeight: FontWeight.w800,
                    fontSize: compact ? 17 : 20,
                    height: 1.2,
                  ),
                );
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    compact ? 10 : 16,
                    compact ? 6 : 10,
                    compact ? 10 : 16,
                    compact ? 2 : 6,
                  ),
                  child: stackBadge
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            name,
                            const SizedBox(height: 6),
                            pathBadge,
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(child: name),
                            const SizedBox(width: 8),
                            pathBadge,
                          ],
                        ),
                );
              },
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                MediaQuery.sizeOf(context).width < 720 ? 10 : 16,
                0,
                MediaQuery.sizeOf(context).width < 720 ? 10 : 16,
                2,
              ),
              child: _SummaryCardsRow(view: view),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                MediaQuery.sizeOf(context).width < 720 ? 10 : 16,
                0,
                MediaQuery.sizeOf(context).width < 720 ? 10 : 16,
                2,
              ),
              child: _PracticeNextActionStrip(view: view),
            ),
            const SizedBox(height: 2),
            const _Student360ScrollableTabBar(),
            Expanded(
              child: TabBarView(
                children: [
                  Student360SchedaSection(
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                  ),
                  Student360DocumentsSection(
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                  ),
                  _SectionStudio(
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                    isStaffPreview: isStaffPreview,
                    assignedQuizzes: assignedQuizzes,
                  ),
                  _SectionGuide(
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                  ),
                  _SectionEsami(
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                  ),
                  _SectionContabilita(
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCardsRow extends StatelessWidget {
  const _SummaryCardsRow({required this.view});

  final StudentAdmin360View view;

  GuidanceAppointment? _nextAppointment() {
    final list = List<GuidanceAppointment>.from(view.appointments);
    if (list.isEmpty) return null;
    list.sort((a, b) => a.lessonDate.compareTo(b.lessonDate));
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    for (final a in list) {
      final d = DateTime(
        a.lessonDate.year,
        a.lessonDate.month,
        a.lessonDate.day,
      );
      if (!d.isBefore(todayDate)) return a;
    }
    return list.last;
  }

  String _lastExamLabel() {
    final lt = view.examSummary.latestTheory;
    final lp = view.examSummary.latestPractical;
    if (lt == null && lp == null) return 'Nessun esame registrato';
    if (lt == null) {
      final p = lp!; // esclude coppia null sopra
      return '${BackofficeFormatters.examType(p.examType)}: '
          '${BackofficeFormatters.examResult(p.result)} '
          '(${BackofficeFormatters.dateUi(p.examDate)})';
    }
    if (lp == null) {
      final t = lt; // promosso non-null dopo rami precedenti
      return '${BackofficeFormatters.examType(t.examType)}: '
          '${BackofficeFormatters.examResult(t.result)} '
          '(${BackofficeFormatters.dateUi(t.examDate)})';
    }
    final dt = lt.examDate;
    final dp = lp.examDate;
    final pick = (dt != null && dp != null && dt.isAfter(dp)) ? lt : lp;
    return '${BackofficeFormatters.examType(pick.examType)}: '
        '${BackofficeFormatters.examResult(pick.result)} '
        '(${BackofficeFormatters.dateUi(pick.examDate)})';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final dossier = view.practiceDossier;
    final next = _nextAppointment();

    final cards = [
      (
        'Stato pratica',
        dossier == null
            ? 'Nessun fascicolo'
            : BackofficeFormatters.practiceStatus(dossier.practiceStatus),
        Icons.folder_special_outlined,
      ),
      (
        'Saldo residuo',
        BackofficeFormatters.moneyEur(
          view.financialSummary.remainingBalanceCents,
        ),
        Icons.account_balance_wallet_outlined,
      ),
      (
        'Prossima guida',
        next == null
            ? 'Nessun appuntamento'
            : '${BackofficeFormatters.dateTimeUi(next.startTime ?? next.lessonDate)} · '
                  '${next.instructorName ?? '—'}',
        Icons.event_available_outlined,
      ),
      ('Ultimo esame', _lastExamLabel(), Icons.fact_check_outlined),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        // Mobile tipico 390–430: griglia 2×2; solo sotto ~340 una colonna.
        final count = w > 1100
            ? 4
            : w > 340
            ? 2
            : 1;
        final gap = 8.0;
        final tileW = (w - (count - 1) * gap) / count;
        final uniformH = count == 2 ? 74.0 : null;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards
              .map(
                (c) => SizedBox(
                  width: tileW.clamp(140, 400),
                  height: uniformH,
                  child: _SummaryCard(
                    title: c.$1,
                    value: c.$2,
                    icon: c.$3,
                    textTheme: textTheme,
                  ),
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _PracticeNextActionStrip extends StatelessWidget {
  const _PracticeNextActionStrip({required this.view});

  final StudentAdmin360View view;

  static (Color bg, Color fg, IconData icon) _style(PracticeNextActionKind kind) {
    switch (kind) {
      case PracticeNextActionKind.medicalExpired:
        return (const Color(0xFFFDECEA), const Color(0xFFB3261E), Icons.medical_services_outlined);
      case PracticeNextActionKind.documentsIncomplete:
        return (const Color(0xFFFFF4E5), const Color(0xFFB25E09), Icons.folder_open_outlined);
      case PracticeNextActionKind.registryMissing:
        return (const Color(0xFFE8F2F6), const Color(0xFF005E83), Icons.tag_outlined);
      case PracticeNextActionKind.feeNotSet:
        return (const Color(0xFFF5F5F5), const Color(0xFF5F6368), Icons.payments_outlined);
      case PracticeNextActionKind.medicalExpiringSoon:
        return (const Color(0xFFFFF8E1), const Color(0xFF9A6700), Icons.event_busy_outlined);
      case PracticeNextActionKind.openBalance:
        return (const Color(0xFFFFF4E5), const Color(0xFFB25E09), Icons.account_balance_wallet_outlined);
      case PracticeNextActionKind.none:
        return (const Color(0xFFE8F5E9), const Color(0xFF2E7D32), Icons.check_circle_outline);
    }
  }

  @override
  Widget build(BuildContext context) {
    final action = derivePracticeNextActionFromView(view);
    final (bg, fg, icon) = _style(action.kind);
    final textTheme = Theme.of(context).textTheme;
    final compact = MediaQuery.sizeOf(context).width < 720;

    final content = Row(
      children: [
        Icon(icon, size: compact ? 16 : 18, color: fg),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Prossima azione: ${action.label}',
            style: textTheme.labelMedium?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
              fontSize: compact ? 12 : 13,
              height: 1.25,
            ),
          ),
        ),
        if (action.isClickable)
          Icon(Icons.chevron_right_rounded, size: 18, color: fg.withValues(alpha: 0.7)),
      ],
    );

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        key: const ValueKey('student-360-next-action'),
        borderRadius: BorderRadius.circular(8),
        onTap: action.isClickable
            ? () {
                final tab = action.targetTabIndex!;
                DefaultTabController.of(context).animateTo(tab);
              }
            : null,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 12,
            vertical: compact ? 7 : 8,
          ),
          child: content,
        ),
      ),
    );
  }
}

/// TabBar scorrevole con fade laterali quando il contenuto overflowa.
class _Student360ScrollableTabBar extends StatefulWidget {
  const _Student360ScrollableTabBar();

  @override
  State<_Student360ScrollableTabBar> createState() =>
      _Student360ScrollableTabBarState();
}

class _Student360ScrollableTabBarState
    extends State<_Student360ScrollableTabBar> {
  bool _canScrollLeft = false;
  bool _canScrollRight = false;
  bool _overflows = false;

  void _sync(ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) return;
    final overflows = metrics.maxScrollExtent > 1;
    final left = overflows && metrics.pixels > 1;
    final right = overflows && metrics.pixels < metrics.maxScrollExtent - 1;
    if (left == _canScrollLeft &&
        right == _canScrollRight &&
        overflows == _overflows) {
      return;
    }
    setState(() {
      _overflows = overflows;
      _canScrollLeft = left;
      _canScrollRight = right;
    });
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const primary = AppVisual.logoBlue;
    const text = AppVisual.ink;

    return Material(
      color: const Color(0xFFE8EDF5),
      elevation: 0,
      child: SizedBox(
        height: 46,
        child: Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                _sync(notification.metrics);
                return false;
              },
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (notification) {
                  _sync(notification.metrics);
                  return false;
                },
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  labelColor: primary,
                  unselectedLabelColor: text.withValues(alpha: 0.55),
                  indicatorColor: primary,
                  indicatorWeight: 2.5,
                  indicatorSize: TabBarIndicatorSize.label,
                  labelStyle: textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                  unselectedLabelStyle: textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  overlayColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.hovered) ||
                        states.contains(WidgetState.pressed)) {
                      return primary.withValues(alpha: 0.08);
                    }
                    return null;
                  }),
                  tabs: const [
                    Tab(text: 'Scheda'),
                    Tab(text: 'Documenti'),
                    Tab(text: 'Studio'),
                    Tab(text: 'Guide'),
                    Tab(text: 'Esami'),
                    Tab(text: 'Contabilità'),
                  ],
                ),
              ),
            ),
            if (_overflows && _canScrollLeft)
              const Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                child: _TabEdgeFade(left: true),
              ),
            if (_overflows && _canScrollRight)
              const Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: _TabEdgeFade(left: false),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabEdgeFade extends StatelessWidget {
  const _TabEdgeFade({required this.left});

  final bool left;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Semantics(
        label: left ? 'Scorri sezioni a sinistra' : 'Scorri sezioni a destra',
        child: Container(
          width: 20,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: left ? Alignment.centerLeft : Alignment.centerRight,
              end: left ? Alignment.centerRight : Alignment.centerLeft,
              colors: const [Color(0xFFE8EDF5), Color(0x00E8EDF5)],
            ),
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.textTheme,
  });

  final String title;
  final String value;
  final IconData icon;
  final TextTheme textTheme;

  static const Color _primary = AppVisual.logoBlue;
  static const Color _text = AppVisual.ink;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppVisual.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppVisual.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, color: _primary.withValues(alpha: 0.85), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: textTheme.labelSmall?.copyWith(
                      color: AppVisual.inkMuted,
                      fontWeight: FontWeight.w700,
                      height: 1.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    value,
                    style: textTheme.titleSmall?.copyWith(
                      color: _text,
                      fontWeight: FontWeight.w800,
                      height: 1.15,
                      fontSize: 13,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionScroll extends StatelessWidget {
  const _SectionScroll({required this.child});

  final Widget child;

  static const Color _bg = AppVisual.canvas;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final pad = compact ? 12.0 : 16.0;
        return ColoredBox(
          color: _bg,
          child: SingleChildScrollView(
            padding: EdgeInsets.all(pad),
            child: SizedBox(width: constraints.maxWidth, child: child),
          ),
        );
      },
    );
  }
}

class _SectionContent extends StatelessWidget {
  const _SectionContent({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topLeft,
      child: SizedBox(width: double.infinity, child: child),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.title, required this.child});

  final String title;
  final Widget child;

  static const Color _card = AppVisual.ivory;
  static const Color _neutral = AppVisual.chipFill;
  static const Color _text = AppVisual.ink;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final padding = compact ? 12.0 : 16.0;
        final titleGap = compact ? 8.0 : 12.0;
        final textTheme = Theme.of(context).textTheme;
        return Container(
          width: double.infinity,
          padding: EdgeInsets.all(padding),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(compact ? 12 : 14),
            border: Border.all(color: _neutral),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  color: _text,
                  fontWeight: FontWeight.w800,
                  fontSize: compact ? 15 : null,
                ),
              ),
              SizedBox(height: titleGap),
              child,
            ],
          ),
        );
      },
    );
  }
}

Widget _kvRow(String k, String v, TextTheme textTheme) {
  const textColor = AppVisual.ink;
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 160,
          child: Text(
            k,
            style: textTheme.bodySmall?.copyWith(
              color: textColor.withValues(alpha: 0.6),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: SelectableText(
            v,
            style: textTheme.bodyMedium?.copyWith(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _SectionStudio extends StatefulWidget {
  const _SectionStudio({
    required this.view,
    required this.repository,
    required this.onRefreshDetail,
    required this.isStaffPreview,
    this.assignedQuizzes,
  });

  final StudentAdmin360View view;
  final BackofficeRepository repository;
  final BackofficeDetailRefresh onRefreshDetail;
  final bool isStaffPreview;
  final AssignedQuizRepository? assignedQuizzes;

  @override
  State<_SectionStudio> createState() => _SectionStudioState();
}

class _SectionStudioState extends State<_SectionStudio> {
  static const Color _muted = AppVisual.ink;

  final Set<int> _busyLessonNumbers = {};
  final Map<int, bool> _optimisticLessonUnlock = {};

  Future<void> _applyWholeLesson({
    required int lessonNumber,
    required int quizSheets,
    required bool unlocked,
  }) async {
    if (_busyLessonNumbers.contains(lessonNumber)) return;
    setState(() {
      _busyLessonNumbers.add(lessonNumber);
      _optimisticLessonUnlock[lessonNumber] = unlocked;
    });
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          unlocked ? 'Sblocco lezione in corso…' : 'Blocco lezione in corso…',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
    try {
      await runUpdateProtectedMutation(
        () => widget.repository.setLessonSheetsUnlockedForLesson(
          studentId: widget.view.profile.id,
          categoryId: widget.view.profile.enrolledLicenseCategory,
          lessonNumber: lessonNumber,
          sheetCount: quizSheets,
          unlocked: unlocked,
        ),
      );
      await widget.onRefreshDetail();
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text(unlocked ? 'Lezione sbloccata.' : 'Lezione bloccata.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e, st) {
      debugPrint('Student360 Studio lesson write: $e\n$st');
      if (!mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text('Errore: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _busyLessonNumbers.remove(lessonNumber);
          _optimisticLessonUnlock.remove(lessonNumber);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final repository = widget.repository;
    final onRefreshDetail = widget.onRefreshDetail;
    final sp = view.studyProgress;
    final textTheme = Theme.of(context).textTheme;
    final categoryId = view.profile.enrolledLicenseCategory;
    final category = LicenseCatalog.byId(categoryId);
    final lessons = category.lessons
        .where((l) => l.quizSheets > 0)
        .toList(growable: false);

    return _SectionScroll(
      child: _SectionContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      foregroundColor: BackofficeUiTokens.primary,
                    ),
                    onPressed: () => showManageLessonSheetsDialog(
                      context,
                      initialView: view,
                      repository: repository,
                      onRefreshDetail: onRefreshDetail,
                    ),
                    icon: const Icon(Icons.grid_view_rounded),
                    label: const Text('Gestisci schede'),
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      foregroundColor: BackofficeUiTokens.primary,
                    ),
                    onPressed: () => showExamAccessManageDialog(
                      context,
                      initialView: view,
                      repository: repository,
                      onRefreshDetail: onRefreshDetail,
                    ),
                    icon: const Icon(Icons.verified_user_outlined),
                    label: const Text('Abilita quiz esame'),
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      foregroundColor: BackofficeUiTokens.primary,
                    ),
                    onPressed: () => showErrorReviewAssignDialog(
                      context,
                      initialView: view,
                      repository: repository,
                      onRefreshDetail: onRefreshDetail,
                    ),
                    icon: const Icon(Icons.error_outline_rounded),
                    label: const Text('Assegna ripasso'),
                  ),
                ],
              ),
            ),
            if (view.profile.id ==
                SchoolBackofficeDemoData.demoStudentLucia) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Allineamento app: per questa scheda demo, le modifiche a schede / esame / ripasso '
                  'aggiornano anche il repository accessi studio condiviso con l’app allievo.',
                  style: textTheme.bodySmall?.copyWith(
                    color: _muted.withValues(alpha: 0.68),
                    height: 1.35,
                  ),
                ),
              ),
            ],
            if (sp.globalProgressNotes != null &&
                sp.globalProgressNotes!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: _InfoCard(
                  title: 'Note percorso',
                  child: SelectableText(
                    sp.globalProgressNotes!,
                    style: textTheme.bodyMedium,
                  ),
                ),
              ),
            _InfoCard(
              title: 'Lezioni quiz',
              child: (!category.isAvailable || lessons.isEmpty)
                  ? Text(
                      'Nessuna lezione nel catalogo per questa categoria.',
                      style: textTheme.bodySmall,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        LessonStudyAccessSummaryPills(
                          sheetUnlocks: sp.sheetUnlocks,
                          categoryId: categoryId,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Verde = sbloccata · Rosso = bloccata. '
                          'Sblocca aggiorna tutte le schede della lezione.',
                          style: textTheme.bodySmall?.copyWith(
                            color: _muted.withValues(alpha: 0.72),
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 12),
                        LessonStudyAccessLessonGrid(
                          children: [
                            for (final lesson in lessons)
                              Builder(
                                builder: (context) {
                                  final saving = _busyLessonNumbers.contains(
                                    lesson.number,
                                  );
                                  final optimistic =
                                      _optimisticLessonUnlock[lesson.number];
                                  final status =
                                      resolveLessonSheetAccessStatus(
                                        sheetUnlocks: sp.sheetUnlocks,
                                        categoryId: categoryId,
                                        lessonNumber: lesson.number,
                                        quizSheets: lesson.quizSheets,
                                        optimisticUnlocked: saving
                                            ? optimistic
                                            : null,
                                      );
                                  final targetUnlock =
                                      !status.isUnlockedForAction;
                                  return LessonStudyAccessLessonCard(
                                    lessonTitle: lesson.title,
                                    status: status,
                                    saving: saving,
                                    compactActionLabel: true,
                                    margin: EdgeInsets.zero,
                                    onPrimaryAction: () => _applyWholeLesson(
                                      lessonNumber: lesson.number,
                                      quizSheets: lesson.quizSheets,
                                      unlocked: targetUnlock,
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
            const SizedBox(height: 16),
            _InfoCard(
              title: 'Accesso quiz esame',
              child: Column(
                children: sp.examAccessByCategory.map((e) {
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      BackofficeFormatters.categoryName(e.categoryId),
                    ),
                    trailing: Icon(
                      e.examUnlocked ? Icons.check_circle : Icons.lock_outline,
                      color: e.examUnlocked
                          ? const Color(0xFF2E9E5B)
                          : AppVisual.ink.withValues(alpha: 0.45),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            _InfoCard(
              title: 'Ripasso errori (argomenti)',
              child: sp.errorReviewAssignments.isEmpty
                  ? Text('Nessun argomento', style: textTheme.bodySmall)
                  : Column(
                      children: sp.errorReviewAssignments.map((r) {
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            'Lezione ${r.lessonNumber}',
                            style: textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Text(
                            r.topicUnlocked
                                ? 'Sbloccato'
                                : 'Non ancora abilitato',
                          ),
                        );
                      }).toList(),
                    ),
            ),
            const SizedBox(height: 16),
            AssignedQuizStaffSection(
              studentId: view.profile.id,
              studentDisplayName: view.profile.displayName,
              licenseCategoryId: view.profile.enrolledLicenseCategory,
              isStaffPreview: widget.isStaffPreview,
              repository: widget.isStaffPreview
                  ? (widget.assignedQuizzes ??
                        const AssignedQuizRepositoryEmpty())
                  : (widget.assignedQuizzes ?? assignedQuizRepository),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionGuide extends StatelessWidget {
  const _SectionGuide({
    required this.view,
    required this.repository,
    required this.onRefreshDetail,
  });

  final StudentAdmin360View view;
  final BackofficeRepository repository;
  final BackofficeDetailRefresh onRefreshDetail;

  List<GuidanceAppointment> _sortedAppointments() {
    final list = List<GuidanceAppointment>.from(view.appointments);
    list.sort((a, b) {
      final da = a.startTime ?? a.lessonDate;
      final db = b.startTime ?? b.lessonDate;
      return db.compareTo(da);
    });
    return list;
  }

  Future<void> _setOutcome(
    BuildContext context,
    GuidanceAppointment a,
    AppointmentCompletionOutcome outcome,
  ) async {
    try {
      await repository.updateGuidanceAppointmentOutcome(
        appointmentId: a.id,
        outcome: outcome,
      );
      final fresh = await repository.getStudentAdmin360(view.profile.id);
      if (fresh != null) await onRefreshDetail(fresh);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              outcome == AppointmentCompletionOutcome.attended
                  ? 'Guida segnata come svolta.'
                  : 'Guida segnata come assente.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Errore aggiornamento esito: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final list = _sortedAppointments();
    final hasAppointments = list.isNotEmpty;

    return _SectionScroll(
      child: _SectionContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                key: const ValueKey('student-360-book-guidance'),
                onPressed: () => showBookGuidanceFromStudent360Dialog(
                  context,
                  view: view,
                  repository: repository,
                  onRefreshDetail: onRefreshDetail,
                ),
                icon: const Icon(Icons.event_available_outlined, size: 18),
                label: const Text('Prenota guida'),
              ),
            ),
            const SizedBox(height: 12),
            if (!hasAppointments)
              Text(
                'Nessun appuntamento registrato.',
                style: textTheme.bodyLarge,
              )
            else
              Column(
                children: list.map((a) {
                  final canSetOutcome =
                      a.completionOutcome ==
                      AppointmentCompletionOutcome.pending;
                  final timeLine = a.startTime != null && a.endTime != null
                      ? '${BackofficeFormatters.dateTimeUi(a.startTime)} – '
                            '${BackofficeFormatters.dateTimeUi(a.endTime)}'
                      : a.startTime != null
                      ? BackofficeFormatters.dateTimeUi(a.startTime)
                      : '—';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _InfoCard(
                      title:
                          '${BackofficeFormatters.dateUi(a.lessonDate)} · '
                          '${BackofficeFormatters.lessonType(a.lessonType)}',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _kvRow('Orario', timeLine, textTheme),
                          _kvRow(
                            'Istruttore',
                            a.instructorName ?? '—',
                            textTheme,
                          ),
                          _kvRow(
                            'Esito',
                            BackofficeFormatters.appointmentOutcome(
                              a.completionOutcome,
                            ),
                            textTheme,
                          ),
                          if (a.notes != null && a.notes!.isNotEmpty)
                            SelectableText(
                              a.notes!,
                              style: textTheme.bodySmall,
                            ),
                          if (canSetOutcome) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.tonal(
                                  onPressed: () => _setOutcome(
                                    context,
                                    a,
                                    AppointmentCompletionOutcome.attended,
                                  ),
                                  child: const Text('Svolta'),
                                ),
                                OutlinedButton(
                                  onPressed: () => _setOutcome(
                                    context,
                                    a,
                                    AppointmentCompletionOutcome.absent,
                                  ),
                                  child: const Text('Assente'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class _SectionEsami extends StatelessWidget {
  const _SectionEsami({
    required this.view,
    required this.repository,
    required this.onRefreshDetail,
  });

  final StudentAdmin360View view;
  final BackofficeRepository repository;
  final BackofficeDetailRefresh onRefreshDetail;

  static List<ExamAttempt> _sortedAttempts(List<ExamAttempt> raw) {
    final list = List<ExamAttempt>.from(raw);
    list.sort((a, b) {
      final da =
          a.examDate ?? a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final db =
          b.examDate ?? b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final theory = _sortedAttempts(view.examSummary.theoryAttempts);
    final practical = _sortedAttempts(view.examSummary.practicalAttempts);

    return _SectionScroll(
      child: _SectionContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    foregroundColor: BackofficeUiTokens.primary,
                  ),
                  onPressed: () => showRegisterExamOutcomeDialog(
                    context,
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                    examType: ExamAttemptType.theory,
                  ),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('Registra esito teoria'),
                ),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    foregroundColor: BackofficeUiTokens.primary,
                  ),
                  onPressed: () => showRegisterExamOutcomeDialog(
                    context,
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                    examType: ExamAttemptType.practical,
                  ),
                  icon: const Icon(Icons.sailing_outlined),
                  label: const Text('Registra esito pratica'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _InfoCard(
              title: 'Teoria',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ExamTrackRow(
                    label: 'Carteggio',
                    attempt: theory.isNotEmpty ? theory.first : null,
                  ),
                  const SizedBox(height: 10),
                  _ExamTrackRow(
                    label: 'Quiz',
                    attempt: theory.length > 1 ? theory[1] : null,
                  ),
                  if (theory.isEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Nessun esito teoria collegato. '
                      'Carteggio/Quiz richiederanno campi DB dedicati in patch successiva.',
                      style: textTheme.bodySmall?.copyWith(
                        color: BackofficeUiTokens.text.withValues(alpha: 0.68),
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            _InfoCard(
              title: 'Guida',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ExamTrackRow(
                    label: 'Esame pratico',
                    attempt: practical.isNotEmpty ? practical.first : null,
                  ),
                  if (practical.isEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Nessun esito guida registrato.',
                      style: textTheme.bodySmall?.copyWith(
                        color: BackofficeUiTokens.text.withValues(alpha: 0.68),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (theory.length > 2 || practical.length > 1) ...[
              const SizedBox(height: 12),
              _InfoCard(
                title: 'Storico tentativi (modello attuale)',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (theory.isNotEmpty) ...[
                      Text(
                        'Teoria',
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...theory.map(
                        (e) => _ExamAttemptHistoryLine(
                          attempt: e,
                          textTheme: textTheme,
                        ),
                      ),
                    ],
                    if (practical.isNotEmpty) ...[
                      if (theory.isNotEmpty) const SizedBox(height: 8),
                      Text(
                        'Pratica',
                        style: textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...practical.map(
                        (e) => _ExamAttemptHistoryLine(
                          attempt: e,
                          textTheme: textTheme,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExamTrackRow extends StatelessWidget {
  const _ExamTrackRow({required this.label, this.attempt});

  final String label;
  final ExamAttempt? attempt;

  static const _outcomes = ['Promosso', 'Bocciato', 'Assente'];

  static String? _activeOutcome(ExamAttempt? attempt) {
    if (attempt == null) return null;
    switch (attempt.result) {
      case ExamAttemptResult.passed:
        return 'Promosso';
      case ExamAttemptResult.failed:
        return 'Bocciato';
      case ExamAttemptResult.noShow:
        return 'Assente';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final active = _activeOutcome(attempt);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _outcomes.map((outcome) {
            final selected = active == outcome;
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: selected
                    ? BackofficeUiTokens.primary.withValues(alpha: 0.14)
                    : AppVisual.chipFill,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: selected
                      ? BackofficeUiTokens.primary.withValues(alpha: 0.55)
                      : AppVisual.border.withValues(alpha: 0.55),
                ),
              ),
              child: Text(
                outcome,
                style: textTheme.labelSmall?.copyWith(
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected
                      ? BackofficeUiTokens.primary
                      : BackofficeUiTokens.text.withValues(alpha: 0.55),
                ),
              ),
            );
          }).toList(),
        ),
        if (attempt != null && active != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Registrato: ${BackofficeFormatters.dateUi(attempt!.examDate)} · '
              'tentativo ${attempt!.attemptNumber}',
              style: textTheme.bodySmall?.copyWith(
                color: BackofficeUiTokens.text.withValues(alpha: 0.68),
              ),
            ),
          ),
      ],
    );
  }
}

class _ExamAttemptHistoryLine extends StatelessWidget {
  const _ExamAttemptHistoryLine({
    required this.attempt,
    required this.textTheme,
  });

  final ExamAttempt attempt;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        '#${attempt.attemptNumber} · '
        '${BackofficeFormatters.examResult(attempt.result)} · '
        '${BackofficeFormatters.dateUi(attempt.examDate)}',
        style: textTheme.bodySmall,
      ),
    );
  }
}

class _SectionContabilita extends StatelessWidget {
  const _SectionContabilita({
    required this.view,
    required this.repository,
    required this.onRefreshDetail,
  });

  final StudentAdmin360View view;
  final BackofficeRepository repository;
  final BackofficeDetailRefresh onRefreshDetail;

  static String _paymentStatusLabel(StudentFinancialSummary f) {
    if (f.registrationFeeCents == 0) return 'Quota non impostata';
    if (f.remainingBalanceCents <= 0) return 'Saldo azzerato';
    return 'Saldo aperto';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final f = view.financialSummary;
    final quotaUnset = f.registrationFeeCents == 0;

    return _SectionScroll(
      child: _SectionContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: BackofficeUiTokens.primary,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => showAddPaymentDialog(
                    context,
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                  ),
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Aggiungi pagamento'),
                ),
                OutlinedButton.icon(
                  onPressed: () => showOnboardingRegistrationFeeDialog(
                    context,
                    view: view,
                    repository: repository,
                    onRefreshDetail: onRefreshDetail,
                  ),
                  icon: const Icon(Icons.euro_symbol),
                  label: Text(quotaUnset ? 'Imposta quota' : 'Modifica quota'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _InfoCard(
              title: 'Riepilogo',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _kvRow(
                    'Quota pratica',
                    BackofficeFormatters.moneyEur(f.registrationFeeCents),
                    textTheme,
                  ),
                  if (quotaUnset) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Imposta la quota pratica per calcolare correttamente '
                      'il saldo residuo.',
                      style: textTheme.bodySmall?.copyWith(
                        color: BackofficeUiTokens.text.withValues(alpha: 0.68),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  _kvRow(
                    'Incassato',
                    BackofficeFormatters.moneyEur(f.totalPaidCents),
                    textTheme,
                  ),
                  _kvRow(
                    'Residuo',
                    BackofficeFormatters.moneyEur(f.remainingBalanceCents),
                    textTheme,
                  ),
                  _kvRow('Stato pagamenti', _paymentStatusLabel(f), textTheme),
                  if (f.accountingNotes != null &&
                      f.accountingNotes!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Note contabili', style: textTheme.labelLarge),
                    SelectableText(
                      f.accountingNotes!,
                      style: textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            _InfoCard(
              title: 'Movimenti (${view.payments.length})',
              child: view.payments.isEmpty
                  ? Text(
                      'Nessun pagamento registrato',
                      style: textTheme.bodySmall,
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: view.payments
                          .map(
                            (pay) => _PaymentHistoryRow(
                              payment: pay,
                              textTheme: textTheme,
                            ),
                          )
                          .toList(),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentHistoryRow extends StatelessWidget {
  const _PaymentHistoryRow({required this.payment, required this.textTheme});

  final PaymentReceived payment;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    final receipt = payment.receiptReference?.trim();
    final notes = payment.notes?.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: BackofficeUiTokens.neutral),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 88,
              child: Text(
                BackofficeFormatters.dateUi(payment.receivedAt),
                style: textTheme.labelSmall?.copyWith(
                  color: BackofficeUiTokens.text.withValues(alpha: 0.72),
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          BackofficeFormatters.moneyEur(payment.amountCents),
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: BackofficeUiTokens.primary,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: BackofficeUiTokens.primary.withValues(
                            alpha: 0.1,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          BackofficeFormatters.paymentMethod(payment.method),
                          style: textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: BackofficeUiTokens.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (receipt != null && receipt.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Ricevuta: $receipt',
                      style: textTheme.bodySmall?.copyWith(
                        color: BackofficeUiTokens.text.withValues(alpha: 0.78),
                      ),
                    ),
                  ],
                  if (notes != null && notes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      notes,
                      style: textTheme.bodySmall?.copyWith(
                        color: BackofficeUiTokens.text.withValues(alpha: 0.68),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
