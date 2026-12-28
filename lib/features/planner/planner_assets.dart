// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../core/theme/app_scenes.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../data/konkoor_db/konkoor_db.dart';

/// View mode for [WeeklyMapPage] and `KonkoorScheduleTable`.
enum PlannerViewMode { weekly, daily }

/// Resolves the Google Flow theme artwork [AppScene] assigned to a table column.
AppScene sceneForColumn(ScheduleColumn column) => switch (column.type) {
  ScheduleColumnType.timeSlot => AppScene.anime,
  ScheduleColumnType.homework => AppScene.ocean,
  ScheduleColumnType.routine => AppScene.lantern,
  ScheduleColumnType.exam => AppScene.nowruz,
  ScheduleColumnType.custom => _customSceneForId(column.id),
};

AppScene _customSceneForId(String id) {
  const customPool = <AppScene>[
    AppScene.cosmic,
    AppScene.kawaii,
    AppScene.halloween,
    AppScene.ocean,
    AppScene.lantern,
    AppScene.anime,
    AppScene.nowruz,
  ];
  var hash = 0;
  for (final code in id.codeUnits) {
    hash = (hash * 31 + code) & 0x7FFFFFFF;
  }
  return customPool[hash % customPool.length];
}

/// Resolves the Flow/AI artwork [AppScene] assigned to a weekday header cell.
AppScene sceneForWeekday(
  int dayIndex, {
  required bool isToday,
  required AppScene activeScene,
}) {
  if (dayIndex == 6) return AppScene.nowruz; // Friday exam & analysis day
  if (isToday) return activeScene;
  const weekdayPool = <AppScene>[
    AppScene.cosmic,
    AppScene.ocean,
    AppScene.anime,
    AppScene.lantern,
    AppScene.kawaii,
    AppScene.halloween,
    AppScene.nowruz,
  ];
  return weekdayPool[dayIndex.clamp(0, 6)];
}

/// Resolves the Flutter [IconData] symbol representing a dynamic column.
IconData iconForColumn(ScheduleColumn column) => switch (column.type) {
  ScheduleColumnType.timeSlot => Icons.schedule_rounded,
  ScheduleColumnType.homework => Icons.home_work_rounded,
  ScheduleColumnType.routine => Icons.repeat_rounded,
  ScheduleColumnType.exam => Icons.assignment_turned_in_rounded,
  ScheduleColumnType.custom => Icons.view_column_rounded,
};

/// Resolves the localized label for a [ScheduleColumnType].
String columnTypeLabel(ScheduleColumnType type, {required bool english}) =>
    switch (type) {
      ScheduleColumnType.timeSlot => english ? 'Time slot' : 'بازه ساعتی',
      ScheduleColumnType.homework => english ? 'Homework' : 'مشق شب',
      ScheduleColumnType.routine => english ? 'Routine' : 'روال روزانه',
      ScheduleColumnType.exam => english ? 'Exam & review' : 'آزمون و تحلیل',
      ScheduleColumnType.custom => english ? 'Custom' : 'سفارشی',
    };

/// Displays a localized title for built-in default columns while preserving
/// user-edited custom titles verbatim.
String displayColumnTitle(ScheduleColumn column, {required bool english}) {
  if (!english) return column.title;
  return switch (column.id) {
    kColumnTimeSlotId when column.title == 'بازه ساعتی' => 'Time slots',
    kColumnHomeworkId when column.title == 'مشق شب' => 'Homework',
    kColumnRoutineId when column.title == 'روال روزانه' => 'Daily routine',
    kColumnExamId when column.title == 'آزمون و تحلیل' => 'Exam & review',
    _ => column.title,
  };
}

/// Formats a [TimeSlotRange] in Persian or English digits.
String formatTimeRangeLabel(
  TimeSlotRange range, {
  required bool english,
  bool compact = false,
}) {
  if (english) {
    return compact
        ? '${range.startTime}-${range.endTime}'
        : '${range.startTime} – ${range.endTime}';
  }
  return compact
      ? '${faDigits(range.startTime)}-${faDigits(range.endTime)}'
      : '${faDigits(range.startTime)} تا ${faDigits(range.endTime)}';
}

/// Formats a duration in minutes concisely in Persian or English.
String formatMinutesSummary(int minutes, {required bool english}) {
  final safe = minutes < 0 ? 0 : minutes;
  final hours = safe ~/ 60;
  final rem = safe % 60;
  if (english) {
    if (hours == 0) return '${rem}m';
    if (rem == 0) return '${hours}h';
    return '${hours}h ${rem}m';
  }
  if (hours == 0) return '${faDigits(rem)} د';
  if (rem == 0) return '${faDigits(hours)} س';
  return '${faDigits(hours)} س ${faDigits(rem)} د';
}

/// Resolves a column accent color with safe fallback.
Color columnAccentColor(ScheduleColumn column) =>
    resolveColorByHex(column.colorHex, fallback: const Color(0xFF6366F1));

/// Reusable clipped Google Flow/AI artwork background with a contrast scrim so
/// icons and typography stay legible in both light and dark modes.
class PlannerArtBackdrop extends StatelessWidget {
  const PlannerArtBackdrop({
    required this.scene,
    required this.accent,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.borderColor,
    this.borderWidth = 1,
    this.imageOpacity = 0.24,
    this.cacheWidth = 320,
    this.padding = EdgeInsets.zero,
    this.constraints,
    this.gradientBegin = AlignmentDirectional.topStart,
    this.gradientEnd = AlignmentDirectional.bottomEnd,
    this.hero = false,
    super.key,
  });

  final AppScene scene;
  final Color accent;
  final Widget child;
  final BorderRadius borderRadius;
  final Color? borderColor;
  final double borderWidth;
  final double imageOpacity;
  final int cacheWidth;
  final EdgeInsetsGeometry padding;
  final BoxConstraints? constraints;
  final AlignmentGeometry gradientBegin;
  final AlignmentGeometry gradientEnd;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final surface = dark
        ? scene.background(true)
        : theme.colorScheme.surface.withValues(alpha: 0.96);
    final effectiveOpacity = dark
        ? (imageOpacity * 2.0).clamp(0.0, 0.90)
        : (imageOpacity * 1.55).clamp(0.0, 0.72);
    final scrimStart = hero
        ? (dark
              ? surface.withValues(alpha: 0.52)
              : surface.withValues(alpha: 0.62))
        : surface.withValues(alpha: dark ? 0.58 : 0.68);
    final scrimEnd = hero
        ? (dark
              ? Color.alphaBlend(
                  accent.withValues(alpha: 0.30),
                  surface,
                ).withValues(alpha: 0.44)
              : Color.alphaBlend(
                  accent.withValues(alpha: 0.16),
                  surface,
                ).withValues(alpha: 0.56))
        : Color.alphaBlend(
            accent.withValues(alpha: dark ? 0.24 : 0.12),
            surface,
          ).withValues(alpha: dark ? 0.64 : 0.74);

    return Container(
      constraints: constraints,
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ?? accent.withValues(alpha: dark ? 0.34 : 0.26),
          width: borderWidth,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.all(
          Radius.circular((borderRadius.topLeft.x - borderWidth).clamp(0, 99)),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ColoredBox(color: surface),
                        Opacity(
                          opacity: effectiveOpacity,
                          child: Image.asset(
                            scene.assetPath(dark),
                            fit: BoxFit.cover,
                            alignment: Alignment.center,
                            gaplessPlayback: true,
                            cacheWidth: cacheWidth,
                            filterQuality: FilterQuality.medium,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: gradientBegin,
                              end: gradientEnd,
                              colors: [scrimStart, scrimEnd],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}
