import '../../data/konkoor_db/models/daily_schedule.dart';
import '../../data/konkoor_db/models/notification_settings.dart';
import '../../data/konkoor_db/models/study_block.dart';
import '../utils/formatters.dart';

/// Converts a [DateTime] weekday to Jalali week index: `0 = Saturday .. 6 = Friday`.
int plannerJalaliDayIndex(DateTime date) => (date.weekday + 1) % 7;

/// Resolves the recurring weekly template schedule matching [dayIdx] relative
/// to [targetDate] — preferring the latest past template, otherwise the
/// earliest future template. Shared by both `WeeklyMapPage` and
/// [ReminderScheduleCalculator] so UI and notifications share one source of truth.
DailySchedule? findRecurringScheduleTemplate(
  List<DailySchedule> allSchedules,
  DateTime targetDate,
  int dayIdx,
) {
  final normalizedTarget = DailySchedule.normalizeDate(targetDate);
  DailySchedule? latestPast;
  DailySchedule? earliestFuture;
  for (final s in allSchedules) {
    if (!s.repeatWeekly || s.blocks.isEmpty) continue;
    if (plannerJalaliDayIndex(s.date) != dayIdx) continue;
    if (!s.date.isAfter(normalizedTarget)) {
      if (latestPast == null || s.date.isAfter(latestPast.date)) {
        latestPast = s;
      }
    } else {
      if (earliestFuture == null || s.date.isBefore(earliestFuture.date)) {
        earliestFuture = s;
      }
    }
  }
  return latestPast ?? earliestFuture;
}

/// Type of scheduled planner reminder notification.
enum PlannedReminderKind {
  studyBlockStart,
  restBlockStart,
  breakAfterStudy,
  dailySummary,
}

/// Parsed notification tap payload for planner reminders.
class PlannerNotificationPayload {
  const PlannerNotificationPayload({
    required this.dateIso,
    required this.kind,
    this.blockId,
  });

  final String? dateIso;
  final PlannedReminderKind? kind;
  final String? blockId;

  static const String schemePrefix = 'rahyar://weeklyMap';

  String encode() {
    final params = <String, String>{
      if (dateIso != null && dateIso!.isNotEmpty) 'date': dateIso!,
      if (kind != null) 'kind': kind!.name,
      if (blockId != null && blockId!.isNotEmpty) 'block': blockId!,
    };
    return Uri(
      scheme: 'rahyar',
      host: 'weeklymap',
      queryParameters: params.isEmpty ? null : params,
    ).toString();
  }

  /// Parses a payload string, returning `null` if it does not target `weeklyMap`.
  static PlannerNotificationPayload? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null ||
        uri.scheme.toLowerCase() != 'rahyar' ||
        uri.host.toLowerCase() != 'weeklymap') {
      return null;
    }
    final kindRaw = uri.queryParameters['kind'];
    PlannedReminderKind? kind;
    if (kindRaw != null) {
      for (final candidate in PlannedReminderKind.values) {
        if (candidate.name == kindRaw) {
          kind = candidate;
          break;
        }
      }
    }
    final dateIso = uri.queryParameters['date'];
    final blockId = uri.queryParameters['block'];
    return PlannerNotificationPayload(
      dateIso: (dateIso == null || dateIso.isEmpty) ? null : dateIso,
      kind: kind,
      blockId: (blockId == null || blockId.isEmpty) ? null : blockId,
    );
  }
}

/// Immutable computed notification plan entry ready for platform scheduling.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.kind,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payload,
    required this.dateIso,
    this.blockId,
  });

  final int id;
  final PlannedReminderKind kind;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String payload;
  final String dateIso;
  final String? blockId;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PlannedReminder &&
        other.id == id &&
        other.kind == kind &&
        other.scheduledAt == scheduledAt &&
        other.title == title &&
        other.body == body &&
        other.payload == payload &&
        other.dateIso == dateIso &&
        other.blockId == blockId;
  }

  @override
  int get hashCode =>
      Object.hash(id, kind, scheduledAt, title, body, payload, dateIso, blockId);

  @override
  String toString() =>
      'PlannedReminder(id: $id, kind: ${kind.name}, at: $scheduledAt, '
      'date: $dateIso, block: $blockId, title: $title)';
}

