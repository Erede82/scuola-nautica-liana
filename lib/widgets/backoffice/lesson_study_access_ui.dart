import 'package:flutter/material.dart';

import '../../data/license_catalog.dart';
import '../../domain/backoffice/backoffice.dart';
import '../../models/license_models.dart';
import '../../theme/app_visual_tokens.dart';

/// Stato visivo di accesso a una lezione (tutte le schede quiz del catalogo).
enum LessonSheetAccessVisualStatus { unlocked, blocked, partial }

class LessonStudyAccessStatus {
  const LessonStudyAccessStatus({
    required this.status,
    required this.badgeLabel,
    required this.subtitle,
  });

  final LessonSheetAccessVisualStatus status;
  final String badgeLabel;
  final String subtitle;

  Color get backgroundColor {
    switch (status) {
      case LessonSheetAccessVisualStatus.unlocked:
        return const Color(0xFFE8F5EC);
      case LessonSheetAccessVisualStatus.blocked:
        return const Color(0xFFFCEEEF);
      case LessonSheetAccessVisualStatus.partial:
        return const Color(0xFFFFF4E5);
    }
  }

  Color get borderColor {
    switch (status) {
      case LessonSheetAccessVisualStatus.unlocked:
        return const Color(0xFF2E9E5B).withValues(alpha: 0.38);
      case LessonSheetAccessVisualStatus.blocked:
        return const Color(0xFFC62828).withValues(alpha: 0.28);
      case LessonSheetAccessVisualStatus.partial:
        return const Color(0xFFC27C1C).withValues(alpha: 0.38);
    }
  }

  Color get badgeColor {
    switch (status) {
      case LessonSheetAccessVisualStatus.unlocked:
        return const Color(0xFF2E9E5B);
      case LessonSheetAccessVisualStatus.blocked:
        return const Color(0xFFC62828);
      case LessonSheetAccessVisualStatus.partial:
        return const Color(0xFFC27C1C);
    }
  }

  IconData get badgeIcon {
    switch (status) {
      case LessonSheetAccessVisualStatus.unlocked:
        return Icons.lock_open_rounded;
      case LessonSheetAccessVisualStatus.blocked:
        return Icons.lock_rounded;
      case LessonSheetAccessVisualStatus.partial:
        return Icons.warning_amber_rounded;
    }
  }

  bool get isUnlockedForAction =>
      status == LessonSheetAccessVisualStatus.unlocked;

  String get primaryActionLabel =>
      isUnlockedForAction ? 'Blocca lezione' : 'Sblocca lezione';

  /// Etichetta breve per il controllo stato/azione compatto.
  String get compactActionLabel =>
      isUnlockedForAction ? 'Blocca' : 'Sblocca';
}

LessonStudyAccessStatus resolveLessonSheetAccessStatus({
  required Iterable<LessonQuizSheetUnlock> sheetUnlocks,
  required LicenseCategoryId categoryId,
  required int lessonNumber,
  required int quizSheets,
  bool? optimisticUnlocked,
}) {
  if (optimisticUnlocked != null) {
    return LessonStudyAccessStatus(
      status: optimisticUnlocked
          ? LessonSheetAccessVisualStatus.unlocked
          : LessonSheetAccessVisualStatus.blocked,
      badgeLabel: optimisticUnlocked ? 'Sbloccata' : 'Bloccata',
      subtitle: optimisticUnlocked
          ? 'Tutte le schede disponibili'
          : 'Lezione non accessibile',
    );
  }

  var anyTrue = false;
  var anyFalse = false;
  for (var s = 1; s <= quizSheets; s++) {
    final on = _sheetUnlockedInList(
      sheetUnlocks,
      categoryId,
      lessonNumber,
      s,
    );
    if (on) {
      anyTrue = true;
    } else {
      anyFalse = true;
    }
  }

  if (anyTrue && anyFalse) {
    return const LessonStudyAccessStatus(
      status: LessonSheetAccessVisualStatus.partial,
      badgeLabel: 'Parziale',
      subtitle: 'Alcune schede disponibili — uniforma con un’azione',
    );
  }
  if (anyTrue) {
    return const LessonStudyAccessStatus(
      status: LessonSheetAccessVisualStatus.unlocked,
      badgeLabel: 'Sbloccata',
      subtitle: 'Tutte le schede disponibili',
    );
  }
  return const LessonStudyAccessStatus(
    status: LessonSheetAccessVisualStatus.blocked,
    badgeLabel: 'Bloccata',
    subtitle: 'Lezione non accessibile',
  );
}

