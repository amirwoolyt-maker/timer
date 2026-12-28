// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../core/theme/app_scenes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../data/konkoor_db/konkoor_db.dart';
import 'planner_assets.dart';

/// View-model representing one calendar day resolved from Hive (or Drift fallback).
class PlannerDayViewModel {
  const PlannerDayViewModel({
    required this.dayIndex,
    required this.date,
    required this.dateIso,
    required this.isToday,
    required this.schedule,
    required this.isPersisted,
    required this.isInheritedRecurring,
    required this.isRepeatWeekly,
    required this.dayExceptionReason,
    required this.blockExceptions,
  });

  final int dayIndex; // 0..6 (Sat..Fri)
  final DateTime date;
  final String dateIso;
  final bool isToday;
  final DailySchedule schedule;
  final bool isPersisted;
  final bool isInheritedRecurring;
  final bool isRepeatWeekly;
  final String? dayExceptionReason;
  final Map<String, String> blockExceptions;

  bool get hasDayException => dayExceptionReason != null;

  bool isBlockException(String blockId) =>
      hasDayException || blockExceptions.containsKey(blockId);

  List<ScheduleColumn> get visibleColumns =>
      schedule.sortedColumns.where((c) => c.isVisible).toList();

  List<ScheduleColumn> get hiddenColumns =>
      schedule.sortedColumns.where((c) => !c.isVisible).toList();
}

/// Reusable dynamic Konkoor planning table widget supporting both:
/// - [PlannerViewMode.weekly]: 7-day planner with Flow-backed dynamic columns
/// - [PlannerViewMode.daily]: Hourly intervals × dynamic columns matrix table
class KonkoorScheduleTable extends StatelessWidget {
  const KonkoorScheduleTable({
    required this.mode,
    required this.english,
    required this.activeScene,
    required this.dayNamesFa,
    required this.dayNamesEn,
    required this.days,
    required this.selectedDayIndex,
    required this.timeIntervals,
    required this.isCustomIntervals,
    required this.legendColumns,
    required this.onSelectDay,
    required this.onOpenBlockEditor,
    required this.onAddBlockForCell,
    required this.onToggleBlockCompletion,
    required this.onToggleDayException,
    required this.onAddColumn,
    required this.onEditColumn,
    required this.onRemoveColumn,
    required this.onMoveColumn,
    required this.onToggleColumnVisibility,
    required this.onRestoreDefaultColumns,
    required this.onAddInterval,
    required this.onRemoveInterval,
    required this.onResetIntervals,
    super.key,
  });

  final PlannerViewMode mode;
  final bool english;
  final AppScene activeScene;
  final List<String> dayNamesFa;
  final List<String> dayNamesEn;
  final List<PlannerDayViewModel> days;
  final int selectedDayIndex;
  final List<TimeSlotRange> timeIntervals;
  final bool isCustomIntervals;
  final List<ScheduleColumn> legendColumns;

  final ValueChanged<int> onSelectDay;
  final void Function(PlannerDayViewModel day, StudyBlock block)
  onOpenBlockEditor;
  final void Function(
    PlannerDayViewModel day, {
    String? columnId,
    TimeSlotRange? interval,
    bool fullDay,
  })
  onAddBlockForCell;
  final void Function(PlannerDayViewModel day, StudyBlock block)
  onToggleBlockCompletion;
  final ValueChanged<PlannerDayViewModel> onToggleDayException;

  final VoidCallback onAddColumn;
  final ValueChanged<ScheduleColumn> onEditColumn;
  final ValueChanged<ScheduleColumn> onRemoveColumn;
  final void Function(ScheduleColumn column, int delta) onMoveColumn;
  final ValueChanged<ScheduleColumn> onToggleColumnVisibility;
  final VoidCallback onRestoreDefaultColumns;

  final VoidCallback onAddInterval;
  final ValueChanged<TimeSlotRange> onRemoveInterval;
  final VoidCallback onResetIntervals;

  @override
  Widget build(BuildContext context) {
    final visibleLegend = legendColumns.where((c) => c.isVisible).toList();
    final hiddenLegend = legendColumns.where((c) => !c.isVisible).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ColumnLegendBar(
          english: english,
          visibleColumns: visibleLegend,
          hiddenColumns: hiddenLegend,
          onAddColumn: onAddColumn,
          onEditColumn: onEditColumn,
          onRemoveColumn: onRemoveColumn,
          onMoveColumn: onMoveColumn,
          onToggleVisibility: onToggleColumnVisibility,
          onRestoreDefaults: onRestoreDefaultColumns,
        ),
        const SizedBox(height: 10),
        if (mode == PlannerViewMode.weekly) ...[
          _TimeIntervalBar(
            english: english,
            intervals: timeIntervals,
            isCustom: isCustomIntervals,
            onAddInterval: onAddInterval,
            onRemoveInterval: onRemoveInterval,
            onResetIntervals: onResetIntervals,
            onTapInterval: (range) {
              final target = days[selectedDayIndex.clamp(0, days.length - 1)];
              onAddBlockForCell(
                target,
                columnId: visibleLegend.any((c) => c.id == kColumnTimeSlotId)
                    ? kColumnTimeSlotId
                    : visibleLegend.firstOrNull?.id,
                interval: range,
              );
            },
          ),
          const SizedBox(height: 12),
          for (final day in days)
            _WeeklyDayCard(
              day: day,
              dayNamesFa: dayNamesFa,
              dayNamesEn: dayNamesEn,
              english: english,
              activeScene: activeScene,
              isSelected: day.dayIndex == selectedDayIndex,
              onOpenDay: () => onSelectDay(day.dayIndex),
              onToggleDayException: () => onToggleDayException(day),
              onAddBlock: () => onAddBlockForCell(
                day,
                fullDay: day.dayIndex == 6 && day.schedule.blocks.isEmpty,
              ),
              onAddBlockInColumn: (col) => onAddBlockForCell(
                day,
                columnId: col.id,
                fullDay: col.type == ScheduleColumnType.exam,
              ),
              onOpenBlock: (block) => onOpenBlockEditor(day, block),
              onToggleBlockCompletion: (block) =>
                  onToggleBlockCompletion(day, block),
              onAddColumn: onAddColumn,
              onRestoreDefaultColumns: onRestoreDefaultColumns,
            ),
        ] else
          _DailyMatrixView(
            day: days[selectedDayIndex.clamp(0, days.length - 1)],
            english: english,
            activeScene: activeScene,
            dayNamesFa: dayNamesFa,
            dayNamesEn: dayNamesEn,
            timeIntervals: timeIntervals,
            isCustomIntervals: isCustomIntervals,
            onToggleDayException: () => onToggleDayException(
              days[selectedDayIndex.clamp(0, days.length - 1)],
            ),
            onOpenBlock: (block) => onOpenBlockEditor(
              days[selectedDayIndex.clamp(0, days.length - 1)],
              block,
            ),
            onAddBlockForCell: ({columnId, interval, fullDay = false}) =>
                onAddBlockForCell(
                  days[selectedDayIndex.clamp(0, days.length - 1)],
                  columnId: columnId,
                  interval: interval,
                  fullDay: fullDay,
                ),
            onToggleBlockCompletion: (block) => onToggleBlockCompletion(
              days[selectedDayIndex.clamp(0, days.length - 1)],
              block,
            ),
            onAddColumn: onAddColumn,
            onEditColumn: onEditColumn,
            onRemoveColumn: onRemoveColumn,
            onMoveColumn: onMoveColumn,
            onToggleColumnVisibility: onToggleColumnVisibility,
            onRestoreDefaultColumns: onRestoreDefaultColumns,
            onAddInterval: onAddInterval,
            onRemoveInterval: onRemoveInterval,
            onResetIntervals: onResetIntervals,
          ),
      ],
    );
  }
}