/// Pure-Dart calculator turning Konkoor Hive schedules, exceptions, and
/// [NotificationSettings] into a bounded, collision-free list of upcoming
/// notifications within the reserved `700000..799999` ID range.
class ReminderScheduleCalculator {
  const ReminderScheduleCalculator._();

  /// Reserved non-negative ID range isolated from native IDs (`501`, `502`,
  /// `503`) and `TaskReminderReceiver` (`id.hashCode()`).
  static const int minManagedNotificationId = 700000;
  static const int maxManagedNotificationId = 799999;
  static const int _dayBucketCount = 10;
  static const int _slotsPerDay = 10000; // 10 * 10000 == 100000 IDs
  static const int defaultHorizonDays = 7;

  /// Safe cap well below Android's 500-alarm per-app AlarmManager ceiling,
  /// leaving generous headroom for native alarms, timers, and task reminders.
  static const int maxScheduledCount = 400;

  /// Returns `true` when [id] lies inside the planner's managed ID range.
  static bool isManagedId(int id) =>
      id >= minManagedNotificationId && id <= maxManagedNotificationId;

  /// Detects full-day/routine blocks (`00:00..23:59` migrated from Drift or
  /// `00:00..24:00` created directly in Hive).
  static bool isFullDayOrRoutine(StudyBlock block) =>
      block.startMinutes == 0 && block.endMinutes >= 1439;

  /// Returns `true` when [block] explicitly represents a rest/break slot.
  static bool isRestBlock(StudyBlock block) =>
      block.iconKey.trim().toLowerCase() == 'rest';

  /// Resolves the effective [DailySchedule] for [date] using persisted data
  /// first, falling back to [findRecurringScheduleTemplate].
  static DailySchedule? resolveDaySchedule({
    required DateTime date,
    required Map<String, DailySchedule> persistedByIso,
    required List<DailySchedule> allSchedules,
  }) {
    final normalized = DailySchedule.normalizeDate(date);
    final iso = DailySchedule.formatDateIso(normalized);
    final persisted = persistedByIso[iso];
    if (persisted != null) return persisted;

    final dayIdx = plannerJalaliDayIndex(normalized);
    final template = findRecurringScheduleTemplate(
      allSchedules,
      normalized,
      dayIdx,
    );
    if (template == null) return null;
    return DailySchedule(
      id: iso,
      date: normalized,
      dynamicColumns: template.dynamicColumns,
      blocks: template.blocks.map((b) => b.copyWith(isCompleted: false)).toList(),
      repeatWeekly: true,
    );
  }

