import 'study_block.dart';

/// Immutable hourly interval row definition used by the dynamic Konkoor table.
class TimeSlotRange {
  const TimeSlotRange({required this.startMinutes, required this.endMinutes});

  final int startMinutes;
  final int endMinutes;

  /// Default Konkoor hourly intervals matching `kDefaultTimeBlocks`.
  static const List<TimeSlotRange> defaults = <TimeSlotRange>[
    TimeSlotRange(startMinutes: 8 * 60, endMinutes: 10 * 60),
    TimeSlotRange(startMinutes: 10 * 60, endMinutes: 12 * 60),
    TimeSlotRange(startMinutes: 12 * 60, endMinutes: 14 * 60),
    TimeSlotRange(startMinutes: 14 * 60, endMinutes: 16 * 60),
    TimeSlotRange(startMinutes: 16 * 60, endMinutes: 18 * 60),
    TimeSlotRange(startMinutes: 18 * 60, endMinutes: 20 * 60),
    TimeSlotRange(startMinutes: 20 * 60, endMinutes: 22 * 60),
  ];

  /// Stable identifier such as `'08:00-10:00'`.
  String get id => '$startTime-$endTime';

  String get startTime => StudyBlock.formatMinutesHHmm(startMinutes);
  String get endTime => StudyBlock.formatMinutesHHmm(endMinutes);

  bool get hasValidRange =>
      startMinutes >= 0 &&
      startMinutes <= 1439 &&
      endMinutes >= 1 &&
      endMinutes <= 1440 &&
      startMinutes < endMinutes;

  int get durationMinutes => hasValidRange ? endMinutes - startMinutes : 0;

  bool containsBlock(StudyBlock block) {
    if (!hasValidRange || !block.hasValidRange) return false;
    return block.startMinutes < endMinutes && startMinutes < block.endMinutes;
  }

  /// Parses `startRaw` / `endRaw` (`HH:mm`, ASCII/Persian/Arabic digits).
  static TimeSlotRange? tryParseStrings(String startRaw, String endRaw) {
    final start = StudyBlock.parseHHmmToMinutes(startRaw, allowEndOfDay: false);
    final end = StudyBlock.parseHHmmToMinutes(endRaw, allowEndOfDay: true);
    if (start == null || end == null || end <= start) return null;
    return TimeSlotRange(startMinutes: start, endMinutes: end);
  }

  /// Deduplicates, drops invalid entries, and sorts ascending.
  static List<TimeSlotRange> normalizeList(Iterable<TimeSlotRange> raw) {
    final seen = <String>{};
    final valid = <TimeSlotRange>[];
    for (final item in raw) {
      if (!item.hasValidRange) continue;
      if (seen.add(item.id)) {
        valid.add(item);
      }
    }
    valid.sort((a, b) {
      final startCmp = a.startMinutes.compareTo(b.startMinutes);
      return startCmp != 0 ? startCmp : a.endMinutes.compareTo(b.endMinutes);
    });
    return List<TimeSlotRange>.unmodifiable(valid);
  }

  Map<String, dynamic> toJson() => {
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
  };

  factory TimeSlotRange.fromJson(Map<String, dynamic> json) {
    final start = _safeToInt(json['startMinutes']) ?? -1;
    final end = _safeToInt(json['endMinutes']) ?? -1;
    return TimeSlotRange(startMinutes: start, endMinutes: end);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TimeSlotRange &&
        other.startMinutes == startMinutes &&
        other.endMinutes == endMinutes;
  }

  @override
  int get hashCode => Object.hash(startMinutes, endMinutes);

  @override
  String toString() => 'TimeSlotRange($startTime-$endTime)';
}

/// Column categories supported inside a [DailySchedule].
enum ScheduleColumnType {
  timeSlot,
  homework,
  routine,
  exam,
  custom;

  /// Safely decodes a persisted string name or integer index.
  static ScheduleColumnType fromStorage(Object? raw) {
    if (raw is ScheduleColumnType) return raw;
    if (raw is String) {
      final normalized = raw.trim().toLowerCase();
      for (final value in ScheduleColumnType.values) {
        if (value.name.toLowerCase() == normalized) return value;
      }
      if (normalized == 'time_slot' || normalized == 'timeslot') {
        return ScheduleColumnType.timeSlot;
      }
      return ScheduleColumnType.custom;
    }
    if (raw is num) {
      final index = raw.toInt();
      if (index >= 0 && index < ScheduleColumnType.values.length) {
        return ScheduleColumnType.values[index];
      }
    }
    return ScheduleColumnType.custom;
  }
}