bool _sheetUnlockedInList(
  Iterable<LessonQuizSheetUnlock> sheetUnlocks,
  LicenseCategoryId categoryId,
  int lessonNumber,
  int sheetNumber,
) {
  for (final e in sheetUnlocks) {
    if (e.categoryId == categoryId &&
        e.lessonNumber == lessonNumber &&
        e.sheetNumber == sheetNumber) {
      return e.unlocked;
    }
  }
  return false;
}

/// Card lezione per Accessi studio / dialog gestione schede.
class LessonStudyAccessLessonCard extends StatelessWidget {
  const LessonStudyAccessLessonCard({
    super.key,
    required this.lessonTitle,
    required this.status,
    this.saving = false,
    this.onPrimaryAction,
    this.compactActionLabel = false,
    this.margin = const EdgeInsets.only(bottom: 10),
    this.showSubtitle = false,
  });

  final String lessonTitle;
  final LessonStudyAccessStatus status;
  final bool saving;
  final VoidCallback? onPrimaryAction;

  /// Se true: etichette brevi «Sblocca» / «Blocca» (tab Studio scheda allievo).
  final bool compactActionLabel;
  final EdgeInsetsGeometry margin;

  /// Descrizione sotto il titolo (disattivata di default: stato già nel badge).
  final bool showSubtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final actionLabel = compactActionLabel || onPrimaryAction != null
        ? status.compactActionLabel
        : status.primaryActionLabel;

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: status.backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: status.borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    lessonTitle,
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppVisual.ink,
                      height: 1.2,
                      fontSize: 14,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (onPrimaryAction != null)
                  _StatusActionChip(
                    status: status,
                    saving: saving,
                    actionLabel: saving ? 'Salvataggio…' : actionLabel,
                    onPressed: saving ? null : onPrimaryAction,
                  )
                else
                  _StatusBadge(status: status, saving: saving),
              ],
            ),
            if (showSubtitle) ...[
              const SizedBox(height: 6),
              Text(
                status.subtitle,
                style: textTheme.bodySmall?.copyWith(
                  color: AppVisual.ink.withValues(alpha: 0.78),
                  height: 1.3,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Griglia lezioni: 2 colonne da [twoColumnMinWidth] in su, altrimenti 1.
class LessonStudyAccessLessonGrid extends StatelessWidget {
  const LessonStudyAccessLessonGrid({
    super.key,
    required this.children,
    this.twoColumnMinWidth = 720,
    this.spacing = 8,
  });

  final List<Widget> children;
  final double twoColumnMinWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth >= twoColumnMinWidth;
        if (!twoCol) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                children[i],
              ],
            ],
          );
        }

        // Prima metà a sinistra, seconda a destra (es. 14 lezioni → 7+7).
        final mid = (children.length + 1) ~/ 2;
        final left = children.sublist(0, mid);
        final right = children.sublist(mid);

        Widget column(List<Widget> items) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) SizedBox(height: spacing),
                items[i],
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: column(left)),
            SizedBox(width: spacing),
            Expanded(child: column(right)),
          ],
        );
      },
    );
  }
}

/// Controllo unico stato + azione (Sblocca / Blocca).
class _StatusActionChip extends StatelessWidget {
  const _StatusActionChip({
    required this.status,
    required this.saving,
    required this.actionLabel,
    required this.onPressed,
  });