  /// Calculates upcoming notifications in `[now, today + horizonDays)`.
  static List<PlannedReminder> calculate({
    required List<DailySchedule> allSchedules,
    required Map<String, Map<String, String>> blockExceptions,
    required NotificationSettings settings,
    required DateTime now,
    int horizonDays = defaultHorizonDays,
    int maxCount = maxScheduledCount,
    bool english = false,
  }) {
    final effectiveHorizon = horizonDays.clamp(1, _dayBucketCount - 1);
    final effectiveMax = maxCount.clamp(0, maxScheduledCount);
    if (effectiveMax == 0) return const <PlannedReminder>[];
    if (!settings.studyBlockRemindersEnabled &&
        !settings.breakRemindersEnabled &&
        !settings.dailySummaryEnabled) {
      return const <PlannedReminder>[];
    }

    final persistedByIso = <String, DailySchedule>{
      for (final s in allSchedules) s.id: s,
    };

    final today = DailySchedule.normalizeDate(now);
    final horizonEnd = DateTime(
      today.year,
      today.month,
      today.day + effectiveHorizon,
    );
    final leadMinutes = settings.reminderMinutesBefore.clamp(0, 180);
    final sessionsPerLong = settings.sessionsBeforeLongBreak.clamp(1, 20);
    final shortBreak = settings.shortBreakMinutes.clamp(1, 120);
    final longBreak = settings.longBreakMinutes.clamp(1, 240);

    final hasPlannerData = allSchedules.any(
      (s) => s.blocks.isNotEmpty || s.isHoliday,
    );

    final reminders = <PlannedReminder>[];

    // Scan one extra day for early-morning blocks whose lead time fires late
    // on the final night of the horizon.
    for (var offset = 0; offset <= effectiveHorizon; offset++) {
      final date = DateTime(today.year, today.month, today.day + offset);
      final dateIso = DailySchedule.formatDateIso(date);
      final bucketBase = _bucketBaseForDate(date);
      final schedule = resolveDaySchedule(
        date: date,
        persistedByIso: persistedByIso,
        allSchedules: allSchedules,
      );
      final dayExceptions =
          blockExceptions[dateIso] ?? const <String, String>{};

      final draftItems = <_DraftReminder>[];

      if (schedule != null && !schedule.isHoliday) {
        final activeBlocks = <StudyBlock>[];
        for (final block in schedule.sortedBlocks) {
          if (!block.hasValidRange) continue;
          if (isFullDayOrRoutine(block)) continue;
          if (dayExceptions.containsKey(block.id)) continue;
          activeBlocks.add(block);
        }

        final restStartMinutes = <int>{
          for (final block in activeBlocks)
            if (isRestBlock(block)) block.startMinutes,
        };

        final seenKeys = <String>{};
        var studySessionIndex = 0;

        for (final block in activeBlocks) {
          if (isRestBlock(block)) {
            if (!settings.breakRemindersEnabled || block.isCompleted) continue;
            final dedupKey = '${PlannedReminderKind.restBlockStart.name}|${block.id}';
            if (!seenKeys.add(dedupKey)) continue;

            final scheduledAt = _wallClockAtMinutes(
              date,
              block.startMinutes - leadMinutes,
            );
            if (!_isEligibleTime(
              scheduledAt,
              now: now,
              horizonEnd: horizonEnd,
              settings: settings,
            )) {
              continue;
            }
            final title = block.subjectTitle.trim().isEmpty
                ? (english ? 'Break time' : 'استراحت')
                : block.subjectTitle.trim();
            final rangeText = _formatBlockRange(block, english: english);
            final note = block.note.trim();
            draftItems.add(
              _DraftReminder(
                kind: PlannedReminderKind.restBlockStart,
                dateIso: dateIso,
                blockId: block.id,
                scheduledAt: scheduledAt,
                title: english
                    ? (leadMinutes == 0
                          ? 'Break time: $title'
                          : 'Break in $leadMinutes min: $title')
                    : (leadMinutes == 0
                          ? 'زمان استراحت: $title'
                          : 'استراحت تا ${faDigits(leadMinutes)} دقیقه دیگر: $title'),
                body: note.isEmpty ? rangeText : '$rangeText · $note',
              ),
            );
          } else {
            studySessionIndex++;
            final isLongBreak = studySessionIndex % sessionsPerLong == 0;
            if (block.isCompleted) continue;

            final title = block.subjectTitle.trim().isEmpty
                ? (english ? 'Study session' : 'بازه مطالعاتی')
                : block.subjectTitle.trim();
            final rangeText = _formatBlockRange(block, english: english);
            final note = block.note.trim();

            if (settings.studyBlockRemindersEnabled) {
              final dedupKey =
                  '${PlannedReminderKind.studyBlockStart.name}|${block.id}';
              if (seenKeys.add(dedupKey)) {
                final scheduledAt = _wallClockAtMinutes(
                  date,
                  block.startMinutes - leadMinutes,
                );
                if (_isEligibleTime(
                  scheduledAt,
                  now: now,
                  horizonEnd: horizonEnd,
                  settings: settings,
                )) {
                  draftItems.add(
                    _DraftReminder(
                      kind: PlannedReminderKind.studyBlockStart,
                      dateIso: dateIso,
                      blockId: block.id,
                      scheduledAt: scheduledAt,
                      title: english
                          ? (leadMinutes == 0
                                ? 'Study starting: $title'
                                : 'Study in $leadMinutes min: $title')
                          : (leadMinutes == 0
                                ? 'شروع بازه مطالعه: $title'
                                : 'یادآور مطالعه (${faDigits(leadMinutes)} دقیقه مانده): $title'),
                      body: note.isEmpty ? rangeText : '$rangeText · $note',
                    ),
                  );
                }
              }
            }

            if (settings.breakRemindersEnabled &&
                block.endMinutes < 1439 &&
                !restStartMinutes.contains(block.endMinutes)) {
              final dedupKey =
                  '${PlannedReminderKind.breakAfterStudy.name}|${block.id}';
              if (seenKeys.add(dedupKey)) {
                final breakAt = _wallClockAtMinutes(date, block.endMinutes);
                if (_isEligibleTime(
                  breakAt,
                  now: now,
                  horizonEnd: horizonEnd,
                  settings: settings,
                )) {
                  final breakMins = isLongBreak ? longBreak : shortBreak;
                  draftItems.add(
                    _DraftReminder(
                      kind: PlannedReminderKind.breakAfterStudy,
                      dateIso: dateIso,
                      blockId: block.id,
                      scheduledAt: breakAt,
                      title: english
                          ? (isLongBreak
                                ? 'Time for a long break ($breakMins min)'
                                : 'Time for a short break ($breakMins min)')
                          : (isLongBreak
                                ? 'وقت استراحت طولانی (${faDigits(breakMins)} دقیقه)'
                                : 'وقت استراحت کوتاه (${faDigits(breakMins)} دقیقه)'),
                      body: english
                          ? 'Finished "$title". Rest and recharge.'
                          : 'بازه «$title» به پایان رسید. کمی استراحت کن و انرژی بگیر.',
                    ),
                  );
                }
              }
            }
          }
        }
      }

      // Deterministic slot assignment within this day's 10,000-slot bucket.
      // Slot 0 is reserved exclusively for dailySummary; slots 1..9999 are used
      // for block reminders with FNV-1a hashing + linear probing.
      draftItems.sort((a, b) {
        final blockCmp = (a.blockId ?? '').compareTo(b.blockId ?? '');
        if (blockCmp != 0) return blockCmp;
        return a.kind.index.compareTo(b.kind.index);
      });
      final usedSlots = <int>{0};
      for (final draft in draftItems) {
        final canonical = '${draft.kind.name}|${draft.dateIso}|${draft.blockId ?? ''}';
        var slot = (_fnv1a32(canonical) % (_slotsPerDay - 1)) + 1;
        while (!usedSlots.add(slot)) {
          slot = (slot % (_slotsPerDay - 1)) + 1;
        }
        final payload = PlannerNotificationPayload(
          dateIso: draft.dateIso,
          kind: draft.kind,
          blockId: draft.blockId,
        ).encode();
        reminders.add(
          PlannedReminder(
            id: bucketBase + slot,
            kind: draft.kind,
            scheduledAt: draft.scheduledAt,
            title: draft.title,
            body: draft.body,
            payload: payload,
            dateIso: draft.dateIso,
            blockId: draft.blockId,
          ),
        );
      }

      if (offset < effectiveHorizon &&
          settings.dailySummaryEnabled &&
          hasPlannerData) {
        final summaryAt = DateTime(
          date.year,
          date.month,
          date.day,
          settings.dailySummaryHour.clamp(0, 23),
          settings.dailySummaryMinute.clamp(0, 59),
        );
        if (_isEligibleTime(
          summaryAt,
          now: now,
          horizonEnd: horizonEnd,
          settings: settings,
        )) {
          final tomorrow = DateTime(date.year, date.month, date.day + 1);
          final todayCounts = _countStudyBlocks(
            schedule: schedule,
            dayExceptions: dayExceptions,
          );
          final tomorrowIso = DailySchedule.formatDateIso(tomorrow);
          final tomorrowSchedule = resolveDaySchedule(
            date: tomorrow,
            persistedByIso: persistedByIso,
            allSchedules: allSchedules,
          );
          final tomorrowCounts = _countStudyBlocks(
            schedule: tomorrowSchedule,
            dayExceptions:
                blockExceptions[tomorrowIso] ?? const <String, String>{},
          );
          final body = _buildDailySummaryBody(
            isHoliday: schedule?.isHoliday == true,
            todayPlanned: todayCounts.planned,
            todayCompleted: todayCounts.completed,
            tomorrowPlanned: tomorrowCounts.planned,
            english: english,
          );
          reminders.add(
            PlannedReminder(
              id: bucketBase,
              kind: PlannedReminderKind.dailySummary,
              scheduledAt: summaryAt,
              title: english ? 'Daily study summary' : 'خلاصه روزانه برنامه',
              body: body,
              payload: PlannerNotificationPayload(
                dateIso: dateIso,
                kind: PlannedReminderKind.dailySummary,
              ).encode(),
              dateIso: dateIso,
            ),
          );
        }
      }
    }

    reminders.sort((a, b) {
      final timeCmp = a.scheduledAt.compareTo(b.scheduledAt);
      if (timeCmp != 0) return timeCmp;
      final kindCmp = a.kind.index.compareTo(b.kind.index);
      if (kindCmp != 0) return kindCmp;
      return a.id.compareTo(b.id);
    });

    if (reminders.length > effectiveMax) {
      return List<PlannedReminder>.unmodifiable(reminders.take(effectiveMax));
    }
    return List<PlannedReminder>.unmodifiable(reminders);
  }

