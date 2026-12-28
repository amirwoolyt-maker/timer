import '../../../features/planner/weekly_map_page.dart';

/// Default column IDs aligned with [WeeklyMapPage] and `DailySchedule`.
const String kColumnTimeSlotId = 'time_slot';
const String kColumnHomeworkId = 'homework';
const String kColumnRoutineId = 'routine';
const String kColumnExamId = 'exam';

/// Immutable representation of a study time block inside a [DailySchedule].
class StudyBlock {
  StudyBlock({
    required this.id,
    required this.subjectTitle,
    required this.startMinutes,
    required this.endMinutes,
    this.isCompleted = false,
    List<String> customTags = const <String>[],
    this.columnId = kColumnTimeSlotId,
    this.iconKey = 'study',
    this.colorHex = '#6366F1',
    this.note = '',
    this.updatedAt,
  }) : customTags = List<String>.unmodifiable(normalizeTags(customTags));

  final String id;
  final String subjectTitle;

  /// Start time in minutes since midnight (`0..1439`).
  final int startMinutes;

  /// End time in minutes since midnight (`1..1440`).
  final int endMinutes;

  final bool isCompleted;
  final List<String> customTags;
  final String columnId;
  final String iconKey;
  final String colorHex;
  final String note;
  final DateTime? updatedAt;

  /// Formatted start time (`HH:mm`).
  String get startTime => formatMinutesHHmm(startMinutes);

  /// Formatted end time (`HH:mm`, `24:00` for `1440`).
  String get endTime => formatMinutesHHmm(endMinutes);

  /// Whether [startMinutes] and [endMinutes] form a valid non-empty day range.
  bool get hasValidRange =>
      startMinutes >= 0 &&
      startMinutes <= 1439 &&
      endMinutes >= 1 &&
      endMinutes <= 1440 &&
      startMinutes < endMinutes;

  /// Duration in minutes, or `0` when [hasValidRange] is `false`.
  int get durationMinutes => hasValidRange ? endMinutes - startMinutes : 0;

  /// Returns `true` if this block's time interval overlaps [other].
  ///
  /// Adjacent blocks (e.g. `08:00–10:00` and `10:00–12:00`) do not overlap.
  /// Invalid blocks never report an overlap.
  bool overlapsWith(StudyBlock other) {
    if (!hasValidRange || !other.hasValidRange) return false;
    return startMinutes < other.endMinutes && other.startMinutes < endMinutes;
  }

  /// Trims tags, drops empty strings, and removes duplicates preserving order.
  static List<String> normalizeTags(Iterable<String> rawTags) {
    final seen = <String>{};
    final result = <String>[];
    for (final tag in rawTags) {
      final cleaned = tag.trim();
      if (cleaned.isNotEmpty && seen.add(cleaned)) {
        result.add(cleaned);
      }
    }
    return result;
  }

  /// Formats minutes since midnight (`0..1440`) as `HH:mm`.
  static String formatMinutesHHmm(int minutes) {
    final clamped = minutes.clamp(0, 1440);
    if (clamped == 1440) return '24:00';
    final hours = (clamped ~/ 60).toString().padLeft(2, '0');
    final mins = (clamped % 60).toString().padLeft(2, '0');
    return '$hours:$mins';
  }