class _ColumnLegendBar extends StatelessWidget {
  const _ColumnLegendBar({
    required this.english,
    required this.visibleColumns,
    required this.hiddenColumns,
    required this.onAddColumn,
    required this.onEditColumn,
    required this.onRemoveColumn,
    required this.onMoveColumn,
    required this.onToggleVisibility,
    required this.onRestoreDefaults,
  });

  final bool english;
  final List<ScheduleColumn> visibleColumns;
  final List<ScheduleColumn> hiddenColumns;
  final VoidCallback onAddColumn;
  final ValueChanged<ScheduleColumn> onEditColumn;
  final ValueChanged<ScheduleColumn> onRemoveColumn;
  final void Function(ScheduleColumn column, int delta) onMoveColumn;
  final ValueChanged<ScheduleColumn> onToggleVisibility;
  final VoidCallback onRestoreDefaults;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.mutedOf(context);

    if (visibleColumns.isEmpty && hiddenColumns.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Theme.of(context).dividerColor),
        ),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              english ? 'No columns configured.' : 'ستونی در جدول فعال نیست.',
              style: TextStyle(color: muted, fontSize: 12),
            ),
            OutlinedButton.icon(
              onPressed: onAddColumn,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: Text(english ? 'Add column' : 'افزودن ستون'),
            ),
            TextButton.icon(
              onPressed: onRestoreDefaults,
              icon: const Icon(Icons.restore_rounded, size: 16),
              label: Text(english ? 'Restore defaults' : 'بازگردانی پیش‌فرض'),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < visibleColumns.length; i++)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: _ColumnPill(
                    column: visibleColumns[i],
                    index: i,
                    totalCount: visibleColumns.length,
                    english: english,
                    onEdit: () => onEditColumn(visibleColumns[i]),
                    onRemove: () => onRemoveColumn(visibleColumns[i]),
                    onMoveLeft: i > 0
                        ? () => onMoveColumn(visibleColumns[i], -1)
                        : null,
                    onMoveRight: i < visibleColumns.length - 1
                        ? () => onMoveColumn(visibleColumns[i], 1)
                        : null,
                    onHide: () => onToggleVisibility(visibleColumns[i]),
                  ),
                ),
              if (hiddenColumns.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: PopupMenuButton<ScheduleColumn>(
                    key: const Key('restore-hidden-columns-menu'),
                    tooltip: english ? 'Show hidden columns' : 'نمایش ستون‌های مخفی',
                    onSelected: onToggleVisibility,
                    itemBuilder: (_) => [
                      for (final col in hiddenColumns)
                        PopupMenuItem<ScheduleColumn>(
                          value: col,
                          child: Row(
                            children: [
                              Icon(
                                iconForColumn(col),
                                size: 16,
                                color: columnAccentColor(col),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  displayColumnTitle(col, english: english),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.visibility_outlined,
                            size: 15,
                            color: primary,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            english
                                ? '${hiddenColumns.length} hidden'
                                : '${faDigits(hiddenColumns.length)} مخفی',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ColumnPill extends StatelessWidget {
  const _ColumnPill({
    required this.column,
    required this.index,
    required this.totalCount,
    required this.english,
    required this.onEdit,
    required this.onRemove,
    required this.onMoveLeft,
    required this.onMoveRight,
    required this.onHide,
  });

  final ScheduleColumn column;
  final int index;
  final int totalCount;
  final bool english;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final VoidCallback? onMoveLeft;
  final VoidCallback? onMoveRight;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final accent = columnAccentColor(column);
    final scene = sceneForColumn(column);
    final title = displayColumnTitle(column, english: english);

    return PlannerArtBackdrop(
      key: Key('legend-col-${column.id}'),
      scene: scene,
      accent: accent,
      borderRadius: BorderRadius.circular(12),
      imageOpacity: 0.28,
      cacheWidth: 200,
      padding: const EdgeInsetsDirectional.fromSTEB(9, 5, 4, 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconForColumn(column), size: 15, color: accent),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 2),
          _ColumnPopupMenu(
            menuKey: Key('col-menu-${column.id}'),
            column: column,
            english: english,
            canMovePrev: onMoveLeft != null,
            canMoveNext: onMoveRight != null,
            onEdit: onEdit,
            onRemove: onRemove,
            onMovePrev: onMoveLeft,
            onMoveNext: onMoveRight,
            onHide: onHide,
          ),
        ],
      ),
    );
  }
}

class _ColumnPopupMenu extends StatelessWidget {
  const _ColumnPopupMenu({
    required this.menuKey,
    required this.column,
    required this.english,
    required this.canMovePrev,
    required this.canMoveNext,
    required this.onEdit,
    required this.onRemove,
    required this.onHide,
    this.onMovePrev,
    this.onMoveNext,
  });

  final Key menuKey;
  final ScheduleColumn column;
  final bool english;
  final bool canMovePrev;
  final bool canMoveNext;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final VoidCallback onHide;
  final VoidCallback? onMovePrev;
  final VoidCallback? onMoveNext;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      key: menuKey,
      tooltip: english ? 'Column actions' : 'تنظیمات ستون',
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      iconSize: 16,
      icon: const Icon(Icons.more_vert_rounded, size: 16),
      onSelected: (value) {
        switch (value) {
          case 'edit':
            onEdit();
          case 'prev':
            onMovePrev?.call();
          case 'next':
            onMoveNext?.call();
          case 'hide':
            onHide();
          case 'remove':
            onRemove();
        }
      },
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'edit',
          child: Row(
            children: [
              const Icon(Icons.edit_outlined, size: 16),
              const SizedBox(width: 8),
              Text(english ? 'Edit column' : 'ویرایش ستون'),
            ],
          ),
        ),
        if (canMovePrev)
          PopupMenuItem(
            value: 'prev',
            child: Row(
              children: [
                const Icon(Icons.arrow_back_rounded, size: 16),
                const SizedBox(width: 8),
                Text(english ? 'Move earlier' : 'انتقال به قبل'),
              ],
            ),
          ),
        if (canMoveNext)
          PopupMenuItem(
            value: 'next',
            child: Row(
              children: [
                const Icon(Icons.arrow_forward_rounded, size: 16),
                const SizedBox(width: 8),
                Text(english ? 'Move later' : 'انتقال به بعد'),
              ],
            ),
          ),
        PopupMenuItem(
          value: 'hide',
          child: Row(
            children: [
              const Icon(Icons.visibility_off_outlined, size: 16),
              const SizedBox(width: 8),
              Text(english ? 'Hide column' : 'مخفی کردن'),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'remove',
          child: Row(
            children: [
              Icon(
                Icons.delete_outline_rounded,
                size: 16,
                color: AppColors.redOf(ctx),
              ),
              const SizedBox(width: 8),
              Text(
                english ? 'Remove column' : 'حذف ستون',
                style: TextStyle(color: AppColors.redOf(ctx)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TimeIntervalBar extends StatelessWidget {
  const _TimeIntervalBar({
    required this.english,
    required this.intervals,
    required this.isCustom,
    required this.onAddInterval,
    required this.onRemoveInterval,
    required this.onResetIntervals,
    required this.onTapInterval,
  });

  final bool english;
  final List<TimeSlotRange> intervals;
  final bool isCustom;
  final VoidCallback onAddInterval;
  final ValueChanged<TimeSlotRange> onRemoveInterval;
  final VoidCallback onResetIntervals;
  final ValueChanged<TimeSlotRange> onTapInterval;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.mutedOf(context);
    final primary = Theme.of(context).colorScheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.schedule_rounded, size: 14, color: primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  english ? 'Hourly intervals' : 'بازه‌های ساعتی جدول',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (isCustom)
                TextButton(
                  key: const Key('reset-intervals-btn'),
                  onPressed: onResetIntervals,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(
                    english ? 'Reset' : 'پیش‌فرض',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (intervals.isEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  english
                      ? 'No hourly intervals.'
                      : 'بازه ساعتی فعالی وجود ندارد.',
                  style: TextStyle(color: muted, fontSize: 11),
                ),
                ActionChip(
                  avatar: const Icon(Icons.add_rounded, size: 15),
                  label: Text(
                    english ? 'Add interval' : 'افزودن بازه',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: onAddInterval,
                ),
              ],
            )
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final range in intervals)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: Container(
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: primary.withValues(alpha: 0.24),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              key: Key('interval-chip-${range.id}'),
                              onTap: () => onTapInterval(range),
                              borderRadius: BorderRadius.circular(999),
                              child: Padding(
                                padding: const EdgeInsetsDirectional.fromSTEB(
                                  10,
                                  4,
                                  4,
                                  4,
                                ),
                                child: Text(
                                  formatTimeRangeLabel(
                                    range,
                                    english: english,
                                    compact: true,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            InkWell(
                              key: Key('remove-interval-${range.id}'),
                              onTap: () => onRemoveInterval(range),
                              borderRadius: BorderRadius.circular(999),
                              child: Tooltip(
                                message: english
                                    ? 'Remove interval'
                                    : 'حذف بازه',
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 28,
                                  ),
                                  child: Padding(
                                    padding:
                                        const EdgeInsetsDirectional.fromSTEB(
                                          4,
                                          6,
                                          6,
                                          6,
                                        ),
                                    child: Icon(
                                      Icons.remove_circle_outline_rounded,
                                      size: 15,
                                      color: muted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WeeklyDayCard extends StatelessWidget {
  const _WeeklyDayCard({
    required this.day,
    required this.dayNamesFa,
    required this.dayNamesEn,
    required this.english,
    required this.activeScene,
    required this.isSelected,
    required this.onOpenDay,
    required this.onToggleDayException,
    required this.onAddBlock,
    required this.onAddBlockInColumn,
    required this.onOpenBlock,
    required this.onToggleBlockCompletion,
    required this.onAddColumn,
    required this.onRestoreDefaultColumns,
  });

  final PlannerDayViewModel day;
  final List<String> dayNamesFa;
  final List<String> dayNamesEn;
  final bool english;
  final AppScene activeScene;
  final bool isSelected;
  final VoidCallback onOpenDay;
  final VoidCallback onToggleDayException;
  final VoidCallback onAddBlock;
  final ValueChanged<ScheduleColumn> onAddBlockInColumn;
  final ValueChanged<StudyBlock> onOpenBlock;
  final ValueChanged<StudyBlock> onToggleBlockCompletion;
  final VoidCallback onAddColumn;
  final VoidCallback onRestoreDefaultColumns;

  @override
  Widget build(BuildContext context) {
    final j = Jalali.fromDateTime(day.date);
    final primary = Theme.of(context).colorScheme.primary;
    final red = AppColors.redOf(context);
    final muted = AppColors.mutedOf(context);
    final dayScene = sceneForWeekday(
      day.dayIndex,
      isToday: day.isToday,
      activeScene: activeScene,
    );
    final dayAccent = day.hasDayException
        ? red
        : day.dayIndex == 6
        ? const Color(0xFF10B981)
        : primary;
    final columns = day.visibleColumns;
    final knownColIds = columns.map((c) => c.id).toSet();
    final hiddenColIds = day.hiddenColumns.map((c) => c.id).toSet();
    final hiddenBlockCount = day.schedule.blocks
        .where((b) => hiddenColIds.contains(b.columnId))
        .length;
    final orphanBlocks = day.schedule.sortedBlocks
        .where(
          (b) =>
              !knownColIds.contains(b.columnId) &&
              !hiddenColIds.contains(b.columnId),
        )
        .toList();
    final orphanColumn = ScheduleColumn(
      id: '__orphan__',
      title: english ? 'Other' : 'سایر برنامه‌ها',
      type: ScheduleColumnType.custom,
      colorHex: '#6366F1',
    );
    final plannedMinutes = day.schedule.totalPlannedMinutes;
    final completedMinutes = day.schedule.totalCompletedMinutes;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: day.hasDayException
              ? red.withValues(alpha: 0.48)
              : day.isToday || isSelected
              ? primary.withValues(alpha: 0.56)
              : Theme.of(context).dividerColor,
          width: day.isToday ? 1.6 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Clickable day header badge with Flow/AI artwork backdrop
              Expanded(
                child: InkWell(
                  key: Key('open-day-${day.dayIndex}'),
                  onTap: onOpenDay,
                  borderRadius: BorderRadius.circular(12),
                  child: PlannerArtBackdrop(
                    scene: dayScene,
                    accent: dayAccent,
                    borderRadius: BorderRadius.circular(12),
                    imageOpacity: 0.30,
                    cacheWidth: 260,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: dayAccent.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            day.dayIndex == 6
                                ? Icons.assignment_turned_in_rounded
                                : Icons.calendar_today_rounded,
                            size: 14,
                            color: dayAccent,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      english
                                          ? dayNamesEn[day.dayIndex]
                                          : dayNamesFa[day.dayIndex],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                        color: day.hasDayException
                                            ? red
                                            : day.isToday
                                            ? primary
                                            : null,
                                      ),
                                    ),
                                  ),
                                  if (day.isToday) ...[
                                    const SizedBox(width: 5),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: primary.withValues(alpha: 0.20),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        english ? 'Today' : 'امروز',
                                        style: TextStyle(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          color: primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${_shortJalali(j, english: english)}'
                                '${plannedMinutes > 0 ? ' · ${formatMinutesSummary(completedMinutes, english: english)}/${formatMinutesSummary(plannedMinutes, english: english)}' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 10, color: muted),
                              ),
                            ],
                          ),
                        ),
                        if (day.isInheritedRecurring || day.isRepeatWeekly)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 4),
                            child: Tooltip(
                              message: english
                                  ? 'Repeats weekly'
                                  : 'تکرار هفتگی',
                              child: Icon(
                                Icons.repeat_rounded,
                                size: 13,
                                color: muted,
                              ),
                            ),
                          ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: muted,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                key: Key('toggle-day-exception-${day.dayIndex}'),
                tooltip: day.hasDayException
                    ? (english ? 'Remove day exception' : 'حذف استثنای روز')
                    : (english ? 'Mark day exception' : 'ثبت استثنای روز'),
                onPressed: onToggleDayException,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: Icon(
                  day.hasDayException
                      ? Icons.event_busy_rounded
                      : Icons.event_available_outlined,
                  size: 18,
                  color: day.hasDayException ? red : muted,
                ),
              ),
              IconButton(
                key: Key('add-day-block-${day.dayIndex}'),
                tooltip: english ? 'Add block' : 'افزودن بازه',
                onPressed: onAddBlock,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                icon: Icon(
                  Icons.add_circle_outline_rounded,
                  size: 19,
                  color: primary,
                ),
              ),
            ],
          ),
          if (day.hasDayException) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: red.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                (day.dayExceptionReason ?? '').trim().isEmpty
                    ? (english ? 'Day exception' : 'استثنا برای این روز')
                    : day.dayExceptionReason!.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: red,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          if (hiddenBlockCount > 0) ...[
            const SizedBox(height: 6),
            _StatusChip(
              icon: Icons.visibility_off_outlined,
              label: english
                  ? '$hiddenBlockCount block(s) in hidden column(s)'
                  : '${faDigits(hiddenBlockCount)} برنامه در ستون‌های مخفی',
              color: muted,
            ),
          ],
          const SizedBox(height: 8),
          if (columns.isEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                TextButton.icon(
                  onPressed: onAddColumn,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: Text(english ? 'Add column' : 'افزودن ستون'),
                ),
                TextButton.icon(
                  onPressed: onRestoreDefaultColumns,
                  icon: const Icon(Icons.restore_rounded, size: 16),
                  label: Text(english ? 'Restore defaults' : 'بازگردانی پیش‌فرض'),
                ),
              ],
            ),
            if (orphanBlocks.isNotEmpty) ...[
              const SizedBox(height: 6),
              _WeeklyColumnSection(
                day: day,
                column: orphanColumn,
                blocks: orphanBlocks,
                english: english,
                showAddButton: false,
                onAdd: onAddBlock,
                onOpenBlock: onOpenBlock,
                onToggleBlockCompletion: onToggleBlockCompletion,
              ),
            ],
          ] else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final col in columns)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: _WeeklyColumnSection(
                        day: day,
                        column: col,
                        blocks: day.schedule.blocksForColumn(col.id),
                        english: english,
                        onAdd: () => onAddBlockInColumn(col),
                        onOpenBlock: onOpenBlock,
                        onToggleBlockCompletion: onToggleBlockCompletion,
                      ),
                    ),
                  if (orphanBlocks.isNotEmpty)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: _WeeklyColumnSection(
                        day: day,
                        column: orphanColumn,
                        blocks: orphanBlocks,
                        english: english,
                        showAddButton: false,
                        onAdd: onAddBlock,
                        onOpenBlock: onOpenBlock,
                        onToggleBlockCompletion: onToggleBlockCompletion,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WeeklyColumnSection extends StatelessWidget {
  const _WeeklyColumnSection({
    required this.day,
    required this.column,
    required this.blocks,
    required this.english,
    required this.onAdd,
    required this.onOpenBlock,
    required this.onToggleBlockCompletion,
    this.showAddButton = true,
  });

  final PlannerDayViewModel day;
  final ScheduleColumn column;
  final List<StudyBlock> blocks;
  final bool english;
  final VoidCallback onAdd;
  final ValueChanged<StudyBlock> onOpenBlock;
  final ValueChanged<StudyBlock> onToggleBlockCompletion;
  final bool showAddButton;

  @override
  Widget build(BuildContext context) {
    final accent = columnAccentColor(column);
    final scene = sceneForColumn(column);
    final muted = AppColors.mutedOf(context);
    final isExam = column.type == ScheduleColumnType.exam;
    final minWidth = isExam ? 156.0 : 140.0;
    final maxWidth = column.type == ScheduleColumnType.timeSlot ? 210.0 : 176.0;

    return PlannerArtBackdrop(
      key: Key('week-cell-${day.dayIndex}-${column.id}'),
      scene: scene,
      accent: accent,
      borderRadius: BorderRadius.circular(13),
      imageOpacity: 0.22,
      cacheWidth: 240,
      constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(iconForColumn(column), size: 13.5, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  displayColumnTitle(column, english: english),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ),
              if (showAddButton)
                InkWell(
                  key: Key('add-cell-${day.dayIndex}-${column.id}'),
                  onTap: onAdd,
                  borderRadius: BorderRadius.circular(99),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.add_rounded, size: 15, color: accent),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (blocks.isEmpty)
            InkWell(
              onTap: onAdd,
              borderRadius: BorderRadius.circular(9),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.surface.withValues(alpha: 0.52),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: accent.withValues(alpha: 0.20)),
                ),
                child: Text(
                  day.dayIndex == 6 && isExam
                      ? (english
                            ? 'Exam + review'
                            : 'آزمون + تحلیل')
                      : (english ? '+ Add' : '+ افزودن'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: muted,
                  ),
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < blocks.length; i++) ...[
                  if (i > 0) const SizedBox(height: 5),
                  _StudyBlockTile(
                    dateIso: day.dateIso,
                    block: blocks[i],
                    isException: day.isBlockException(blocks[i].id),
                    english: english,
                    compact: true,
                    onTap: () => onOpenBlock(blocks[i]),
                    onToggleComplete: () => onToggleBlockCompletion(blocks[i]),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _DailyMatrixView extends StatelessWidget {
  const _DailyMatrixView({
    required this.day,
    required this.english,
    required this.activeScene,
    required this.dayNamesFa,
    required this.dayNamesEn,
    required this.timeIntervals,
    required this.isCustomIntervals,
    required this.onToggleDayException,
    required this.onOpenBlock,
    required this.onAddBlockForCell,
    required this.onToggleBlockCompletion,
    required this.onAddColumn,
    required this.onEditColumn,
    required this.onRemoveColumn,
    required this.onMoveColumn,
    required this.onToggleColumnVisibility,
    required this.onRestoreDefaultColumns,
    required this.onAddInterval,
    required this.onRemoveInterval,
    required this.onResetIntervals,
  });

  final PlannerDayViewModel day;
  final bool english;
  final AppScene activeScene;
  final List<String> dayNamesFa;
  final List<String> dayNamesEn;
  final List<TimeSlotRange> timeIntervals;
  final bool isCustomIntervals;
  final VoidCallback onToggleDayException;
  final ValueChanged<StudyBlock> onOpenBlock;
  final void Function({
    String? columnId,
    TimeSlotRange? interval,
    bool fullDay,
  })
  onAddBlockForCell;
  final ValueChanged<StudyBlock> onToggleBlockCompletion;
  final VoidCallback onAddColumn;
  final ValueChanged<ScheduleColumn> onEditColumn;
  final ValueChanged<ScheduleColumn> onRemoveColumn;
  final void Function(ScheduleColumn column, int delta) onMoveColumn;
  final ValueChanged<ScheduleColumn> onToggleColumnVisibility;
  final VoidCallback onRestoreDefaultColumns;
  final VoidCallback onAddInterval;
  final ValueChanged<TimeSlotRange> onRemoveInterval;
  final VoidCallback onResetIntervals;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final red = AppColors.redOf(context);
    final amber = AppColors.amberOf(context);
    final muted = AppColors.mutedOf(context);
    final columns = day.visibleColumns;
    final knownColIds = columns.map((c) => c.id).toSet();
    final hiddenColIds = day.hiddenColumns.map((c) => c.id).toSet();
    final hiddenBlockCount = day.schedule.blocks
        .where((b) => hiddenColIds.contains(b.columnId))
        .length;
    final orphanBlocks = day.schedule.sortedBlocks
        .where(
          (b) =>
              !knownColIds.contains(b.columnId) &&
              !hiddenColIds.contains(b.columnId),
        )
        .toList();
    final orphanColumn = ScheduleColumn(
      id: '__orphan__',
      title: english ? 'Other' : 'سایر برنامه‌ها',
      type: ScheduleColumnType.custom,
      colorHex: '#6366F1',
    );
    final dayScene = sceneForWeekday(
      day.dayIndex,
      isToday: day.isToday,
      activeScene: activeScene,
    );

    final allDayBlocks = day.schedule.sortedBlocks
        .where((b) => b.startMinutes == 0 && b.endMinutes >= 1440)
        .toList();
    final orphanAllDay = orphanBlocks
        .where((b) => b.startMinutes == 0 && b.endMinutes >= 1440)
        .toList();
    final timedBlocks = day.schedule.sortedBlocks
        .where((b) => !(b.startMinutes == 0 && b.endMinutes >= 1440))
        .toList();
    final orphanTimed = orphanBlocks
        .where((b) => !(b.startMinutes == 0 && b.endMinutes >= 1440))
        .toList();
    final allDayColumns = <ScheduleColumn>[
      ...columns,
      if (orphanAllDay.isNotEmpty) orphanColumn,
    ];
    final matrixColumns = <ScheduleColumn>[
      ...columns,
      if (orphanTimed.isNotEmpty) orphanColumn,
    ];

    List<StudyBlock> blocksForCellColumn(
      List<StudyBlock> source,
      ScheduleColumn col,
    ) => col.id == '__orphan__'
        ? source
              .where(
                (b) =>
                    !knownColIds.contains(b.columnId) &&
                    !hiddenColIds.contains(b.columnId),
              )
              .toList()
        : source.where((b) => b.columnId == col.id).toList();

    final matchedTimedIds = <String>{
      for (final range in timeIntervals)
        for (final block in timedBlocks)
          if (range.containsBlock(block)) block.id,
    };
    final unmatchedTimed = timedBlocks
        .where((b) => !matchedTimedIds.contains(b.id))
        .toList();

    final planned = day.schedule.totalPlannedMinutes;
    final completed = day.schedule.totalCompletedMinutes;
    final rate = day.schedule.completionRate;
    final hasOverlap = day.schedule.hasOverlap;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Daily Flow-backed summary card
        PlannerArtBackdrop(
          key: const Key('daily-summary-card'),
          scene: dayScene,
          accent: day.hasDayException ? red : primary,
          borderRadius: BorderRadius.circular(18),
          imageOpacity: 0.28,
          cacheWidth: 420,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${english ? dayNamesEn[day.dayIndex] : dayNamesFa[day.dayIndex]} · ${formatJalali(day.date)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          english
                              ? '${formatMinutesSummary(completed, english: true)} / ${formatMinutesSummary(planned, english: true)} completed'
                              : '${formatMinutesSummary(completed, english: false)} از ${formatMinutesSummary(planned, english: false)} تکمیل شده',
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('daily-toggle-day-exception-${day.dayIndex}'),
                    tooltip: day.hasDayException
                        ? (english ? 'Remove exception' : 'حذف استثنا')
                        : (english ? 'Mark day exception' : 'ثبت استثنای روز'),
                    onPressed: onToggleDayException,
                    icon: Icon(
                      day.hasDayException
                          ? Icons.event_busy_rounded
                          : Icons.event_available_outlined,
                      color: day.hasDayException ? red : muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: rate,
                  minHeight: 6,
                  backgroundColor: primary.withValues(alpha: 0.14),
                ),
              ),
              if (day.hasDayException || hasOverlap || hiddenBlockCount > 0) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (day.hasDayException)
                      _StatusChip(
                        icon: Icons.event_busy_rounded,
                        label: (day.dayExceptionReason ?? '').trim().isEmpty
                            ? (english ? 'Day exception' : 'استثنای روز')
                            : day.dayExceptionReason!.trim(),
                        color: red,
                      ),
                    if (hasOverlap)
                      _StatusChip(
                        icon: Icons.warning_amber_rounded,
                        label: english
                            ? 'Overlapping blocks'
                            : 'تداخل زمانی در یکی از ستون‌ها',
                        color: amber,
                      ),
                    if (hiddenBlockCount > 0)
                      _StatusChip(
                        icon: Icons.visibility_off_outlined,
                        label: english
                            ? '$hiddenBlockCount block(s) in hidden column(s)'
                            : '${faDigits(hiddenBlockCount)} برنامه در ستون‌های مخفی',
                        color: muted,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Full-day / Routine / Homework / Exam quick strip
        if (allDayColumns.isNotEmpty) ...[
          Text(
            english ? 'All-day & column tasks' : 'برنامه‌های ثابت و روزانه',
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final col in allDayColumns)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: _WeeklyColumnSection(
                      day: day,
                      column: col,
                      blocks: blocksForCellColumn(allDayBlocks, col),
                      english: english,
                      showAddButton: col.id != '__orphan__',
                      onAdd: () => onAddBlockForCell(
                        columnId: col.id == '__orphan__' ? null : col.id,
                        fullDay: col.type != ScheduleColumnType.timeSlot,
                      ),
                      onOpenBlock: onOpenBlock,
                      onToggleBlockCompletion: onToggleBlockCompletion,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Dynamic Hourly Intervals × Dynamic Columns Matrix Table
        Row(
          children: [
            Icon(Icons.table_chart_rounded, size: 16, color: primary),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                english
                    ? 'Dynamic schedule matrix'
                    : 'جدول ماتریسی بازه‌ها و ستون‌ها',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (isCustomIntervals)
              TextButton(
                key: const Key('daily-reset-intervals-btn'),
                onPressed: onResetIntervals,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(english ? 'Reset rows' : 'پیش‌فرض بازه‌ها'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (columns.isEmpty) ...[
          _EmptyMatrixState(
            english: english,
            icon: Icons.view_column_outlined,
            message: english
                ? 'All columns are hidden or removed.'
                : 'ستونی برای نمایش در جدول وجود ندارد.',
            primaryActionLabel: english ? 'Add column' : 'افزودن ستون',
            onPrimaryAction: onAddColumn,
            secondaryActionLabel: english
                ? 'Restore defaults'
                : 'بازگردانی پیش‌فرض',
            onSecondaryAction: onRestoreDefaultColumns,
          ),
          if (orphanTimed.isNotEmpty) ...[
            const SizedBox(height: 10),
            _WeeklyColumnSection(
              day: day,
              column: orphanColumn,
              blocks: orphanTimed,
              english: english,
              showAddButton: false,
              onAdd: () => onAddBlockForCell(),
              onOpenBlock: onOpenBlock,
              onToggleBlockCompletion: onToggleBlockCompletion,
            ),
          ],
        ] else if (timeIntervals.isEmpty) ...[
          _EmptyMatrixState(
            english: english,
            icon: Icons.schedule_outlined,
            message: english
                ? 'No hourly intervals configured.'
                : 'بازه ساعتی برای جدول تعریف نشده است.',
            primaryActionLabel: english ? 'Add interval' : 'افزودن بازه ساعتی',
            onPrimaryAction: onAddInterval,
            secondaryActionLabel: english
                ? 'Restore defaults'
                : 'بازگردانی پیش‌فرض',
            onSecondaryAction: onResetIntervals,
          ),
          if (unmatchedTimed.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final col in matrixColumns)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: _WeeklyColumnSection(
                        day: day,
                        column: col,
                        blocks: blocksForCellColumn(unmatchedTimed, col),
                        english: english,
                        showAddButton: col.id != '__orphan__',
                        onAdd: () => onAddBlockForCell(
                          columnId: col.id == '__orphan__' ? null : col.id,
                        ),
                        onOpenBlock: onOpenBlock,
                        onToggleBlockCompletion: onToggleBlockCompletion,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ] else
          SingleChildScrollView(
            key: const Key('konkoor-matrix-scroll'),
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row with Flow/AI artwork per column
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PlannerArtBackdrop(
                      scene: activeScene,
                      accent: primary,
                      borderRadius: BorderRadius.circular(12),
                      imageOpacity: 0.20,
                      cacheWidth: 180,
                      constraints: const BoxConstraints(
                        minWidth: 96,
                        maxWidth: 96,
                        minHeight: 54,
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.access_time_rounded,
                            size: 16,
                            color: primary,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            english ? 'Interval' : 'بازه ساعت',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    for (var i = 0; i < matrixColumns.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      _MatrixColumnHeader(
                        column: matrixColumns[i],
                        blockCount: blocksForCellColumn(
                          day.schedule.blocks,
                          matrixColumns[i],
                        ).length,
                        english: english,
                        showMenu: matrixColumns[i].id != '__orphan__',
                        canMovePrev:
                            matrixColumns[i].id != '__orphan__' && i > 0,
                        canMoveNext:
                            matrixColumns[i].id != '__orphan__' &&
                            i < columns.length - 1,
                        onEdit: () => onEditColumn(matrixColumns[i]),
                        onMovePrev:
                            matrixColumns[i].id != '__orphan__' && i > 0
                            ? () => onMoveColumn(matrixColumns[i], -1)
                            : null,
                        onMoveNext:
                            matrixColumns[i].id != '__orphan__' &&
                                i < columns.length - 1
                            ? () => onMoveColumn(matrixColumns[i], 1)
                            : null,
                        onHide: () =>
                            onToggleColumnVisibility(matrixColumns[i]),
                        onRemove: () => onRemoveColumn(matrixColumns[i]),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                // Time interval rows
                for (final range in timeIntervals) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _MatrixIntervalHeader(
                        range: range,
                        english: english,
                        onRemove: () => onRemoveInterval(range),
                      ),
                      const SizedBox(width: 6),
                      for (var i = 0; i < matrixColumns.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        _MatrixDataCell(
                          day: day,
                          column: matrixColumns[i],
                          range: range,
                          blocks: blocksForCellColumn(timedBlocks, matrixColumns[i])
                              .where(range.containsBlock)
                              .toList(),
                          english: english,
                          allowAdd: matrixColumns[i].id != '__orphan__',
                          onOpenBlock: onOpenBlock,
                          onToggleComplete: onToggleBlockCompletion,
                          onAdd: () => onAddBlockForCell(
                            columnId: matrixColumns[i].id == '__orphan__'
                                ? null
                                : matrixColumns[i].id,
                            interval: range,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                if (unmatchedTimed.isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 96,
                        constraints: const BoxConstraints(minHeight: 58),
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: amber.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: amber.withValues(alpha: 0.36),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.more_time_rounded, size: 15, color: amber),
                            const SizedBox(height: 2),
                            Text(
                              english ? 'Other' : 'سایر ساعت',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: amber,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      for (var i = 0; i < matrixColumns.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        _MatrixDataCell(
                          day: day,
                          column: matrixColumns[i],
                          range: null,
                          blocks: blocksForCellColumn(
                            unmatchedTimed,
                            matrixColumns[i],
                          ),
                          english: english,
                          allowAdd: matrixColumns[i].id != '__orphan__',
                          onOpenBlock: onOpenBlock,
                          onToggleComplete: onToggleBlockCompletion,
                          onAdd: () => onAddBlockForCell(
                            columnId: matrixColumns[i].id == '__orphan__'
                                ? null
                                : matrixColumns[i].id,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _MatrixColumnHeader extends StatelessWidget {
  const _MatrixColumnHeader({
    required this.column,
    required this.blockCount,
    required this.english,
    required this.canMovePrev,
    required this.canMoveNext,
    required this.onEdit,
    required this.onRemove,
    required this.onHide,
    this.showMenu = true,
    this.onMovePrev,
    this.onMoveNext,
  });

  final ScheduleColumn column;
  final int blockCount;
  final bool english;
  final bool canMovePrev;
  final bool canMoveNext;
  final bool showMenu;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final VoidCallback onHide;
  final VoidCallback? onMovePrev;
  final VoidCallback? onMoveNext;

  @override
  Widget build(BuildContext context) {
    final accent = columnAccentColor(column);
    final scene = sceneForColumn(column);
    final title = displayColumnTitle(column, english: english);

    return PlannerArtBackdrop(
      key: Key('matrix-col-header-${column.id}'),
      scene: scene,
      accent: accent,
      borderRadius: BorderRadius.circular(12),
      imageOpacity: 0.34,
      cacheWidth: 260,
      constraints: const BoxConstraints(
        minWidth: 146,
        maxWidth: 146,
        minHeight: 54,
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 2, 6),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.24),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(iconForColumn(column), size: 14, color: accent),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  english
                      ? '$blockCount item(s)'
                      : '${faDigits(blockCount)} مورد',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: AppColors.mutedOf(context),
                  ),
                ),
              ],
            ),
          ),
          if (showMenu)
            _ColumnPopupMenu(
              menuKey: Key('matrix-col-menu-${column.id}'),
              column: column,
              english: english,
              canMovePrev: canMovePrev,
              canMoveNext: canMoveNext,
              onEdit: onEdit,
              onRemove: onRemove,
              onMovePrev: onMovePrev,
              onMoveNext: onMoveNext,
              onHide: onHide,
            ),
        ],
      ),
    );
  }
}

class _MatrixIntervalHeader extends StatelessWidget {
  const _MatrixIntervalHeader({
    required this.range,
    required this.english,
    required this.onRemove,
  });

  final TimeSlotRange range;
  final bool english;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.mutedOf(context);
    final primary = Theme.of(context).colorScheme.primary;

    return Container(
      key: Key('matrix-interval-${range.id}'),
      width: 96,
      constraints: const BoxConstraints(minHeight: 62),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: primary.withValues(alpha: 0.24)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            english ? range.startTime : faDigits(range.startTime),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
          ),
          Text(
            english ? range.endTime : faDigits(range.endTime),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
          const SizedBox(height: 2),
          InkWell(
            key: Key('matrix-remove-interval-${range.id}'),
            onTap: onRemove,
            borderRadius: BorderRadius.circular(99),
            child: Tooltip(
              message: english ? 'Remove interval' : 'حذف بازه',
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(
                  Icons.remove_circle_outline_rounded,
                  size: 14,
                  color: muted,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MatrixDataCell extends StatelessWidget {
  const _MatrixDataCell({
    required this.day,
    required this.column,
    required this.range,
    required this.blocks,
    required this.english,
    required this.onOpenBlock,
    required this.onToggleComplete,
    required this.onAdd,
    this.allowAdd = true,
  });

  final PlannerDayViewModel day;
  final ScheduleColumn column;
  final TimeSlotRange? range;
  final List<StudyBlock> blocks;
  final bool english;
  final bool allowAdd;
  final ValueChanged<StudyBlock> onOpenBlock;
  final ValueChanged<StudyBlock> onToggleComplete;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final accent = columnAccentColor(column);
    final scene = sceneForColumn(column);

    return PlannerArtBackdrop(
      scene: scene,
      accent: accent,
      borderRadius: BorderRadius.circular(11),
      imageOpacity: blocks.isEmpty ? 0.12 : 0.22,
      cacheWidth: 220,
      constraints: const BoxConstraints(
        minWidth: 146,
        maxWidth: 146,
        minHeight: 62,
      ),
      padding: const EdgeInsets.all(6),
      child: blocks.isEmpty
          ? allowAdd
                ? InkWell(
                    key: range == null
                        ? null
                        : Key('matrix-add-${range!.id}-${column.id}'),
                    onTap: onAdd,
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: Center(
                        child: Icon(
                          Icons.add_rounded,
                          size: 18,
                          color: accent.withValues(alpha: 0.55),
                        ),
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity, height: 48)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < blocks.length; i++) ...[
                  if (i > 0) const SizedBox(height: 4),
                  _StudyBlockTile(
                    dateIso: day.dateIso,
                    block: blocks[i],
                    isException: day.isBlockException(blocks[i].id),
                    english: english,
                    compact: true,
                    onTap: () => onOpenBlock(blocks[i]),
                    onToggleComplete: () => onToggleComplete(blocks[i]),
                  ),
                ],
                if (allowAdd) ...[
                  const SizedBox(height: 4),
                  InkWell(
                    key: range == null
                        ? null
                        : Key('matrix-add-${range!.id}-${column.id}'),
                    onTap: onAdd,
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Icon(
                        Icons.add_rounded,
                        size: 14,
                        color: accent.withValues(alpha: 0.72),
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _StudyBlockTile extends StatelessWidget {
  const _StudyBlockTile({
    required this.dateIso,
    required this.block,
    required this.isException,
    required this.english,
    required this.onTap,
    required this.onToggleComplete,
    this.compact = false,
  });

  final String dateIso;
  final StudyBlock block;
  final bool isException;
  final bool english;
  final VoidCallback onTap;
  final VoidCallback onToggleComplete;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final red = AppColors.redOf(context);
    final muted = AppColors.mutedOf(context);
    final baseColor = resolveColorByHex(block.colorHex);
    final accent = isException ? red : baseColor;
    final icon = resolveIconByKey(block.iconKey);
    final isFullDay = block.startMinutes == 0 && block.endMinutes >= 1440;

    return InkWell(
      key: Key('study-block-$dateIso-${block.id}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8,
          vertical: compact ? 5 : 7,
        ),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(
            alpha: block.isCompleted ? 0.56 : 0.78,
          ),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: accent.withValues(alpha: isException ? 0.55 : 0.36),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                InkWell(
                  key: Key('toggle-complete-$dateIso-${block.id}'),
                  onTap: onToggleComplete,
                  borderRadius: BorderRadius.circular(99),
                  child: Icon(
                    block.isCompleted
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 15,
                    color: block.isCompleted
                        ? const Color(0xFF10B981)
                        : muted,
                  ),
                ),
                const SizedBox(width: 4),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.20),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Icon(icon, size: 11, color: accent),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    block.subjectTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      decoration: isException || block.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                      color: isException || block.isCompleted ? muted : null,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              isException
                  ? (english ? 'Exception' : 'استثنا')
                  : isFullDay
                  ? (english ? 'All day' : 'تمام روز')
                  : (english
                        ? '${block.startTime}–${block.endTime}'
                        : '${faDigits(block.startTime)}–${faDigits(block.endTime)}'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: isException ? red : muted,
              ),
            ),
            if (block.customTags.isNotEmpty) ...[
              const SizedBox(height: 3),
              Wrap(
                spacing: 3,
                runSpacing: 2,
                children: [
                  for (final tag in block.customTags.take(2))
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '#$tag',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: color.withValues(alpha: 0.32)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    ),
  );
}

class _EmptyMatrixState extends StatelessWidget {
  const _EmptyMatrixState({
    required this.english,
    required this.icon,
    required this.message,
    required this.primaryActionLabel,
    required this.onPrimaryAction,
    required this.secondaryActionLabel,
    required this.onSecondaryAction,
  });

  final bool english;
  final IconData icon;
  final String message;
  final String primaryActionLabel;
  final VoidCallback onPrimaryAction;
  final String secondaryActionLabel;
  final VoidCallback onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.mutedOf(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: muted),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: onPrimaryAction,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: Text(primaryActionLabel),
              ),
              OutlinedButton.icon(
                onPressed: onSecondaryAction,
                icon: const Icon(Icons.restore_rounded, size: 16),
                label: Text(secondaryActionLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _shortJalali(Jalali j, {required bool english}) {
  final day = english ? '${j.day}' : faDigits(j.day);
  final month = j.formatter.mN;
  return '$day $month';
}
