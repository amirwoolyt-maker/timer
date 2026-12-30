// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart';

import '../../core/notifications/reminder_schedule_calculator.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/konkoor_db/konkoor_db.dart';
import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import 'konkoor_schedule_table.dart';
import 'planner_assets.dart';
import 'planner_sheets.dart';
import 'schedule_automation_sheets.dart';

const List<String> kWeeklyDayNamesFa = [
  'شنبه',
  'یکشنبه',
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنج‌شنبه',
  'جمعه',
];

const List<String> kWeeklyDayNamesEn = [
  'Saturday',
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
];

const List<(String start, String end)> kDefaultTimeBlocks = [
  ('08:00', '10:00'),
  ('10:00', '12:00'),
  ('12:00', '14:00'),
  ('14:00', '16:00'),
  ('16:00', '18:00'),
  ('18:00', '20:00'),
  ('20:00', '22:00'),
];

/// Converts a [DateTime] weekday to Jalali week index: 0 = Saturday .. 6 = Friday.
int jalaliDayIndex(DateTime date) => (date.weekday + 1) % 7;

String weeklyDateIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _shortJalaliDate(Jalali j, {bool english = false}) {
  final day = english ? '${j.day}' : faDigits(j.day);
  final month = j.formatter.mN;
  return '$day $month';
}

class WeeklySlot {
  const WeeklySlot({
    required this.id,
    required this.dayIndex,
    required this.slotType,
    required this.startTime,
    required this.endTime,
    required this.title,
    this.subtitle = '',
    this.icon = 'study',
    this.color = '#6366F1',
    this.repeatWeekly = true,
  });

  final String id;
  final int dayIndex; // 0..6 (Sat..Fri)
  final String slotType; // 'timed' | 'routine' | 'fullDay'
  final String startTime;
  final String endTime;
  final String title;
  final String subtitle;
  final String icon;
  final String color;
  final bool repeatWeekly;

  WeeklySlot copyWith({
    String? id,
    int? dayIndex,
    String? slotType,
    String? startTime,
    String? endTime,
    String? title,
    String? subtitle,
    String? icon,
    String? color,
    bool? repeatWeekly,
  }) {
    return WeeklySlot(
      id: id ?? this.id,
      dayIndex: dayIndex ?? this.dayIndex,
      slotType: slotType ?? this.slotType,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      icon: icon ?? this.icon,
      color: color ?? this.color,
      repeatWeekly: repeatWeekly ?? this.repeatWeekly,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'dayIndex': dayIndex,
    'slotType': slotType,
    'startTime': startTime,
    'endTime': endTime,
    'title': title,
    'subtitle': subtitle,
    'icon': icon,
    'color': color,
    'repeatWeekly': repeatWeekly,
  };

  factory WeeklySlot.fromJson(Map<String, dynamic> json) => WeeklySlot(
    id: '${json['id'] ?? ''}',
    dayIndex: ((json['dayIndex'] as num?)?.toInt() ?? 0).clamp(0, 6),
    slotType: '${json['slotType'] ?? 'timed'}',
    startTime: '${json['startTime'] ?? '08:00'}',
    endTime: '${json['endTime'] ?? '10:00'}',
    title: '${json['title'] ?? ''}',
    subtitle: '${json['subtitle'] ?? ''}',
    icon: '${json['icon'] ?? 'study'}',
    color: '${json['color'] ?? '#6366F1'}',
    repeatWeekly: json['repeatWeekly'] != false,
  );
}

class WeeklyException {
  const WeeklyException({
    required this.id,
    required this.date,
    this.slotId,
    this.reason = '',
  });

  final String id;
  final String date; // yyyy-MM-dd
  final String? slotId; // null = entire day exception
  final String reason;

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date,
    if (slotId != null && slotId!.isNotEmpty) 'slotId': slotId,
    'reason': reason,
  };

  factory WeeklyException.fromJson(Map<String, dynamic> json) =>
      WeeklyException(
        id: '${json['id'] ?? ''}',
        date: '${json['date'] ?? ''}',
        slotId: (json['slotId'] as String?)?.trim().isEmpty == true
            ? null
            : json['slotId'] as String?,
        reason: '${json['reason'] ?? ''}',
      );
}

List<WeeklySlot> parseWeeklySlots(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == 'weekly.slots' && pref.value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(pref.value);
        if (decoded is! List) return const [];
        return decoded
            .whereType<Map>()
            .map((e) => WeeklySlot.fromJson(Map<String, dynamic>.from(e)))
            .where((s) => s.title.trim().isNotEmpty)
            .toList();
      } catch (_) {
        return const [];
      }
    }
  }
  return const [];
}

List<WeeklyException> parseWeeklyExceptions(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == 'weekly.exceptions' && pref.value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(pref.value);
        if (decoded is! List) return const [];
        return decoded
            .whereType<Map>()
            .map((e) => WeeklyException.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.date.isNotEmpty)
            .toList();
      } catch (_) {
        return const [];
      }
    }
  }
  return const [];
}

Future<void> saveWeeklySlots(WidgetRef ref, List<WeeklySlot> slots) async {
  await ref
      .read(databaseProvider)
      .savePreference(
        'weekly.slots',
        jsonEncode(slots.map((s) => s.toJson()).toList()),
      );
}

Future<void> saveWeeklyExceptions(
  WidgetRef ref,
  List<WeeklyException> exceptions,
) async {
  await ref
      .read(databaseProvider)
      .savePreference(
        'weekly.exceptions',
        jsonEncode(exceptions.map((e) => e.toJson()).toList()),
      );
}

class WeeklyMapPage extends ConsumerStatefulWidget {
  const WeeklyMapPage({super.key});

  @override
  ConsumerState<WeeklyMapPage> createState() => _WeeklyMapPageState();
}

class _WeeklyMapPageState extends ConsumerState<WeeklyMapPage> {
  static const Uuid _uuid = Uuid();

  PlannerViewMode _viewMode = PlannerViewMode.weekly;
  late DateTime _selectedDate = DailySchedule.normalizeDate(DateTime.now());
  bool _migratingLegacy = false;
  bool _legacyMigrationAttempted = false;

  // Fallback in-memory dynamic table customization used only when Hive fails
  // to open (e.g., headless widget tests without path_provider override).
  List<ScheduleColumn>? _fallbackColumns;
  List<TimeSlotRange>? _fallbackIntervals;

  DateTime _normalizedToday() => DailySchedule.normalizeDate(DateTime.now());

  DateTime _weekStartFor(DateTime date) {
    final normalized = DailySchedule.normalizeDate(date);
    final idx = jalaliDayIndex(normalized);
    return DateTime(normalized.year, normalized.month, normalized.day - idx);
  }

  List<DateTime> _weekDaysFor(DateTime weekStart) => List<DateTime>.generate(
    7,
    (i) => DateTime(weekStart.year, weekStart.month, weekStart.day + i),
  );