  /// Parses an `HH:mm` string (ASCII, Persian, or Arabic-Indic digits) into
  /// minutes since midnight. Returns `null` for malformed or out-of-range input.
  ///
  /// When [allowEndOfDay] is `true` (default), `'24:00'` parses to `1440`.
  static int? parseHHmmToMinutes(String input, {bool allowEndOfDay = true}) {
    final normalized = _toAsciiDigits(input.trim());
    final match = RegExp(r'^(\d{1,2}):(\d{1,2})$').firstMatch(normalized);
    if (match == null) return null;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null) return null;
    if (minute < 0 || minute > 59 || hour < 0) return null;
    if (hour == 24 && minute == 0) {
      return allowEndOfDay ? 1440 : null;
    }
    if (hour > 23) return null;
    return hour * 60 + minute;
  }

  static String _toAsciiDigits(String value) {
    final buffer = StringBuffer();
    for (final codeUnit in value.codeUnits) {
      if (codeUnit >= 0x06F0 && codeUnit <= 0x06F9) {
        // Persian digits ۰-۹
        buffer.writeCharCode(0x30 + (codeUnit - 0x06F0));
      } else if (codeUnit >= 0x0660 && codeUnit <= 0x0669) {
        // Arabic-Indic digits ٠-٩
        buffer.writeCharCode(0x30 + (codeUnit - 0x0660));
      } else {
        buffer.writeCharCode(codeUnit);
      }
    }
    return buffer.toString();
  }

  /// Converts an existing [WeeklySlot] from `WeeklyMapPage` into a [StudyBlock].
  factory StudyBlock.fromWeeklySlot(
    WeeklySlot slot, {
    String? columnId,
    bool isCompleted = false,
    List<String> customTags = const <String>[],
    DateTime? updatedAt,
  }) {
    final resolvedColumnId =
        (columnId != null && columnId.trim().isNotEmpty)
        ? columnId.trim()
        : switch (slot.slotType) {
            'routine' => kColumnRoutineId,
            'fullDay' => kColumnExamId,
            _ => kColumnTimeSlotId,
          };

    final isTimed = slot.slotType == 'timed';
    final fallbackStart = isTimed ? 8 * 60 : 0;
    final fallbackEnd = isTimed ? 10 * 60 : 1440;

    final start =
        parseHHmmToMinutes(slot.startTime, allowEndOfDay: false) ??
        fallbackStart;
    var end =
        parseHHmmToMinutes(slot.endTime, allowEndOfDay: true) ?? fallbackEnd;

    if (end <= start) {
      end = isTimed ? (start + 60).clamp(1, 1440) : 1440;
    }

    return StudyBlock(
      id: slot.id,
      subjectTitle: slot.title,
      startMinutes: start,
      endMinutes: end,
      isCompleted: isCompleted,
      customTags: customTags,
      columnId: resolvedColumnId,
      iconKey: slot.icon.trim().isEmpty ? 'study' : slot.icon,
      colorHex: slot.color.trim().isEmpty ? '#6366F1' : slot.color,
      note: slot.subtitle,
      updatedAt: updatedAt,
    );
  }

  /// Converts this [StudyBlock] back into a [WeeklySlot] for `WeeklyMapPage`.
  WeeklySlot toWeeklySlot({
    required int dayIndex,
    String? slotType,
    bool repeatWeekly = true,
  }) {
    final resolvedSlotType =
        (slotType != null && slotType.trim().isNotEmpty)
        ? slotType.trim()
        : switch (columnId) {
            kColumnRoutineId || kColumnHomeworkId => 'routine',
            kColumnExamId => 'fullDay',
            _ => 'timed',
          };

    final resolvedEnd = (resolvedSlotType != 'timed' && endMinutes >= 1440)
        ? '23:59'
        : endTime;

    return WeeklySlot(
      id: id,
      dayIndex: dayIndex.clamp(0, 6),
      slotType: resolvedSlotType,
      startTime: startTime,
      endTime: resolvedEnd,
      title: subjectTitle,
      subtitle: note,
      icon: iconKey,
      color: colorHex,
      repeatWeekly: repeatWeekly,
    );
  }

  StudyBlock copyWith({
    String? id,
    String? subjectTitle,
    int? startMinutes,
    int? endMinutes,
    bool? isCompleted,
    List<String>? customTags,
    String? columnId,
    String? iconKey,
    String? colorHex,
    String? note,
    DateTime? updatedAt,
  }) {
    return StudyBlock(
      id: id ?? this.id,
      subjectTitle: subjectTitle ?? this.subjectTitle,
      startMinutes: startMinutes ?? this.startMinutes,
      endMinutes: endMinutes ?? this.endMinutes,
      isCompleted: isCompleted ?? this.isCompleted,
      customTags: customTags ?? this.customTags,
      columnId: columnId ?? this.columnId,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'subjectTitle': subjectTitle,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'isCompleted': isCompleted,
    'customTags': customTags,
    'columnId': columnId,
    'iconKey': iconKey,
    'colorHex': colorHex,
    'note': note,
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory StudyBlock.fromJson(Map<String, dynamic> json) {
    final rawTags = json['customTags'];
    final tags = rawTags is List
        ? rawTags.whereType<String>().toList()
        : const <String>[];

    final rawUpdated = json['updatedAt'];
    DateTime? updatedAt;
    if (rawUpdated is String && rawUpdated.trim().isNotEmpty) {
      updatedAt = DateTime.tryParse(rawUpdated.trim());
    } else if (rawUpdated is num) {
      updatedAt = _safeDateTimeFromMillis(rawUpdated);
    }

    final rawColumnId = '${json['columnId'] ?? ''}'.trim();
    final rawIconKey = '${json['iconKey'] ?? ''}'.trim();
    final rawColorHex = '${json['colorHex'] ?? ''}'.trim();

    return StudyBlock(
      id: '${json['id'] ?? ''}',
      subjectTitle: '${json['subjectTitle'] ?? ''}',
      startMinutes: _safeToInt(json['startMinutes']) ?? 0,
      endMinutes: _safeToInt(json['endMinutes']) ?? 60,
      isCompleted: json['isCompleted'] == true,
      customTags: tags,
      columnId: rawColumnId.isEmpty ? kColumnTimeSlotId : rawColumnId,
      iconKey: rawIconKey.isEmpty ? 'study' : rawIconKey,
      colorHex: rawColorHex.isEmpty ? '#6366F1' : rawColorHex,
      note: json['note'] == null ? '' : '${json['note']}',
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is StudyBlock &&
        other.id == id &&
        other.subjectTitle == subjectTitle &&
        other.startMinutes == startMinutes &&
        other.endMinutes == endMinutes &&
        other.isCompleted == isCompleted &&
        _stringListEquals(other.customTags, customTags) &&
        other.columnId == columnId &&
        other.iconKey == iconKey &&
        other.colorHex == colorHex &&
        other.note == note &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    subjectTitle,
    startMinutes,
    endMinutes,
    isCompleted,
    Object.hashAll(customTags),
    columnId,
    iconKey,
    colorHex,
    note,
    updatedAt,
  );

  @override
  String toString() =>
      'StudyBlock(id: $id, subjectTitle: $subjectTitle, $startTime-$endTime, '
      'completed: $isCompleted, columnId: $columnId, tags: $customTags)';
}

bool _stringListEquals(List<String> a, List<String> b) {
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