  static bool _isEligibleTime(
    DateTime scheduledAt, {
    required DateTime now,
    required DateTime horizonEnd,
    required NotificationSettings settings,
  }) {
    if (!scheduledAt.isAfter(now)) return false;
    if (!scheduledAt.isBefore(horizonEnd)) return false;
    if (settings.isInQuietHours(scheduledAt)) return false;
    return true;
  }

  static DateTime _wallClockAtMinutes(DateTime date, int minutesFromMidnight) =>
      DateTime(date.year, date.month, date.day, 0, minutesFromMidnight);

  static int _bucketBaseForDate(DateTime date) {
    final epochDay =
        DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final bucket = ((epochDay % _dayBucketCount) + _dayBucketCount) % _dayBucketCount;
    return minManagedNotificationId + bucket * _slotsPerDay;
  }

  static int _fnv1a32(String input) {
    var hash = 0x811c9dc5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash & 0x7FFFFFFF;
  }

  static String _formatBlockRange(StudyBlock block, {required bool english}) {
    if (english) return '${block.startTime} – ${block.endTime}';
    return '${faDigits(block.startTime)} تا ${faDigits(block.endTime)}';
  }

  static ({int planned, int completed}) _countStudyBlocks({
    required DailySchedule? schedule,
    required Map<String, String> dayExceptions,
  }) {
    if (schedule == null || schedule.isHoliday) {
      return (planned: 0, completed: 0);
    }
    var planned = 0;
    var completed = 0;
    for (final block in schedule.blocks) {
      if (!block.hasValidRange) continue;
      if (isFullDayOrRoutine(block) || isRestBlock(block)) continue;
      if (dayExceptions.containsKey(block.id)) continue;
      planned++;
      if (block.isCompleted) completed++;
    }
    return (planned: planned, completed: completed);
  }