  final LessonStudyAccessStatus status;
  final bool saving;
  final String actionLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = status.badgeColor;
    return Material(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        key: const Key('lesson_study_access_status_action'),
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (saving)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(
                  status.isUnlockedForAction
                      ? Icons.lock_rounded
                      : Icons.lock_open_rounded,
                  size: 14,
                  color: color,
                ),
              const SizedBox(width: 5),
              Text(
                actionLabel,
                style: textTheme.labelMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status, required this.saving});

  final LessonStudyAccessStatus status;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: status.badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: status.badgeColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (saving)
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: status.badgeColor,
              ),
            )
          else
            Icon(status.badgeIcon, size: 14, color: status.badgeColor),
          const SizedBox(width: 6),
          Text(
            saving ? 'Salvataggio' : status.badgeLabel,
            style: textTheme.labelMedium?.copyWith(
              color: status.badgeColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pillole riepilogo lezioni (sbloccate / bloccate / parziali).
class LessonStudyAccessSummaryPills extends StatelessWidget {
  const LessonStudyAccessSummaryPills({
    super.key,
    required this.sheetUnlocks,
    required this.categoryId,
  });

  final List<LessonQuizSheetUnlock> sheetUnlocks;
  final LicenseCategoryId categoryId;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final category = LicenseCatalog.byId(categoryId);
    final lessons =
        category.lessons.where((l) => l.quizSheets > 0).toList(growable: false);

    var unlocked = 0;
    var blocked = 0;
    var partial = 0;
    for (final lesson in lessons) {
      final st = resolveLessonSheetAccessStatus(
        sheetUnlocks: sheetUnlocks,
        categoryId: categoryId,
        lessonNumber: lesson.number,
        quizSheets: lesson.quizSheets,
      );
      switch (st.status) {
        case LessonSheetAccessVisualStatus.unlocked:
          unlocked++;
        case LessonSheetAccessVisualStatus.blocked:
          blocked++;
        case LessonSheetAccessVisualStatus.partial:
          partial++;
      }
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _SummaryPill(
          label: 'Sbloccate',
          count: unlocked,
          color: const Color(0xFF2E9E5B),
          textTheme: textTheme,
        ),
        _SummaryPill(
          label: 'Bloccate',
          count: blocked,
          color: const Color(0xFFC62828),
          textTheme: textTheme,
        ),
        if (partial > 0)
          _SummaryPill(
            label: 'Parziali',
            count: partial,
            color: const Color(0xFFC27C1C),
            textTheme: textTheme,
          ),
      ],
    );
  }
}

/// Riepilogo read-only per Scheda 360 → Studio.
class LessonStudyAccessSummaryList extends StatelessWidget {
  const LessonStudyAccessSummaryList({
    super.key,
    required this.sheetUnlocks,
    required this.categoryId,
  });

  final List<LessonQuizSheetUnlock> sheetUnlocks;
  final LicenseCategoryId categoryId;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final category = LicenseCatalog.byId(categoryId);
    final lessons =
        category.lessons.where((l) => l.quizSheets > 0).toList(growable: false);

    if (!category.isAvailable || lessons.isEmpty) {
      return Text(
        'Nessuna lezione nel catalogo per questa categoria.',
        style: textTheme.bodySmall,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LessonStudyAccessSummaryPills(
          sheetUnlocks: sheetUnlocks,
          categoryId: categoryId,
        ),
        const SizedBox(height: 12),
        ...lessons.map((lesson) {
          final st = resolveLessonSheetAccessStatus(
            sheetUnlocks: sheetUnlocks,
            categoryId: categoryId,
            lessonNumber: lesson.number,
            quizSheets: lesson.quizSheets,
          );
          return LessonStudyAccessLessonCard(
            lessonTitle: lesson.title,
            status: st,
          );
        }),
      ],
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.count,
    required this.color,
    required this.textTheme,
  });

  final String label;
  final int count;
  final Color color;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppVisual.border.withValues(alpha: 0.72)),
      ),
      child: Text(
        '$label: $count',
        style: textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w800,
          color: AppVisual.ink,
        ),
      ),
    );
  }
}