  void _shiftWeek(int deltaWeeks) {
    setState(() {
      _selectedDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day + deltaWeeks * 7,
      );
    });
  }

  void _shiftDay(int deltaDays) {
    setState(() {
      _selectedDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day + deltaDays,
      );
    });
  }

  void _goToToday() {
    setState(() {
      _selectedDate = _normalizedToday();
    });
  }

  Future<void> _maybeMigrateLegacyDrift({
    required KonkoorPlannerRepository repo,
    required List<AppPreference> prefs,
    required List<DateTime> weekDays,
  }) async {
    final driftMigrated = prefs.any(
      (p) => p.key == 'weekly.migratedToHive' && p.value == 'true',
    );
    if (_migratingLegacy ||
        _legacyMigrationAttempted ||
        repo.isLegacyDriftMigrated ||
        driftMigrated) {
      return;
    }
    _legacyMigrationAttempted = true;
    if (repo.getAllSchedules().isNotEmpty) {
      unawaited(repo.markLegacyDriftMigrated());
      unawaited(_markDriftMigrationDone());
      return;
    }
    final legacySlots = parseWeeklySlots(prefs);
    final legacyExceptions = parseWeeklyExceptions(prefs);
    _migratingLegacy = true;
    try {
      if (legacySlots.isNotEmpty || legacyExceptions.isNotEmpty) {
        final byDayIndex = <int, List<StudyBlock>>{};
        final repeatByDayIndex = <int, bool>{};
        for (final slot in legacySlots) {
          final block = StudyBlock.fromWeeklySlot(slot);
          (byDayIndex[slot.dayIndex] ??= <StudyBlock>[]).add(block);
          if (slot.repeatWeekly) {
            repeatByDayIndex[slot.dayIndex] = true;
          }
        }
        final wholeDayExceptions = <String, String>{};
        for (final ex in legacyExceptions) {
          if (ex.slotId == null || ex.slotId!.trim().isEmpty) {
            wholeDayExceptions[ex.date] = ex.reason;
          } else {
            final parsed = DailySchedule.parseDateIso(ex.date);
            if (parsed != null) {
              await repo.setBlockException(
                ex.date,
                ex.slotId!,
                reason: ex.reason,
              );
            }
          }
        }

        final affectedDates = <String>{
          ...wholeDayExceptions.keys.where(
            (iso) => DailySchedule.parseDateIso(iso) != null,
          ),
        };
        for (var i = 0; i < 7; i++) {
          final iso = DailySchedule.formatDateIso(weekDays[i]);
          if (byDayIndex.containsKey(i) ||
              wholeDayExceptions.containsKey(iso)) {
            affectedDates.add(iso);
          }
        }

        for (final iso in affectedDates) {
          final date = DailySchedule.parseDateIso(iso);
          if (date == null) continue;
          final dayIdx = jalaliDayIndex(date);
          final blocks = byDayIndex[dayIdx] ?? const <StudyBlock>[];
          final holidayReason = wholeDayExceptions[iso];
          await repo.upsertSchedule(
            DailySchedule(
              id: iso,
              date: date,
              dynamicColumns: repo.getEffectiveDefaultColumns(),
              blocks: blocks,
              isHoliday: holidayReason != null,
              exceptionReason: holidayReason ?? '',
              repeatWeekly: repeatByDayIndex[dayIdx] ?? false,
            ),
          );
        }
      }
      await repo.markLegacyDriftMigrated();
      await _markDriftMigrationDone();
    } finally {
      _migratingLegacy = false;
    }
  }

  Future<void> _markDriftMigrationDone() async {
    try {
      await ref
          .read(databaseProvider)
          .savePreference('weekly.migratedToHive', 'true');
    } catch (_) {
      // Best-effort when Drift is unavailable.
    }
  }

  List<PlannerDayViewModel> _buildHiveDays({
    required List<DateTime> weekDays,
    required List<DailySchedule> weekSchedules,
    required List<DailySchedule> allSchedules,
    required List<ScheduleColumn> defaultColumns,
    required Map<String, Map<String, String>> allBlockExceptions,
  }) {
    final todayIso = DailySchedule.formatDateIso(_normalizedToday());
    final byId = <String, DailySchedule>{
      for (final schedule in weekSchedules) schedule.id: schedule,
    };

    return List<PlannerDayViewModel>.generate(7, (dayIdx) {
      final date = weekDays[dayIdx];
      final iso = DailySchedule.formatDateIso(date);
      final persisted = byId[iso];
      if (persisted != null) {
        return PlannerDayViewModel(
          dayIndex: dayIdx,
          date: date,
          dateIso: iso,
          isToday: iso == todayIso,
          schedule: persisted,
          isPersisted: true,
          isInheritedRecurring: false,
          isRepeatWeekly: persisted.repeatWeekly,
          dayExceptionReason: persisted.isHoliday
              ? persisted.exceptionReason
              : null,
          blockExceptions:
              allBlockExceptions[iso] ?? const <String, String>{},
        );
      }

      // Resolve recurring weekly template from other dates on the same weekday.
      final template = _findRecurringTemplate(allSchedules, date, dayIdx);
      if (template != null) {
        final projectedBlocks = template.blocks
            .map((b) => b.copyWith(isCompleted: false))
            .toList();
        final projected = DailySchedule(
          id: iso,
          date: date,
          dynamicColumns: defaultColumns,
          blocks: projectedBlocks,
          repeatWeekly: true,
        );
        return PlannerDayViewModel(
          dayIndex: dayIdx,
          date: date,
          dateIso: iso,
          isToday: iso == todayIso,
          schedule: projected,
          isPersisted: false,
          isInheritedRecurring: true,
          isRepeatWeekly: true,
          dayExceptionReason: null,
          blockExceptions:
              allBlockExceptions[iso] ?? const <String, String>{},
        );
      }

      return PlannerDayViewModel(
        dayIndex: dayIdx,
        date: date,
        dateIso: iso,
        isToday: iso == todayIso,
        schedule: DailySchedule(
          id: iso,
          date: date,
          dynamicColumns: defaultColumns,
        ),
        isPersisted: false,
        isInheritedRecurring: false,
        isRepeatWeekly: false,
        dayExceptionReason: null,
        blockExceptions: allBlockExceptions[iso] ?? const <String, String>{},
      );
    });
  }

  DailySchedule? _findRecurringTemplate(
    List<DailySchedule> allSchedules,
    DateTime targetDate,
    int dayIdx,
  ) => findRecurringScheduleTemplate(allSchedules, targetDate, dayIdx);

  List<PlannerDayViewModel> _buildDriftFallbackDays({
    required List<DateTime> weekDays,
    required List<WeeklySlot> slots,
    required List<WeeklyException> exceptions,
  }) {
    final todayIso = DailySchedule.formatDateIso(_normalizedToday());
    final columns = _fallbackColumns ?? DailySchedule.defaultKonkoorColumns;

    return List<PlannerDayViewModel>.generate(7, (dayIdx) {
      final date = weekDays[dayIdx];
      final iso = DailySchedule.formatDateIso(date);
      final daySlots = slots.where((s) => s.dayIndex == dayIdx).toList()
        ..sort((a, b) => a.startTime.compareTo(b.startTime));
      final blocks = daySlots
          .map((s) => StudyBlock.fromWeeklySlot(s))
          .toList();
      final dayEx = exceptions
          .where((e) => e.date == iso && e.slotId == null)
          .firstOrNull;
      final blockEx = <String, String>{
        for (final ex in exceptions)
          if (ex.date == iso && ex.slotId != null && ex.slotId!.isNotEmpty)
            ex.slotId!: ex.reason,
      };
      return PlannerDayViewModel(
        dayIndex: dayIdx,
        date: date,
        dateIso: iso,
        isToday: iso == todayIso,
        schedule: DailySchedule(
          id: iso,
          date: date,
          dynamicColumns: columns,
          blocks: blocks,
          isHoliday: dayEx != null,
          exceptionReason: dayEx?.reason ?? '',
          repeatWeekly: daySlots.any((s) => s.repeatWeekly),
        ),
        isPersisted: false,
        isInheritedRecurring: false,
        isRepeatWeekly: daySlots.any((s) => s.repeatWeekly),
        dayExceptionReason: dayEx?.reason,
        blockExceptions: blockEx,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final activeScene = ref.watch(appSceneProvider);
    final prefsAsync = ref.watch(preferencesProvider);
    final prefs = prefsAsync.asData?.value ?? const <AppPreference>[];
    final legacySlots = parseWeeklySlots(prefs);
    final legacyExceptions = parseWeeklyExceptions(prefs);

    final today = _normalizedToday();
    final weekStart = _weekStartFor(_selectedDate);
    final currentWeekStart = _weekStartFor(today);
    final isCurrentWeek = weekStart == currentWeekStart;
    final selectedDayIdx = jalaliDayIndex(_selectedDate);
    final weekDays = _weekDaysFor(weekStart);

    final repoAsync = ref.watch(konkoorRepositoryProvider);
    final repo = repoAsync.asData?.value;
    final isHiveActive = repo != null;

    final driftMigrated = prefs.any(
      (p) => p.key == 'weekly.migratedToHive' && p.value == 'true',
    );
    if (repo != null &&
        prefsAsync.hasValue &&
        !_legacyMigrationAttempted &&
        !repo.isLegacyDriftMigrated &&
        !driftMigrated) {
      if (legacySlots.isNotEmpty || legacyExceptions.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          unawaited(
            _maybeMigrateLegacyDrift(
              repo: repo,
              prefs: prefs,
              weekDays: weekDays,
            ),
          );
        });
      } else {
        _legacyMigrationAttempted = true;
      }
    }

    final List<PlannerDayViewModel> days;
    final List<TimeSlotRange> timeIntervals;
    final bool isCustomIntervals;
    final List<ScheduleColumn> defaultColumns;

    if (isHiveActive) {
      final weekSchedules =
          ref.watch(weeklySchedulesProvider(weekStart)).asData?.value ??
          const <DailySchedule>[];
      final allSchedules =
          ref.watch(allSchedulesProvider).asData?.value ??
          const <DailySchedule>[];
      defaultColumns =
          ref.watch(plannerDefaultColumnsProvider).asData?.value ??
          repo.getEffectiveDefaultColumns();
      final blockExceptions =
          ref.watch(plannerBlockExceptionsProvider).asData?.value ??
          repo.getBlockExceptions();
      timeIntervals =
          ref.watch(plannerTimeIntervalsProvider).asData?.value ??
          repo.getEffectiveTimeIntervals();
      isCustomIntervals = repo.getCustomTimeIntervals() != null;

      days = _buildHiveDays(
        weekDays: weekDays,
        weekSchedules: weekSchedules,
        allSchedules: allSchedules,
        defaultColumns: defaultColumns,
        allBlockExceptions: blockExceptions,
      );
    } else {
      defaultColumns = _fallbackColumns ?? DailySchedule.defaultKonkoorColumns;
      timeIntervals = _fallbackIntervals ?? TimeSlotRange.defaults;
      isCustomIntervals = _fallbackIntervals != null;
      days = _buildDriftFallbackDays(
        weekDays: weekDays,
        slots: legacySlots,
        exceptions: legacyExceptions,
      );
    }

    final selectedDay = days[selectedDayIdx];
    final legendColumns = _viewMode == PlannerViewMode.daily
        ? selectedDay.schedule.sortedColumns
        : defaultColumns;

    final firstJ = Jalali.fromDateTime(weekDays.first);
    final lastJ = Jalali.fromDateTime(weekDays.last);

    final totalPlanned = days.fold<int>(
      0,
      (sum, d) => sum + d.schedule.totalPlannedMinutes,
    );
    final totalCompleted = days.fold<int>(
      0,
      (sum, d) => sum + d.schedule.totalCompletedMinutes,
    );
    final totalBlocks = days.fold<int>(
      0,
      (sum, d) => sum + d.schedule.blocks.length,
    );

    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.mutedOf(context);
    final isSelectedToday =
        DailySchedule.formatDateIso(_selectedDate) ==
        DailySchedule.formatDateIso(today);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 100),
      children: [
        // Hero header backed by active Flow/AI scene artwork
        PlannerArtBackdrop(
          key: const Key('weekly-map-hero'),
          scene: activeScene,
          accent: primary,
          borderRadius: BorderRadius.circular(20),
          imageOpacity: 0.30,
          cacheWidth: 640,
          hero: true,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _viewMode == PlannerViewMode.weekly
                          ? Icons.view_week_rounded
                          : Icons.view_day_rounded,
                      color: primary,
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english ? 'Weekly study map' : 'نقشه برنامه هفتگی',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _viewMode == PlannerViewMode.weekly
                              ? (english
                                    ? '${_shortJalaliDate(firstJ, english: true)} – ${_shortJalaliDate(lastJ, english: true)}'
                                    : '${_shortJalaliDate(firstJ)} تا ${_shortJalaliDate(lastJ)}')
                              : '${english ? kWeeklyDayNamesEn[selectedDayIdx] : kWeeklyDayNamesFa[selectedDayIdx]} · ${_shortJalaliDate(Jalali.fromDateTime(_selectedDate), english: english)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('planner-prev-btn'),
                    tooltip: _viewMode == PlannerViewMode.weekly
                        ? (english ? 'Previous week' : 'هفته قبل')
                        : (english ? 'Previous day' : 'روز قبل'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _viewMode == PlannerViewMode.weekly
                        ? _shiftWeek(-1)
                        : _shiftDay(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  IconButton(
                    key: const Key('planner-next-btn'),
                    tooltip: _viewMode == PlannerViewMode.weekly
                        ? (english ? 'Next week' : 'هفته بعد')
                        : (english ? 'Next day' : 'روز بعد'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _viewMode == PlannerViewMode.weekly
                        ? _shiftWeek(1)
                        : _shiftDay(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Daily / Weekly segmented view switch + Today pill
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SegmentedButton<PlannerViewMode>(
                    key: const Key('planner-view-mode'),
                    showSelectedIcon: false,
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                    ),
                    segments: [
                      ButtonSegment(
                        value: PlannerViewMode.weekly,
                        icon: const Icon(Icons.view_week_rounded, size: 16),
                        label: Text(
                          english ? 'Weekly' : 'هفتگی',
                          key: const Key('view-mode-weekly'),
                        ),
                      ),
                      ButtonSegment(
                        value: PlannerViewMode.daily,
                        icon: const Icon(Icons.table_chart_rounded, size: 16),
                        label: Text(
                          english ? 'Daily' : 'روزانه',
                          key: const Key('view-mode-daily'),
                        ),
                      ),
                    ],
                    selected: {_viewMode},
                    onSelectionChanged: (selection) => setState(() {
                      _viewMode = selection.first;
                    }),
                  ),
                  if ((_viewMode == PlannerViewMode.weekly && !isCurrentWeek) ||
                      (_viewMode == PlannerViewMode.daily && !isSelectedToday))
                    OutlinedButton.icon(
                      key: const Key('planner-today-btn'),
                      onPressed: _goToToday,
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.today_rounded, size: 15),
                      label: Text(english ? 'Today' : 'امروز'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              // Summary badges
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _MiniStatBadge(
                    icon: Icons.layers_rounded,
                    label: english
                        ? '$totalBlocks blocks'
                        : '${faDigits(totalBlocks)} بازه',
                    color: primary,
                  ),
                  _MiniStatBadge(
                    icon: Icons.timer_outlined,
                    label: english
                        ? '${formatMinutesSummary(totalCompleted, english: true)} / ${formatMinutesSummary(totalPlanned, english: true)}'
                        : '${formatMinutesSummary(totalCompleted, english: false)} از ${formatMinutesSummary(totalPlanned, english: false)}',
                    color: const Color(0xFF10B981),
                  ),
                  if (repoAsync.isLoading)
                    _MiniStatBadge(
                      icon: Icons.sync_rounded,
                      label: english ? 'Opening Hive…' : 'بارگذاری…',
                      color: muted,
                    ),
                ],
              ),
              const SizedBox(height: 7),
              // Primary actions toolbar (wraps gracefully on 320px screens)
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton.icon(
                    key: const Key('add-weekly-slot'),
                    onPressed: () => _openBlockEditor(
                      day: selectedDay,
                      repo: repo,
                      legacySlots: legacySlots,
                      legacyExceptions: legacyExceptions,
                      weekDays: weekDays,
                      allDays: days,
                      timeIntervals: timeIntervals,
                      english: english,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 17),
                    label: Text(english ? 'Add block' : 'افزودن بازه'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('add-schedule-column'),
                    onPressed: () => _openAddOrEditColumn(
                      repo: repo,
                      selectedDay: selectedDay,
                      allDays: days,
                      defaultColumns: defaultColumns,
                      legacySlots: legacySlots,
                      legacyExceptions: legacyExceptions,
                      english: english,
                    ),
                    icon: const Icon(Icons.view_column_rounded, size: 17),
                    label: Text(english ? 'Add column' : 'افزودن ستون'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('add-time-interval'),
                    onPressed: () => _handleAddInterval(
                      repo: repo,
                      currentIntervals: timeIntervals,
                      english: english,
                    ),
                    icon: const Icon(Icons.more_time_rounded, size: 17),
                    label: Text(english ? 'Add hours' : 'افزودن ساعت'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('open-recurring-rule'),
                    onPressed: () => _openRecurringRule(
                      repo: repo,
                      columns: defaultColumns,
                      english: english,
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.date_range_rounded, size: 16),
                    label: Text(
                      english ? 'Recurring' : 'برنامه تکرارشونده',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('open-ai-import'),
                    onPressed: () => _openAiImport(
                      repo: repo,
                      columns: defaultColumns,
                      today: today,
                      english: english,
                    ),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                    icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                    label: Text(
                      english ? 'AI Import' : 'ورود با هوش مصنوعی',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // 7-day Jalali horizontal switcher strip for rapid day jumping
        _JalaliDayStrip(
          days: days,
          selectedDayIndex: selectedDayIdx,
          dayNamesFa: kWeeklyDayNamesFa,
          dayNamesEn: kWeeklyDayNamesEn,
          english: english,
          onSelectDay: (idx) => setState(() {
            _selectedDate = weekDays[idx];
          }),
        ),
        const SizedBox(height: 8),

        // Main dynamic Konkoor planning table widget
        KonkoorScheduleTable(
          mode: _viewMode,
          english: english,
          activeScene: activeScene,
          dayNamesFa: kWeeklyDayNamesFa,
          dayNamesEn: kWeeklyDayNamesEn,
          days: days,
          selectedDayIndex: selectedDayIdx,
          timeIntervals: timeIntervals,
          isCustomIntervals: isCustomIntervals,
          legendColumns: legendColumns,
          onSelectDay: (idx) => setState(() {
            _selectedDate = weekDays[idx];
            _viewMode = PlannerViewMode.daily;
          }),
          onOpenBlockEditor: (day, block) => _openBlockEditor(
            day: day,
            existing: block,
            repo: repo,
            legacySlots: legacySlots,
            legacyExceptions: legacyExceptions,
            weekDays: weekDays,
            allDays: days,
            timeIntervals: timeIntervals,
            english: english,
          ),
          onAddBlockForCell:
              (day, {columnId, interval, fullDay = false}) => _openBlockEditor(
                day: day,
                initialColumnId: columnId,
                initialInterval: interval,
                fullDay: fullDay,
                repo: repo,
                legacySlots: legacySlots,
                legacyExceptions: legacyExceptions,
                weekDays: weekDays,
                allDays: days,
                timeIntervals: timeIntervals,
                english: english,
              ),
          onToggleBlockCompletion: (day, block) => _toggleBlockCompletion(
            repo: repo,
            day: day,
            block: block,
          ),
          onToggleDayException: (day) => _toggleDayException(
            repo: repo,
            day: day,
            legacyExceptions: legacyExceptions,
            english: english,
          ),
          onAddColumn: () => _openAddOrEditColumn(
            repo: repo,
            selectedDay: selectedDay,
            allDays: days,
            defaultColumns: defaultColumns,
            legacySlots: legacySlots,
            legacyExceptions: legacyExceptions,
            english: english,
          ),
          onEditColumn: (col) => _openAddOrEditColumn(
            repo: repo,
            selectedDay: selectedDay,
            allDays: days,
            defaultColumns: defaultColumns,
            legacySlots: legacySlots,
            legacyExceptions: legacyExceptions,
            english: english,
            existing: col,
          ),
          onRemoveColumn: (col) => _removeColumn(
            repo: repo,
            column: col,
            selectedDay: selectedDay,
            allDays: days,
            defaultColumns: defaultColumns,
            legacySlots: legacySlots,
            legacyExceptions: legacyExceptions,
            english: english,
          ),
          onMoveColumn: (col, delta) => _moveColumn(
            repo: repo,
            column: col,
            delta: delta,
            selectedDay: selectedDay,
            allDays: days,
            defaultColumns: defaultColumns,
          ),
          onToggleColumnVisibility: (col) => _toggleColumnVisibility(
            repo: repo,
            column: col,
            selectedDay: selectedDay,
            allDays: days,
            defaultColumns: defaultColumns,
          ),
          onRestoreDefaultColumns: () => _restoreDefaultColumns(
            repo: repo,
            allDays: days,
          ),
          onAddInterval: () => _handleAddInterval(
            repo: repo,
            currentIntervals: timeIntervals,
            english: english,
          ),
          onRemoveInterval: (interval) => _handleRemoveInterval(
            repo: repo,
            interval: interval,
            currentIntervals: timeIntervals,
            selectedDay: selectedDay,
            allDays: days,
            legacySlots: legacySlots,
            legacyExceptions: legacyExceptions,
            english: english,
          ),
          onResetIntervals: () => _handleResetIntervals(repo: repo),
        ),
      ],
    );
  }

  Future<void> _openRecurringRule({
    required KonkoorPlannerRepository? repo,
    required List<ScheduleColumn> columns,
    required bool english,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted || activeRepo == null) return;
    final res = await showRecurringRuleSheet(
      context,
      repo: activeRepo,
      english: english,
      columns: columns,
      initialDate: _selectedDate,
    );
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            english
                ? 'Saved ${res.writtenBlocks} blocks across ${res.writtenDays} days.'
                : '${faDigits(res.writtenBlocks)} بازه در ${faDigits(res.writtenDays)} روز ثبت شد.',
          ),
        ),
      );
    }
  }

  Future<void> _openAiImport({
    required KonkoorPlannerRepository? repo,
    required List<ScheduleColumn> columns,
    required DateTime today,
    required bool english,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted || activeRepo == null) return;
    final res = await showAiScheduleImportSheet(
      context,
      repo: activeRepo,
      english: english,
      columns: columns,
      today: today,
    );
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            english
                ? 'Imported schedule (${res.writtenDays} days updated).'
                : 'برنامه هوشمند با موفقیت ثبت شد (${faDigits(res.writtenDays)} روز به‌روز شد).',
          ),
        ),
      );
    }
  }

  Future<KonkoorPlannerRepository?> _resolveRepoForWrite(
    KonkoorPlannerRepository? currentRepo,
  ) async {
    if (currentRepo != null) return currentRepo;
    final repoAsync = ref.read(konkoorRepositoryProvider);
    if (repoAsync.hasValue) return repoAsync.value;
    if (repoAsync.hasError) return null;
    try {
      return await ref.read(konkoorRepositoryProvider.future);
    } catch (_) {
      return null;
    }
  }

  bool _stillExistsInHive(KonkoorPlannerRepository? repo, String blockId) {
    if (repo == null) return false;
    return repo.getAllSchedules().any(
      (s) => s.blocks.any((b) => b.id == blockId),
    );
  }

  bool _hasOtherPersistedCopy(
    KonkoorPlannerRepository? repo,
    String blockId, {
    required String excludingDateIso,
  }) {
    if (repo == null) return false;
    return repo.getAllSchedules().any(
      (s) => s.id != excludingDateIso && s.blocks.any((b) => b.id == blockId),
    );
  }

  bool _computeDayRepeatWeekly({
    required List<StudyBlock> remainingBlocks,
    required List<WeeklySlot> legacySlots,
    required int dayIndex,
    required bool fallbackRepeatWeekly,
  }) {
    if (remainingBlocks.isEmpty) return false;
    final remainingIds = remainingBlocks.map((b) => b.id).toSet();
    final trackedIdsForDay = legacySlots
        .where((s) => s.dayIndex == dayIndex)
        .map((s) => s.id)
        .toSet();
    final anyTrackedRepeating = legacySlots.any(
      (s) =>
          remainingIds.contains(s.id) &&
          s.dayIndex == dayIndex &&
          s.repeatWeekly,
    );
    if (anyTrackedRepeating) return true;
    final hasHiveOnlyBlock = remainingIds.any(
      (id) => !trackedIdsForDay.contains(id),
    );
    if (hasHiveOnlyBlock) return fallbackRepeatWeekly;
    return false;
  }

  List<ScheduleColumn> _mergeReorderedColumns(
    List<ScheduleColumn> dayColumns,
    List<ScheduleColumn> reorderedShared,
  ) {
    final dayById = <String, ScheduleColumn>{
      for (final col in dayColumns) col.id: col,
    };
    final sharedIds = reorderedShared.map((c) => c.id).toSet();
    final merged = <ScheduleColumn>[
      for (final col in reorderedShared)
        if (dayById.containsKey(col.id)) dayById[col.id]!,
      for (final col in dayColumns)
        if (!sharedIds.contains(col.id)) col,
    ];
    return <ScheduleColumn>[
      for (var i = 0; i < merged.length; i++) merged[i].copyWith(order: i),
    ];
  }

  Future<void> _mirrorBlockUpsertToDrift({
    required StudyBlock block,
    required int dayIndex,
    required String slotType,
    required bool repeatWeekly,
    required List<WeeklySlot> legacySlots,
    bool skipSlotUpdate = false,
    String? exceptionDateIso,
    bool? hasSlotException,
    String? exceptionReason,
    String? oldExceptionDateIso,
    required List<WeeklyException> legacyExceptions,
  }) async {
    try {
      if (!skipSlotUpdate) {
        final nextSlot = block.toWeeklySlot(
          dayIndex: dayIndex,
          slotType: slotType,
          repeatWeekly: repeatWeekly,
        );
        final updatedSlots = legacySlots.any((s) => s.id == block.id)
            ? legacySlots.map((s) => s.id == block.id ? nextSlot : s).toList()
            : [...legacySlots, nextSlot];
        await saveWeeklySlots(ref, updatedSlots);
      }
      await _markDriftMigrationDone();

      if (exceptionDateIso != null && hasSlotException != null) {
        final filtered = legacyExceptions
            .where(
              (e) =>
                  !(e.slotId == block.id &&
                      (e.date == exceptionDateIso ||
                          (oldExceptionDateIso != null &&
                              e.date == oldExceptionDateIso))),
            )
            .toList();
        if (hasSlotException) {
          filtered.add(
            WeeklyException(
              id: _uuid.v4(),
              date: exceptionDateIso,
              slotId: block.id,
              reason: (exceptionReason ?? '').trim(),
            ),
          );
        }
        await saveWeeklyExceptions(ref, filtered);
      }
    } catch (_) {
      // Drift mirror is best-effort when running Hive-only tests.
    }
  }

  Future<void> _mirrorBlockIdsRemovalToDrift({
    required KonkoorPlannerRepository? repo,
    required Set<String> blockIds,
    required List<WeeklySlot> legacySlots,
    required List<WeeklyException> legacyExceptions,
  }) async {
    if (blockIds.isEmpty) return;
    final removableIds = repo == null
        ? blockIds
        : blockIds.where((id) => !_stillExistsInHive(repo, id)).toSet();
    if (removableIds.isEmpty) return;
    try {
      final nextSlots = legacySlots
          .where((s) => !removableIds.contains(s.id))
          .toList();
      if (nextSlots.length != legacySlots.length) {
        await saveWeeklySlots(ref, nextSlots);
      }
      final nextExceptions = legacyExceptions
          .where((e) => e.slotId == null || !removableIds.contains(e.slotId))
          .toList();
      if (nextExceptions.length != legacyExceptions.length) {
        await saveWeeklyExceptions(ref, nextExceptions);
      }
    } catch (_) {
      // Drift mirror is best-effort when running Hive-only tests.
    }
  }

  Future<void> _mirrorDayExceptionToDrift({
    required String dateIso,
    required String? reason,
    required List<WeeklyException> legacyExceptions,
  }) async {
    try {
      final filtered = legacyExceptions
          .where((e) => !(e.date == dateIso && e.slotId == null))
          .toList();
      if (reason != null) {
        filtered.add(
          WeeklyException(id: _uuid.v4(), date: dateIso, reason: reason),
        );
      }
      await saveWeeklyExceptions(ref, filtered);
      await _markDriftMigrationDone();
    } catch (_) {
      // Drift mirror is best-effort when running Hive-only tests.
    }
  }

  Future<void> _openBlockEditor({
    required PlannerDayViewModel day,
    required KonkoorPlannerRepository? repo,
    required List<WeeklySlot> legacySlots,
    required List<WeeklyException> legacyExceptions,
    required List<DateTime> weekDays,
    required List<PlannerDayViewModel> allDays,
    required List<TimeSlotRange> timeIntervals,
    required bool english,
    StudyBlock? existing,
    String? initialColumnId,
    TimeSlotRange? initialInterval,
    bool fullDay = false,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted) return;
    final sheetColumns = activeRepo != null && repo == null
        ? (activeRepo.getSchedule(day.dateIso)?.sortedColumns ??
              activeRepo.getEffectiveDefaultColumns())
        : day.schedule.sortedColumns;
    final sheetIntervals = activeRepo != null && repo == null
        ? activeRepo.getEffectiveTimeIntervals()
        : timeIntervals;

    final result = await showPlannerBlockEditor(
      context,
      english: english,
      dayNamesFa: kWeeklyDayNamesFa,
      dayNamesEn: kWeeklyDayNamesEn,
      weekDays: weekDays,
      columns: sheetColumns,
      timeIntervals: sheetIntervals,
      initialDayIndex: day.dayIndex,
      initialColumnId: initialColumnId,
      initialInterval: initialInterval,
      existing: existing,
      initialRepeatWeekly: existing != null
          ? (legacySlots
                    .where((s) => s.id == existing.id)
                    .map((s) => s.repeatWeekly)
                    .firstOrNull ??
                day.isRepeatWeekly)
          : true,
      isFullDay: fullDay,
      hasExceptionForBlock: (dIdx, blockId) =>
          allDays[dIdx].blockExceptions.containsKey(blockId),
      exceptionReasonForBlock: (dIdx, blockId) =>
          allDays[dIdx].blockExceptions[blockId] ?? '',
    );

    if (result == null) return;

    final targetDay = allDays[result.dayIndex];
    final targetIso = targetDay.dateIso;

    if (result.action == BlockSheetAction.delete && existing != null) {
      if (activeRepo != null) {
        final currentSource =
            activeRepo.getSchedule(day.dateIso) ?? day.schedule;
        final nextBlocks = currentSource.blocks
            .where((b) => b.id != existing.id)
            .toList();
        final nextRepeatWeekly = _computeDayRepeatWeekly(
          remainingBlocks: nextBlocks,
          legacySlots: legacySlots,
          dayIndex: day.dayIndex,
          fallbackRepeatWeekly: day.isRepeatWeekly,
        );
        await activeRepo.upsertSchedule(
          currentSource.copyWith(
            blocks: nextBlocks,
            repeatWeekly: nextRepeatWeekly,
          ),
        );
        if (!day.isInheritedRecurring ||
            !_hasOtherPersistedCopy(
              activeRepo,
              existing.id,
              excludingDateIso: day.dateIso,
            )) {
          await activeRepo.removeBlockExceptionsForBlock(existing.id);
        } else {
          await activeRepo.setBlockException(
            day.dateIso,
            existing.id,
            reason: null,
          );
        }
      }
      await _mirrorBlockIdsRemovalToDrift(
        repo: activeRepo,
        blockIds: {existing.id},
        legacySlots: legacySlots,
        legacyExceptions: legacyExceptions,
      );
      return;
    }

    if (result.action == BlockSheetAction.save) {
      final blockId = existing?.id ?? _uuid.v4();
      final nextBlock = StudyBlock(
        id: blockId,
        subjectTitle: result.title,
        startMinutes: result.startMinutes,
        endMinutes: result.endMinutes,
        isCompleted: result.isCompleted,
        customTags: result.tags,
        columnId: result.columnId,
        iconKey: result.iconKey,
        colorHex: result.colorHex,
        note: result.subtitle,
      );

      final cleanExReason = result.exceptionReason.isEmpty
          ? (english ? 'Exception' : 'استثنا')
          : result.exceptionReason;
      final skipSlotMirror =
          existing != null &&
          day.isInheritedRecurring &&
          _hasOtherPersistedCopy(
            activeRepo,
            existing.id,
            excludingDateIso: day.dateIso,
          );

      if (activeRepo != null) {
        if (existing != null && day.dayIndex != result.dayIndex) {
          final currentSource =
              activeRepo.getSchedule(day.dateIso) ?? day.schedule;
          final oldBlocks = currentSource.blocks
              .where((b) => b.id != existing.id)
              .toList();
          final oldRepeatWeekly = _computeDayRepeatWeekly(
            remainingBlocks: oldBlocks,
            legacySlots: legacySlots,
            dayIndex: day.dayIndex,
            fallbackRepeatWeekly: day.isRepeatWeekly,
          );
          await activeRepo.upsertSchedule(
            currentSource.copyWith(
              blocks: oldBlocks,
              repeatWeekly: oldRepeatWeekly,
            ),
          );
          await activeRepo.setBlockException(
            day.dateIso,
            existing.id,
            reason: null,
          );
        }

        final freshTarget =
            activeRepo.getSchedule(targetIso) ??
            (repo == null
                ? DailySchedule(
                    id: targetIso,
                    date: targetDay.date,
                    dynamicColumns: activeRepo.getEffectiveDefaultColumns(),
                    blocks: targetDay.isInheritedRecurring
                        ? targetDay.schedule.blocks
                        : const <StudyBlock>[],
                    repeatWeekly: targetDay.isInheritedRecurring,
                  )
                : targetDay.schedule);
        final targetBlocks = List<StudyBlock>.of(freshTarget.blocks);
        final existingIdx = targetBlocks.indexWhere((b) => b.id == blockId);
        if (existingIdx >= 0) {
          targetBlocks[existingIdx] = nextBlock;
        } else {
          targetBlocks.add(nextBlock);
        }

        final otherBlocks = targetBlocks.where((b) => b.id != blockId).toList();
        final anyOtherRepeating = _computeDayRepeatWeekly(
          remainingBlocks: otherBlocks,
          legacySlots: legacySlots,
          dayIndex: result.dayIndex,
          fallbackRepeatWeekly: freshTarget.repeatWeekly,
        );
        final nextRepeatWeekly = existing == null
            ? (result.repeatWeekly || freshTarget.repeatWeekly)
            : (result.repeatWeekly || anyOtherRepeating);

        await activeRepo.upsertSchedule(
          freshTarget.copyWith(
            blocks: targetBlocks,
            repeatWeekly: nextRepeatWeekly,
          ),
        );
        if (existing != null) {
          await activeRepo.setBlockException(
            targetIso,
            blockId,
            reason: result.hasSlotException ? cleanExReason : null,
          );
        }
      }

      await _mirrorBlockUpsertToDrift(
        block: nextBlock,
        dayIndex: result.dayIndex,
        slotType: result.slotType,
        repeatWeekly: result.repeatWeekly,
        legacySlots: legacySlots,
        skipSlotUpdate: skipSlotMirror,
        exceptionDateIso: existing != null ? targetIso : null,
        hasSlotException: existing != null ? result.hasSlotException : null,
        exceptionReason: cleanExReason,
        oldExceptionDateIso: existing != null && day.dayIndex != result.dayIndex
            ? day.dateIso
            : null,
        legacyExceptions: legacyExceptions,
      );
    }
  }

  Future<void> _toggleBlockCompletion({
    required KonkoorPlannerRepository? repo,
    required PlannerDayViewModel day,
    required StudyBlock block,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (activeRepo == null) return;
    if (!day.isPersisted && activeRepo.getSchedule(day.dateIso) == null) {
      final updatedBlocks = day.schedule.blocks
          .map(
            (b) => b.id == block.id
                ? b.copyWith(isCompleted: !b.isCompleted)
                : b,
          )
          .toList();
      await activeRepo.upsertSchedule(
        day.schedule.copyWith(blocks: updatedBlocks),
      );
      return;
    }
    await activeRepo.toggleBlockCompletion(day.dateIso, block.id);
  }

  Future<void> _toggleDayException({
    required KonkoorPlannerRepository? repo,
    required PlannerDayViewModel day,
    required List<WeeklyException> legacyExceptions,
    required bool english,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted) return;
    final currentSchedule =
        activeRepo?.getSchedule(day.dateIso) ?? day.schedule;
    if (day.hasDayException) {
      if (activeRepo != null) {
        await activeRepo.upsertSchedule(
          currentSchedule.copyWith(isHoliday: false, exceptionReason: ''),
        );
      }
      await _mirrorDayExceptionToDrift(
        dateIso: day.dateIso,
        reason: null,
        legacyExceptions: legacyExceptions,
      );
      return;
    }

    final confirmed = await showDayExceptionDialog(context, english: english);
    if (confirmed == null) return;
    final cleanReason = confirmed.isEmpty
        ? (english ? 'Exception' : 'استثنا')
        : confirmed;
    if (activeRepo != null) {
      await activeRepo.upsertSchedule(
        currentSchedule.copyWith(isHoliday: true, exceptionReason: cleanReason),
      );
    }
    await _mirrorDayExceptionToDrift(
      dateIso: day.dateIso,
      reason: cleanReason,
      legacyExceptions: legacyExceptions,
    );
  }

  Future<void> _openAddOrEditColumn({
    required KonkoorPlannerRepository? repo,
    required PlannerDayViewModel selectedDay,
    required List<PlannerDayViewModel> allDays,
    required List<ScheduleColumn> defaultColumns,
    required List<WeeklySlot> legacySlots,
    required List<WeeklyException> legacyExceptions,
    required bool english,
    ScheduleColumn? existing,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted) return;
    final effectiveDefaults = activeRepo != null && repo == null
        ? activeRepo.getEffectiveDefaultColumns()
        : defaultColumns;
    final baseColumns = _viewMode == PlannerViewMode.daily
        ? (activeRepo?.getSchedule(selectedDay.dateIso)?.sortedColumns ??
              selectedDay.schedule.sortedColumns)
        : effectiveDefaults;
    final nextOrder = baseColumns.isEmpty
        ? 0
        : baseColumns.map((c) => c.order).reduce((a, b) => a > b ? a : b) + 1;

    final result = await showScheduleColumnEditor(
      context,
      english: english,
      nextOrder: nextOrder,
      generateId: () => 'col_${_uuid.v4().substring(0, 8)}',
      defaultApplyToWeek: _viewMode == PlannerViewMode.weekly,
      existing: existing,
    );
    if (result == null) return;

    if (result.action == ColumnSheetAction.delete && existing != null) {
      await _removeColumn(
        repo: activeRepo,
        column: existing,
        selectedDay: selectedDay,
        allDays: allDays,
        defaultColumns: effectiveDefaults,
        legacySlots: legacySlots,
        legacyExceptions: legacyExceptions,
        english: english,
        applyToWeekOverride: result.applyToAllWeekDays,
      );
      return;
    }

    if (activeRepo == null) {
      setState(() {
        final next = List<ScheduleColumn>.of(effectiveDefaults);
        final idx = next.indexWhere((c) => c.id == result.column.id);
        if (idx >= 0) {
          next[idx] = result.column;
        } else {
          next.add(result.column);
        }
        _fallbackColumns = next;
      });
      return;
    }

    if (result.applyToAllWeekDays) {
      final nextDefault = List<ScheduleColumn>.of(effectiveDefaults);
      final idx = nextDefault.indexWhere((c) => c.id == result.column.id);
      if (idx >= 0) {
        nextDefault[idx] = result.column;
      } else {
        nextDefault.add(result.column);
      }
      await activeRepo.saveDefaultColumns(nextDefault);

      for (final day in allDays) {
        if (!day.isPersisted && activeRepo.getSchedule(day.dateIso) == null) {
          continue;
        }
        await activeRepo.upsertColumn(day.dateIso, result.column);
      }
    } else {
      if (!selectedDay.isPersisted &&
          activeRepo.getSchedule(selectedDay.dateIso) == null) {
        await activeRepo.upsertSchedule(
          selectedDay.schedule.copyWith(dynamicColumns: baseColumns),
        );
      }
      await activeRepo.upsertColumn(selectedDay.dateIso, result.column);
    }
  }

  Future<void> _removeColumn({
    required KonkoorPlannerRepository? repo,
    required ScheduleColumn column,
    required PlannerDayViewModel selectedDay,
    required List<PlannerDayViewModel> allDays,
    required List<ScheduleColumn> defaultColumns,
    required List<WeeklySlot> legacySlots,
    required List<WeeklyException> legacyExceptions,
    required bool english,
    bool? applyToWeekOverride,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted) return;
    final effectiveDefaults = activeRepo != null && repo == null
        ? activeRepo.getEffectiveDefaultColumns()
        : defaultColumns;
    final applyToWeek =
        applyToWeekOverride ?? (_viewMode == PlannerViewMode.weekly);
    final affectedDays = applyToWeek
        ? allDays
        : <PlannerDayViewModel>[selectedDay];
    final matchingBlockIds = <String>{
      for (final d in affectedDays)
        for (final b in d.schedule.blocks)
          if (b.columnId == column.id) b.id,
    };

    final choice = await showRemoveColumnConfirmDialog(
      context,
      english: english,
      columnTitle: displayColumnTitle(column, english: english),
      blockCount: matchingBlockIds.length,
    );
    if (choice == RemoveColumnChoice.cancel) return;
    final removeBlocks = choice == RemoveColumnChoice.removeBlocks;

    if (activeRepo == null) {
      setState(() {
        _fallbackColumns = effectiveDefaults
            .where((c) => c.id != column.id)
            .toList();
      });
      if (removeBlocks) {
        await _mirrorBlockIdsRemovalToDrift(
          repo: null,
          blockIds: matchingBlockIds,
          legacySlots: legacySlots,
          legacyExceptions: legacyExceptions,
        );
      }
      return;
    }

    if (applyToWeek) {
      final nextDefaults = effectiveDefaults
          .where((c) => c.id != column.id)
          .toList();
      await activeRepo.saveDefaultColumns(nextDefaults);
      for (final day in allDays) {
        if (!day.isPersisted && activeRepo.getSchedule(day.dateIso) == null) {
          if (removeBlocks &&
              day.isInheritedRecurring &&
              day.schedule.blocks.any((b) => b.columnId == column.id)) {
            final remainingBlocks = day.schedule.blocks
                .where((b) => b.columnId != column.id)
                .toList();
            final nextRepeatWeekly = _computeDayRepeatWeekly(
              remainingBlocks: remainingBlocks,
              legacySlots: legacySlots,
              dayIndex: day.dayIndex,
              fallbackRepeatWeekly: day.isRepeatWeekly,
            );
            await activeRepo.upsertSchedule(
              day.schedule.copyWith(
                dynamicColumns: nextDefaults,
                blocks: remainingBlocks,
                repeatWeekly: nextRepeatWeekly,
              ),
            );
          }
          continue;
        }
        await activeRepo.removeColumn(
          day.dateIso,
          column.id,
          removeBlocks: removeBlocks,
        );
      }
    } else {
      if (!selectedDay.isPersisted &&
          activeRepo.getSchedule(selectedDay.dateIso) == null) {
        await activeRepo.upsertSchedule(selectedDay.schedule);
      }
      await activeRepo.removeColumn(
        selectedDay.dateIso,
        column.id,
        removeBlocks: removeBlocks,
      );
    }

    if (removeBlocks) {
      for (final blockId in matchingBlockIds) {
        if (!_stillExistsInHive(activeRepo, blockId)) {
          await activeRepo.removeBlockExceptionsForBlock(blockId);
        }
      }
      await _mirrorBlockIdsRemovalToDrift(
        repo: activeRepo,
        blockIds: matchingBlockIds,
        legacySlots: legacySlots,
        legacyExceptions: legacyExceptions,
      );
    }
  }

  Future<void> _moveColumn({
    required KonkoorPlannerRepository? repo,
    required ScheduleColumn column,
    required int delta,
    required PlannerDayViewModel selectedDay,
    required List<PlannerDayViewModel> allDays,
    required List<ScheduleColumn> defaultColumns,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    final effectiveDefaults = activeRepo != null && repo == null
        ? activeRepo.getEffectiveDefaultColumns()
        : defaultColumns;
    final source =
        (_viewMode == PlannerViewMode.daily
                ? (activeRepo?.getSchedule(selectedDay.dateIso)?.sortedColumns ??
                      selectedDay.schedule.sortedColumns)
                : List<ScheduleColumn>.of(effectiveDefaults))
          ..sort((a, b) => a.order.compareTo(b.order));

    final visibleIndices = <int>[
      for (var i = 0; i < source.length; i++)
        if (source[i].isVisible) i,
    ];
    final currentPos = visibleIndices.indexWhere(
      (idx) => source[idx].id == column.id,
    );
    final targetPos = currentPos + delta;
    if (currentPos < 0 || targetPos < 0 || targetPos >= visibleIndices.length) {
      return;
    }

    final aIdx = visibleIndices[currentPos];
    final bIdx = visibleIndices[targetPos];
    final reordered = List<ScheduleColumn>.of(source);
    final temp = reordered[aIdx];
    reordered[aIdx] = reordered[bIdx];
    reordered[bIdx] = temp;

    final normalized = <ScheduleColumn>[
      for (var i = 0; i < reordered.length; i++) reordered[i].copyWith(order: i),
    ];

    if (activeRepo == null) {
      setState(() => _fallbackColumns = normalized);
      return;
    }

    if (_viewMode == PlannerViewMode.weekly) {
      await activeRepo.saveDefaultColumns(normalized);
      for (final day in allDays) {
        final persisted = activeRepo.getSchedule(day.dateIso);
        if (persisted == null) continue;
        await activeRepo.upsertSchedule(
          persisted.copyWith(
            dynamicColumns: _mergeReorderedColumns(
              persisted.sortedColumns,
              normalized,
            ),
          ),
        );
      }
    } else {
      final currentSchedule =
          activeRepo.getSchedule(selectedDay.dateIso) ?? selectedDay.schedule;
      await activeRepo.upsertSchedule(
        currentSchedule.copyWith(dynamicColumns: normalized),
      );
    }
  }

  Future<void> _toggleColumnVisibility({
    required KonkoorPlannerRepository? repo,
    required ScheduleColumn column,
    required PlannerDayViewModel selectedDay,
    required List<PlannerDayViewModel> allDays,
    required List<ScheduleColumn> defaultColumns,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    final effectiveDefaults = activeRepo != null && repo == null
        ? activeRepo.getEffectiveDefaultColumns()
        : defaultColumns;
    final updated = column.copyWith(isVisible: !column.isVisible);
    if (activeRepo == null) {
      setState(() {
        _fallbackColumns = effectiveDefaults
            .map((c) => c.id == column.id ? updated : c)
            .toList();
      });
      return;
    }
    if (_viewMode == PlannerViewMode.weekly) {
      final nextDefault = effectiveDefaults
          .map((c) => c.id == column.id ? updated : c)
          .toList();
      await activeRepo.saveDefaultColumns(nextDefault);
      for (final day in allDays) {
        if (!day.isPersisted && activeRepo.getSchedule(day.dateIso) == null) {
          continue;
        }
        await activeRepo.upsertColumn(day.dateIso, updated);
      }
    } else {
      if (!selectedDay.isPersisted &&
          activeRepo.getSchedule(selectedDay.dateIso) == null) {
        await activeRepo.upsertSchedule(selectedDay.schedule);
      }
      await activeRepo.upsertColumn(selectedDay.dateIso, updated);
    }
  }

  Future<void> _restoreDefaultColumns({
    required KonkoorPlannerRepository? repo,
    required List<PlannerDayViewModel> allDays,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (activeRepo == null) {
      setState(() => _fallbackColumns = null);
      return;
    }
    await activeRepo.resetDefaultColumns();
    for (final day in allDays) {
      final persisted = activeRepo.getSchedule(day.dateIso);
      if (persisted == null) continue;
      await activeRepo.upsertSchedule(
        persisted.copyWith(
          dynamicColumns: DailySchedule.defaultKonkoorColumns,
        ),
      );
    }
  }

  Future<void> _handleAddInterval({
    required KonkoorPlannerRepository? repo,
    required List<TimeSlotRange> currentIntervals,
    required bool english,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted) return;
    final effectiveIntervals = activeRepo != null && repo == null
        ? activeRepo.getEffectiveTimeIntervals()
        : currentIntervals;
    final added = await showAddTimeIntervalDialog(
      context,
      english: english,
      existingIntervals: effectiveIntervals,
    );
    if (added == null) return;
    if (activeRepo == null) {
      setState(() {
        _fallbackIntervals = TimeSlotRange.normalizeList([
          ...effectiveIntervals,
          added,
        ]);
      });
      return;
    }
    await activeRepo.addTimeInterval(added);
  }

  Future<void> _handleRemoveInterval({
    required KonkoorPlannerRepository? repo,
    required TimeSlotRange interval,
    required List<TimeSlotRange> currentIntervals,
    required PlannerDayViewModel selectedDay,
    required List<PlannerDayViewModel> allDays,
    required List<WeeklySlot> legacySlots,
    required List<WeeklyException> legacyExceptions,
    required bool english,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (!mounted) return;
    final effectiveIntervals = activeRepo != null && repo == null
        ? activeRepo.getEffectiveTimeIntervals()
        : currentIntervals;

    // Intervals are global across every day/week, so collect affected blocks
    // consistently across all persisted schedules and current week view.
    final schedulesByDate = <String, DailySchedule>{
      for (final d in allDays) d.dateIso: d.schedule,
      if (activeRepo != null)
        for (final s in activeRepo.getAllSchedules()) s.id: s,
    };
    final affectedByDate = <String, Set<String>>{};
    final affectedKeys = <String>{};
    for (final entry in schedulesByDate.entries) {
      for (final b in entry.value.blocks) {
        final isFullDay = b.startMinutes == 0 && b.endMinutes >= 1440;
        if (!isFullDay && interval.containsBlock(b)) {
          final uniqueKey = '${entry.key}::${b.id}';
          if (affectedKeys.add(uniqueKey)) {
            (affectedByDate[entry.key] ??= <String>{}).add(b.id);
          }
        }
      }
    }

    var removeBlocks = false;
    if (affectedKeys.isNotEmpty) {
      final choice = await showRemoveIntervalConfirmDialog(
        context,
        english: english,
        interval: interval,
        blockCount: affectedKeys.length,
      );
      if (choice == RemoveIntervalChoice.cancel) return;
      removeBlocks = choice == RemoveIntervalChoice.removeBlocks;
    }

    if (activeRepo == null) {
      setState(() {
        _fallbackIntervals = effectiveIntervals
            .where((item) => item.id != interval.id)
            .toList();
      });
    } else {
      await activeRepo.removeTimeInterval(interval.id);
      if (removeBlocks && affectedByDate.isNotEmpty) {
        for (final entry in affectedByDate.entries) {
          final schedule = schedulesByDate[entry.key]!;
          final nextBlocks = schedule.blocks
              .where((b) => !entry.value.contains(b.id))
              .toList();
          final nextRepeatWeekly = _computeDayRepeatWeekly(
            remainingBlocks: nextBlocks,
            legacySlots: legacySlots,
            dayIndex: jalaliDayIndex(schedule.date),
            fallbackRepeatWeekly: schedule.repeatWeekly,
          );
          await activeRepo.upsertSchedule(
            schedule.copyWith(
              blocks: nextBlocks,
              repeatWeekly: nextRepeatWeekly,
            ),
          );
          for (final blockId in entry.value) {
            if (!_stillExistsInHive(activeRepo, blockId)) {
              await activeRepo.removeBlockExceptionsForBlock(blockId);
            }
          }
        }
      }
    }

    if (removeBlocks && affectedByDate.isNotEmpty) {
      final removedIds = <String>{
        for (final ids in affectedByDate.values) ...ids,
      };
      await _mirrorBlockIdsRemovalToDrift(
        repo: activeRepo,
        blockIds: removedIds,
        legacySlots: legacySlots,
        legacyExceptions: legacyExceptions,
      );
    }
    if (mounted && !removeBlocks && activeRepo != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            content: Text(
              english
                  ? 'Removed ${formatTimeRangeLabel(interval, english: true)}.'
                  : 'بازه ${formatTimeRangeLabel(interval, english: false)} حذف شد.',
            ),
            action: SnackBarAction(
              label: english ? 'Undo' : 'واگرد',
              onPressed: () {
                unawaited(activeRepo.addTimeInterval(interval));
              },
            ),
          ),
        );
    }
  }

  Future<void> _handleResetIntervals({
    required KonkoorPlannerRepository? repo,
  }) async {
    final activeRepo = await _resolveRepoForWrite(repo);
    if (activeRepo == null) {
      setState(() => _fallbackIntervals = null);
      return;
    }
    await activeRepo.resetTimeIntervals();
  }
}

class _JalaliDayStrip extends StatelessWidget {
  const _JalaliDayStrip({
    required this.days,
    required this.selectedDayIndex,
    required this.dayNamesFa,
    required this.dayNamesEn,
    required this.english,
    required this.onSelectDay,
  });

  final List<PlannerDayViewModel> days;
  final int selectedDayIndex;
  final List<String> dayNamesFa;
  final List<String> dayNamesEn;
  final bool english;
  final ValueChanged<int> onSelectDay;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final red = AppColors.redOf(context);
    final muted = AppColors.mutedOf(context);

    return SingleChildScrollView(
      key: const Key('jalali-day-strip'),
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final day in days) ...[
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: _DayStripChip(
                day: day,
                selected: day.dayIndex == selectedDayIndex,
                label: english
                    ? dayNamesEn[day.dayIndex].substring(0, 3)
                    : dayNamesFa[day.dayIndex],
                primary: primary,
                red: red,
                muted: muted,
                english: english,
                onTap: () => onSelectDay(day.dayIndex),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DayStripChip extends StatelessWidget {
  const _DayStripChip({
    required this.day,
    required this.selected,
    required this.label,
    required this.primary,
    required this.red,
    required this.muted,
    required this.english,
    required this.onTap,
  });

  final PlannerDayViewModel day;
  final bool selected;
  final String label;
  final Color primary;
  final Color red;
  final Color muted;
  final bool english;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final baseSurface =
        theme.bottomSheetTheme.backgroundColor ?? theme.colorScheme.surface;
    final j = Jalali.fromDateTime(day.date);
    final isFriday = day.dayIndex == 6;
    final accent = day.hasDayException
        ? red
        : isFriday
        ? (dark ? const Color(0xFF34D399) : const Color(0xFF047857))
        : primary;
    final blockCount = day.schedule.blocks.length;
    final pillFill = selected
        ? Color.alphaBlend(
            accent.withValues(alpha: dark ? 0.30 : 0.16),
            baseSurface,
          )
        : baseSurface.withValues(alpha: dark ? 0.92 : 0.94);
    final selectedText = dark ? Colors.white : theme.colorScheme.onSurface;

    return InkWell(
      key: Key('day-strip-${day.dayIndex}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        constraints: const BoxConstraints(minWidth: 56),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: pillFill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected
                ? accent
                : day.isToday
                ? primary.withValues(alpha: 0.72)
                : theme.dividerColor,
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: selected || day.isToday
                    ? FontWeight.w800
                    : FontWeight.w600,
                color: selected
                    ? selectedText
                    : isFriday
                    ? accent
                    : muted,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              english ? '${j.day}' : faDigits(j.day),
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: selected ? selectedText : theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (day.hasDayException)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: red,
                      shape: BoxShape.circle,
                    ),
                  )
                else if (blockCount > 0)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  )
                else
                  const SizedBox(height: 6),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStatBadge extends StatelessWidget {
  const _MiniStatBadge({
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
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.28)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12.5, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    ),
  );
}