  static String _buildDailySummaryBody({
    required bool isHoliday,
    required int todayPlanned,
    required int todayCompleted,
    required int tomorrowPlanned,
    required bool english,
  }) {
    if (english) {
      if (isHoliday) {
        return tomorrowPlanned > 0
            ? 'Holiday today · $tomorrowPlanned study blocks planned tomorrow.'
            : 'Holiday today · Open your weekly map to plan tomorrow.';
      }
      if (todayPlanned == 0 && tomorrowPlanned == 0) {
        return 'Open your weekly map to plan upcoming study sessions.';
      }
      if (tomorrowPlanned > 0) {
        return 'Today: $todayCompleted/$todayPlanned done · Tomorrow: $tomorrowPlanned planned.';
      }
      return 'Today: $todayCompleted/$todayPlanned study blocks completed.';
    }
    if (isHoliday) {
      return tomorrowPlanned > 0
          ? 'امروز تعطیل بود · فردا ${faDigits(tomorrowPlanned)} بازه مطالعاتی در پیش است.'
          : 'امروز تعطیل بود · برای برنامه‌ریزی فردا نقشه هفتگی را باز کن.';
    }
    if (todayPlanned == 0 && tomorrowPlanned == 0) {
      return 'برای تنظیم بازه‌های مطالعاتی جدید نقشه هفتگی را باز کن.';
    }
    if (tomorrowPlanned > 0) {
      return 'امروز: ${faDigits(todayCompleted)} از ${faDigits(todayPlanned)} انجام شد · فردا: ${faDigits(tomorrowPlanned)} بازه برنامه‌ریزی شده.';
    }
    return 'امروز: ${faDigits(todayCompleted)} از ${faDigits(todayPlanned)} بازه مطالعاتی انجام شد.';
  }
}

class _DraftReminder {
  const _DraftReminder({
    required this.kind,
    required this.dateIso,
    required this.blockId,
    required this.scheduledAt,
    required this.title,
    required this.body,
  });

  final PlannedReminderKind kind;
  final String dateIso;
  final String? blockId;
  final DateTime scheduledAt;
  final String title;
  final String body;
}