/// Definition of a dynamic column inside a [DailySchedule].
class ScheduleColumn {
  const ScheduleColumn({
    required this.id,
    required this.title,
    required this.type,
    this.order = 0,
    this.colorHex = '#6366F1',
    this.isVisible = true,
  });

  final String id;
  final String title;
  final ScheduleColumnType type;
  final int order;
  final String colorHex;
  final bool isVisible;

  ScheduleColumn copyWith({
    String? id,
    String? title,
    ScheduleColumnType? type,
    int? order,
    String? colorHex,
    bool? isVisible,
  }) {
    return ScheduleColumn(
      id: id ?? this.id,
      title: title ?? this.title,
      type: type ?? this.type,
      order: order ?? this.order,
      colorHex: colorHex ?? this.colorHex,
      isVisible: isVisible ?? this.isVisible,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'type': type.name,
    'order': order,
    'colorHex': colorHex,
    'isVisible': isVisible,
  };

  factory ScheduleColumn.fromJson(Map<String, dynamic> json) {
    final rawColor = '${json['colorHex'] ?? ''}'.trim();
    return ScheduleColumn(
      id: '${json['id'] ?? ''}',
      title: '${json['title'] ?? ''}',
      type: ScheduleColumnType.fromStorage(json['type']),
      order: _safeToInt(json['order']) ?? 0,
      colorHex: rawColor.isEmpty ? '#6366F1' : rawColor,
      isVisible: json['isVisible'] != false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ScheduleColumn &&
        other.id == id &&
        other.title == title &&
        other.type == type &&
        other.order == order &&
        other.colorHex == colorHex &&
        other.isVisible == isVisible;
  }

  @override
  int get hashCode => Object.hash(id, title, type, order, colorHex, isVisible);

  @override
  String toString() =>
      'ScheduleColumn(id: $id, title: $title, type: ${type.name}, '
      'order: $order, visible: $isVisible)';
}

/// Immutable daily schedule supporting dynamic columns and study blocks.
class DailySchedule {
  DailySchedule({
    String? id,
    required DateTime date,
    List<ScheduleColumn> dynamicColumns = defaultKonkoorColumns,
    List<StudyBlock> blocks = const <StudyBlock>[],
    this.isHoliday = false,
    this.exceptionReason = '',
    this.repeatWeekly = false,
    this.updatedAt,
  }) : date = normalizeDate(date),
       id = (id == null || id.trim().isEmpty)
           ? formatDateIso(normalizeDate(date))
           : id.trim(),
       dynamicColumns = List<ScheduleColumn>.unmodifiable(dynamicColumns),
       blocks = List<StudyBlock>.unmodifiable(blocks);

  /// Standard Konkoor planner columns matching `WeeklyMapPage`.
  static const List<ScheduleColumn> defaultKonkoorColumns = <ScheduleColumn>[
    ScheduleColumn(
      id: kColumnTimeSlotId,
      title: 'بازه ساعتی',
      type: ScheduleColumnType.timeSlot,
      order: 0,
      colorHex: '#6366F1',
    ),
    ScheduleColumn(
      id: kColumnHomeworkId,
      title: 'مشق شب',
      type: ScheduleColumnType.homework,
      order: 1,
      colorHex: '#3B82F6',
    ),
    ScheduleColumn(
      id: kColumnRoutineId,
      title: 'روال روزانه',
      type: ScheduleColumnType.routine,
      order: 2,
      colorHex: '#0EA5E9',
    ),
    ScheduleColumn(
      id: kColumnExamId,
      title: 'آزمون و تحلیل',
      type: ScheduleColumnType.exam,
      order: 3,
      colorHex: '#10B981',
    ),
  ];

  /// ISO-8601 calendar date key (`yyyy-MM-dd`).
  final String id;

  /// Calendar date normalized to local `00:00:00`.
  final DateTime date;

  final List<ScheduleColumn> dynamicColumns;
  final List<StudyBlock> blocks;
  final bool isHoliday;
  final String exceptionReason;
  final bool repeatWeekly;
  final DateTime? updatedAt;

  /// Normalizes any [DateTime] to local midnight (`00:00:00`) using its Y/M/D.
  static DateTime normalizeDate(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  /// Formats [value] as ISO calendar date (`yyyy-MM-dd`).
  static String formatDateIso(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  /// Strictly parses `yyyy-MM-dd` into a normalized local [DateTime], or `null`.
  static DateTime? parseDateIso(String input) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(input.trim());
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    final month = int.tryParse(match.group(2)!);
    final day = int.tryParse(match.group(3)!);
    if (year == null || month == null || day == null) return null;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final candidate = DateTime(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  /// Strictly parses a persisted date value (`yyyy-MM-dd`, ISO-8601 timestamp,
  /// [DateTime], or finite epoch milliseconds) into a normalized local date,
  /// returning `null` for invalid calendar dates like `'2026-02-29'`.
  static DateTime? tryParseDate(Object? raw) {
    if (raw is DateTime) return normalizeDate(raw);
    if (raw is num) {
      final parsed = _safeDateTimeFromMillis(raw);
      return parsed == null ? null : normalizeDate(parsed);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(trimmed)) {
        return parseDateIso(trimmed);
      }
      final prefixMatch = RegExp(
        r'^(\d{4}-\d{2}-\d{2})[T ]',
      ).firstMatch(trimmed);
      if (prefixMatch == null || parseDateIso(prefixMatch.group(1)!) == null) {
        return null;
      }
      final parsed = DateTime.tryParse(trimmed);
      return parsed == null ? null : normalizeDate(parsed);
    }
    return null;
  }

  /// ISO calendar string (`yyyy-MM-dd`) for [date].
  String get dateIso => formatDateIso(date);

  /// Dynamic columns sorted by [ScheduleColumn.order], then [ScheduleColumn.id].
  List<ScheduleColumn> get sortedColumns {
    final copy = List<ScheduleColumn>.of(dynamicColumns)
      ..sort((a, b) {
        final orderCmp = a.order.compareTo(b.order);
        return orderCmp != 0 ? orderCmp : a.id.compareTo(b.id);
      });
    return List<ScheduleColumn>.unmodifiable(copy);
  }

  /// Blocks sorted by [StudyBlock.startMinutes], [StudyBlock.endMinutes], [StudyBlock.id].
  List<StudyBlock> get sortedBlocks {
    final copy = List<StudyBlock>.of(blocks)
      ..sort((a, b) {
        final startCmp = a.startMinutes.compareTo(b.startMinutes);
        if (startCmp != 0) return startCmp;
        final endCmp = a.endMinutes.compareTo(b.endMinutes);
        return endCmp != 0 ? endCmp : a.id.compareTo(b.id);
      });
    return List<StudyBlock>.unmodifiable(copy);
  }

  /// Sorted study blocks belonging to [columnId].
  List<StudyBlock> blocksForColumn(String columnId) =>
      List<StudyBlock>.unmodifiable(
        sortedBlocks.where((b) => b.columnId == columnId),
      );

  /// Total planned duration in minutes across valid study blocks.
  int get totalPlannedMinutes =>
      blocks.fold<int>(0, (sum, block) => sum + block.durationMinutes);

  /// Total completed duration in minutes across completed valid study blocks.
  int get totalCompletedMinutes => blocks.fold<int>(
    0,
    (sum, block) => sum + (block.isCompleted ? block.durationMinutes : 0),
  );

  /// Ratio of completed minutes to planned minutes (`0.0..1.0`).
  double get completionRate {
    final planned = totalPlannedMinutes;
    if (planned <= 0) return 0.0;
    return (totalCompletedMinutes / planned).clamp(0.0, 1.0);
  }

  /// Whether any two valid blocks within the same column overlap in time.
  ///
  /// Checking per column prevents full-day `homework`/`routine` blocks from
  /// falsely conflicting with timed `time_slot` blocks.
  bool get hasOverlap {
    final byColumn = <String, List<StudyBlock>>{};
    for (final block in sortedBlocks) {
      if (!block.hasValidRange) continue;
      (byColumn[block.columnId] ??= <StudyBlock>[]).add(block);
    }
    for (final columnBlocks in byColumn.values) {
      var maxEnd = -1;
      for (final block in columnBlocks) {
        if (block.startMinutes < maxEnd) return true;
        if (block.endMinutes > maxEnd) maxEnd = block.endMinutes;
      }
    }
    return false;
  }

  DailySchedule copyWith({
    String? id,
    DateTime? date,
    List<ScheduleColumn>? dynamicColumns,
    List<StudyBlock>? blocks,
    bool? isHoliday,
    String? exceptionReason,
    bool? repeatWeekly,
    DateTime? updatedAt,
  }) {
    return DailySchedule(
      id: id ?? this.id,
      date: date ?? this.date,
      dynamicColumns: dynamicColumns ?? this.dynamicColumns,
      blocks: blocks ?? this.blocks,
      isHoliday: isHoliday ?? this.isHoliday,
      exceptionReason: exceptionReason ?? this.exceptionReason,
      repeatWeekly: repeatWeekly ?? this.repeatWeekly,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': dateIso,
    'dynamicColumns': dynamicColumns.map((c) => c.toJson()).toList(),
    'blocks': blocks.map((b) => b.toJson()).toList(),
    'isHoliday': isHoliday,
    'exceptionReason': exceptionReason,
    'repeatWeekly': repeatWeekly,
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory DailySchedule.fromJson(Map<String, dynamic> json) {
    final rawId = '${json['id'] ?? ''}'.trim();
    final parsedDate =
        tryParseDate(json['date']) ??
        parseDateIso(rawId) ??
        DateTime(1970, 1, 1);

    final rawColumns = json['dynamicColumns'];
    List<ScheduleColumn> columns;
    if (rawColumns is List) {
      final decodedColumns = rawColumns
          .whereType<Map>()
          .map(
            (entry) =>
                ScheduleColumn.fromJson(Map<String, dynamic>.from(entry)),
          )
          .toList();
      columns = rawColumns.isNotEmpty && decodedColumns.isEmpty
          ? defaultKonkoorColumns
          : decodedColumns;
    } else {
      columns = defaultKonkoorColumns;
    }

    final rawBlocks = json['blocks'];
    final blocks = rawBlocks is List
        ? rawBlocks
              .whereType<Map>()
              .map(
                (entry) =>
                    StudyBlock.fromJson(Map<String, dynamic>.from(entry)),
              )
              .toList()
        : const <StudyBlock>[];

    final rawUpdated = json['updatedAt'];
    DateTime? updatedAt;
    if (rawUpdated is String && rawUpdated.trim().isNotEmpty) {
      updatedAt = DateTime.tryParse(rawUpdated.trim());
    } else if (rawUpdated is num) {
      updatedAt = _safeDateTimeFromMillis(rawUpdated);
    }

    final normalized = normalizeDate(parsedDate);
    return DailySchedule(
      id: rawId.isEmpty ? formatDateIso(normalized) : rawId,
      date: normalized,
      dynamicColumns: columns,
      blocks: blocks,
      isHoliday: json['isHoliday'] == true,
      exceptionReason: json['exceptionReason'] == null
          ? ''
          : '${json['exceptionReason']}',
      repeatWeekly: json['repeatWeekly'] == true,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is DailySchedule &&
        other.id == id &&
        other.date == date &&
        _listEquals(other.dynamicColumns, dynamicColumns) &&
        _listEquals(other.blocks, blocks) &&
        other.isHoliday == isHoliday &&
        other.exceptionReason == exceptionReason &&
        other.repeatWeekly == repeatWeekly &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    date,
    Object.hashAll(dynamicColumns),
    Object.hashAll(blocks),
    isHoliday,
    exceptionReason,
    repeatWeekly,
    updatedAt,
  );

  @override
  String toString() =>
      'DailySchedule(id: $id, columns: ${dynamicColumns.length}, '
      'blocks: ${blocks.length}, holiday: $isHoliday, '
      'completionRate: ${(completionRate * 100).toStringAsFixed(1)}%)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

const int _kMaxEpochMillis = 8640000000000000;

int? _safeToInt(Object? value) {
  if (value is int) return value;
  if (value is num && value.isFinite) return value.toInt();
  return null;
}

DateTime? _safeDateTimeFromMillis(num value) {
  if (!value.isFinite) return null;
  final millis = value.toInt();
  if (millis < -_kMaxEpochMillis || millis > _kMaxEpochMillis) return null;
  return DateTime.fromMillisecondsSinceEpoch(millis);
}
