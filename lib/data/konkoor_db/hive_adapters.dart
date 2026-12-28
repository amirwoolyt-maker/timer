import 'dart:convert';
import 'dart:typed_data';

import 'package:hive_ce/hive_ce.dart';

import 'models/daily_schedule.dart';
import 'models/notification_settings.dart';
import 'models/study_block.dart';

/// Format sentinel identifying length-prefixed binary field maps.
const int _kLengthPrefixedMapTag = 0xFF;

const int _kValNull = 0;
const int _kValBool = 1;
const int _kValNumber = 2;
const int _kValString = 3;
const int _kValStringList = 4;
const int _kValObjectList = 5;

const int _kMaxEpochMillis = 8640000000000000;

/// Reserved Hive CE typeIds for the Konkoor planner database layer.
abstract final class KonkoorHiveTypeIds {
  static const int scheduleColumn = 10;
  static const int studyBlock = 11;
  static const int dailySchedule = 12;
  static const int notificationSettings = 13;
}

/// Registers all manual Konkoor Hive CE [TypeAdapter]s idempotently.
void registerKonkoorHiveAdapters({HiveInterface? hive}) {
  final registry = hive ?? Hive;
  if (!registry.isAdapterRegistered(KonkoorHiveTypeIds.scheduleColumn)) {
    registry.registerAdapter<ScheduleColumn>(ScheduleColumnAdapter());
  }
  if (!registry.isAdapterRegistered(KonkoorHiveTypeIds.studyBlock)) {
    registry.registerAdapter<StudyBlock>(StudyBlockAdapter());
  }
  if (!registry.isAdapterRegistered(KonkoorHiveTypeIds.dailySchedule)) {
    registry.registerAdapter<DailySchedule>(DailyScheduleAdapter());
  }
  if (!registry.isAdapterRegistered(
    KonkoorHiveTypeIds.notificationSettings,
  )) {
    registry.registerAdapter<NotificationSettings>(
      NotificationSettingsAdapter(),
    );
  }
}

/// Versioned manual adapter for [ScheduleColumn] (`typeId: 10`).
class ScheduleColumnAdapter extends TypeAdapter<ScheduleColumn> {
  static const int currentSchemaVersion = 1;
  static const Set<int> _knownKeys = <int>{0, 1, 2, 3, 4, 5, 6};

  @override
  final int typeId = KonkoorHiveTypeIds.scheduleColumn;

  @override
  ScheduleColumn read(BinaryReader reader) =>
      _scheduleColumnFromFields(_readFieldMap(reader, knownKeys: _knownKeys));

  @override
  void write(BinaryWriter writer, ScheduleColumn obj) =>
      _writeLengthPrefixedFieldMap(writer, _encodeScheduleColumnFields(obj));
}

/// Versioned manual adapter for [StudyBlock] (`typeId: 11`).
class StudyBlockAdapter extends TypeAdapter<StudyBlock> {
  static const int currentSchemaVersion = 1;
  static const Set<int> _knownKeys = <int>{
    0,
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    11,
  };

  @override
  final int typeId = KonkoorHiveTypeIds.studyBlock;

  @override
  StudyBlock read(BinaryReader reader) =>
      _studyBlockFromFields(_readFieldMap(reader, knownKeys: _knownKeys));

  @override
  void write(BinaryWriter writer, StudyBlock obj) =>
      _writeLengthPrefixedFieldMap(writer, _encodeStudyBlockFields(obj));
}

/// Versioned manual adapter for [DailySchedule] (`typeId: 12`).
class DailyScheduleAdapter extends TypeAdapter<DailySchedule> {
  static const int currentSchemaVersion = 1;
  static const Set<int> _knownKeys = <int>{0, 1, 2, 3, 4, 5, 6, 7, 8};

  @override
  final int typeId = KonkoorHiveTypeIds.dailySchedule;

  @override
  DailySchedule read(BinaryReader reader) {
    final fields = _readFieldMap(reader, knownKeys: _knownKeys);
    final rawId = _asString(fields[1]).trim();
    final parsedDate =
        DailySchedule.tryParseDate(fields[2]) ??
        DailySchedule.parseDateIso(rawId) ??
        DateTime(1970, 1, 1);
    final normalizedDate = DailySchedule.normalizeDate(parsedDate);

    final rawColumns = fields[3];
    List<ScheduleColumn> dynamicColumns;
    if (rawColumns is _RawObjectList) {
      final decoded = <ScheduleColumn>[];
      for (final itemBytes in rawColumns.items) {
        try {
          decoded.add(
            _scheduleColumnFromFields(
              _readLengthPrefixedBytes(
                itemBytes,
                knownKeys: ScheduleColumnAdapter._knownKeys,
              ),
            ),
          );
        } catch (_) {
          // Skip only the corrupted column entry.
        }
      }
      dynamicColumns = rawColumns.items.isNotEmpty && decoded.isEmpty
          ? DailySchedule.defaultKonkoorColumns
          : decoded;
    } else if (rawColumns is List) {
      final decoded = rawColumns.whereType<ScheduleColumn>().toList();
      dynamicColumns = rawColumns.isNotEmpty && decoded.isEmpty
          ? DailySchedule.defaultKonkoorColumns
          : decoded;
    } else {
      dynamicColumns = DailySchedule.defaultKonkoorColumns;
    }

    final rawBlocks = fields[4];
    final List<StudyBlock> blocks;
    if (rawBlocks is _RawObjectList) {
      final decoded = <StudyBlock>[];
      for (final itemBytes in rawBlocks.items) {
        try {
          decoded.add(
            _studyBlockFromFields(
              _readLengthPrefixedBytes(
                itemBytes,
                knownKeys: StudyBlockAdapter._knownKeys,
              ),
            ),
          );
        } catch (_) {
          // Skip only the corrupted block entry.
        }
      }
      blocks = decoded;
    } else if (rawBlocks is List) {
      blocks = rawBlocks.whereType<StudyBlock>().toList();
    } else {
      blocks = const <StudyBlock>[];
    }

    return DailySchedule(
      id: rawId.isEmpty ? DailySchedule.formatDateIso(normalizedDate) : rawId,
      date: normalizedDate,
      dynamicColumns: dynamicColumns,
      blocks: blocks,
      isHoliday: _asBool(fields[5], false),
      exceptionReason: _asString(fields[6]),
      repeatWeekly: _asBool(fields[7], false),
      updatedAt: _asDateTime(fields[8]),
    );
  }

  @override
  void write(BinaryWriter writer, DailySchedule obj) {
    _writeLengthPrefixedFieldMap(writer, <int, Uint8List>{
      0: _encodeInt(currentSchemaVersion),
      1: _encodeString(obj.id),
      2: _encodeString(obj.dateIso),
      3: _encodeObjectList(
        obj.dynamicColumns
            .map((c) => _encodeFieldMapBytes(_encodeScheduleColumnFields(c)))
            .toList(),
      ),
      4: _encodeObjectList(
        obj.blocks
            .map((b) => _encodeFieldMapBytes(_encodeStudyBlockFields(b)))
            .toList(),
      ),
      5: _encodeBool(obj.isHoliday),
      6: _encodeString(obj.exceptionReason),
      7: _encodeBool(obj.repeatWeekly),
      8: _encodeNullableString(obj.updatedAt?.toIso8601String()),
    });
  }
}

/// Versioned manual adapter for [NotificationSettings] (`typeId: 13`).
class NotificationSettingsAdapter extends TypeAdapter<NotificationSettings> {
  static const int currentSchemaVersion = 1;
  static const Set<int> _knownKeys = <int>{
    0,
    1,
    2,
    3,
    4,
    5,
    6,
    7,
    8,
    9,
    10,
    11,
    12,
    13,
    14,
    15,
    16,
  };

  @override
  final int typeId = KonkoorHiveTypeIds.notificationSettings;

  @override
  NotificationSettings read(BinaryReader reader) {
    final fields = _readFieldMap(reader, knownKeys: _knownKeys);
    return NotificationSettings(
      studyBlockRemindersEnabled: _asBool(fields[1], true),
      breakRemindersEnabled: _asBool(fields[2], true),
      dailySummaryEnabled: _asBool(fields[3], true),
      soundEnabled: _asBool(fields[4], true),
      vibrationEnabled: _asBool(fields[5], true),
      dndFocusModeEnabled: _asBool(fields[6], false),
      reminderMinutesBefore: _asInt(fields[7], 10).clamp(0, 180),
      shortBreakMinutes: _asInt(fields[8], 10).clamp(1, 120),
      longBreakMinutes: _asInt(fields[9], 25).clamp(1, 240),
      sessionsBeforeLongBreak: _asInt(fields[10], 4).clamp(1, 20),
      dailySummaryHour: _asInt(fields[11], 21).clamp(0, 23),
      dailySummaryMinute: _asInt(fields[12], 0).clamp(0, 59),
      quietHoursEnabled: _asBool(fields[13], false),
      quietStartMinutes: _asInt(fields[14], 23 * 60).clamp(0, 1439),
      quietEndMinutes: _asInt(fields[15], 7 * 60).clamp(0, 1440),
      updatedAt: _asDateTime(fields[16]),
    );
  }

  @override
  void write(BinaryWriter writer, NotificationSettings obj) {
    _writeLengthPrefixedFieldMap(writer, <int, Uint8List>{
      0: _encodeInt(currentSchemaVersion),
      1: _encodeBool(obj.studyBlockRemindersEnabled),
      2: _encodeBool(obj.breakRemindersEnabled),
      3: _encodeBool(obj.dailySummaryEnabled),
      4: _encodeBool(obj.soundEnabled),
      5: _encodeBool(obj.vibrationEnabled),
      6: _encodeBool(obj.dndFocusModeEnabled),
      7: _encodeInt(obj.reminderMinutesBefore),
      8: _encodeInt(obj.shortBreakMinutes),
      9: _encodeInt(obj.longBreakMinutes),
      10: _encodeInt(obj.sessionsBeforeLongBreak),
      11: _encodeInt(obj.dailySummaryHour),
      12: _encodeInt(obj.dailySummaryMinute),
      13: _encodeBool(obj.quietHoursEnabled),
      14: _encodeInt(obj.quietStartMinutes),
      15: _encodeInt(obj.quietEndMinutes),
      16: _encodeNullableString(obj.updatedAt?.toIso8601String()),
    });
  }
}

Map<int, Uint8List> _encodeScheduleColumnFields(ScheduleColumn obj) =>
    <int, Uint8List>{
      0: _encodeInt(ScheduleColumnAdapter.currentSchemaVersion),
      1: _encodeString(obj.id),
      2: _encodeString(obj.title),
      3: _encodeString(obj.type.name),
      4: _encodeInt(obj.order),
      5: _encodeString(obj.colorHex),
      6: _encodeBool(obj.isVisible),
    };

ScheduleColumn _scheduleColumnFromFields(Map<int, dynamic> fields) {
  final rawColor = _asString(fields[5]).trim();
  return ScheduleColumn(
    id: _asString(fields[1]),
    title: _asString(fields[2]),
    type: ScheduleColumnType.fromStorage(fields[3]),
    order: _asInt(fields[4], 0),
    colorHex: rawColor.isEmpty ? '#6366F1' : rawColor,
    isVisible: _asBool(fields[6], true),
  );
}

Map<int, Uint8List> _encodeStudyBlockFields(StudyBlock obj) => <int, Uint8List>{
  0: _encodeInt(StudyBlockAdapter.currentSchemaVersion),
  1: _encodeString(obj.id),
  2: _encodeString(obj.subjectTitle),
  3: _encodeInt(obj.startMinutes),
  4: _encodeInt(obj.endMinutes),
  5: _encodeBool(obj.isCompleted),
  6: _encodeStringList(obj.customTags),
  7: _encodeString(obj.columnId),
  8: _encodeString(obj.iconKey),
  9: _encodeString(obj.colorHex),
  10: _encodeString(obj.note),
  11: _encodeNullableString(obj.updatedAt?.toIso8601String()),
};

StudyBlock _studyBlockFromFields(Map<int, dynamic> fields) {
  final rawColumnId = _asString(fields[7]).trim();
  final rawIconKey = _asString(fields[8]).trim();
  final rawColorHex = _asString(fields[9]).trim();
  return StudyBlock(
    id: _asString(fields[1]),
    subjectTitle: _asString(fields[2]),
    startMinutes: _asInt(fields[3], 0),
    endMinutes: _asInt(fields[4], 60),
    isCompleted: _asBool(fields[5], false),
    customTags: _asStringList(fields[6]),
    columnId: rawColumnId.isEmpty ? kColumnTimeSlotId : rawColumnId,
    iconKey: rawIconKey.isEmpty ? 'study' : rawIconKey,
    colorHex: rawColorHex.isEmpty ? '#6366F1' : rawColorHex,
    note: _asString(fields[10]),
    updatedAt: _asDateTime(fields[11]),
  );
}

final class _RawObjectList {
  const _RawObjectList(this.items);
  final List<Uint8List> items;
}

void _writeLengthPrefixedFieldMap(
  BinaryWriter writer,
  Map<int, Uint8List> fields,
) {
  writer
    ..writeByte(_kLengthPrefixedMapTag)
    ..writeByte(fields.length);
  for (final entry in fields.entries) {
    writer
      ..writeByte(entry.key)
      ..writeUint32(entry.value.length)
      ..writeByteList(entry.value, writeLength: false);
  }
}

Uint8List _encodeFieldMapBytes(Map<int, Uint8List> fields) {
  final builder = BytesBuilder(copy: false)
    ..addByte(_kLengthPrefixedMapTag)
    ..addByte(fields.length);
  for (final entry in fields.entries) {
    builder
      ..addByte(entry.key)
      ..add(_uint32Bytes(entry.value.length))
      ..add(entry.value);
  }
  return builder.takeBytes();
}

Uint8List _encodeNull() => Uint8List.fromList(const <int>[_kValNull]);

Uint8List _encodeBool(bool value) =>
    Uint8List.fromList(<int>[_kValBool, value ? 1 : 0]);

Uint8List _encodeInt(int value) {
  final data = ByteData(9)
    ..setUint8(0, _kValNumber)
    // Use IEEE-754 float64 for JS/Wasm compatibility (setInt64 fails on web).
    ..setFloat64(1, value.toDouble(), Endian.little);
  return data.buffer.asUint8List();
}

Uint8List _encodeString(String value) {
  final utf8Bytes = utf8.encode(value);
  final builder = BytesBuilder(copy: false)
    ..addByte(_kValString)
    ..add(_uint32Bytes(utf8Bytes.length))
    ..add(utf8Bytes);
  return builder.takeBytes();
}

Uint8List _encodeNullableString(String? value) =>
    value == null ? _encodeNull() : _encodeString(value);

Uint8List _encodeStringList(List<String> values) {
  final builder = BytesBuilder(copy: false)
    ..addByte(_kValStringList)
    ..add(_uint32Bytes(values.length));
  for (final value in values) {
    final utf8Bytes = utf8.encode(value);
    builder
      ..add(_uint32Bytes(utf8Bytes.length))
      ..add(utf8Bytes);
  }
  return builder.takeBytes();
}

Uint8List _encodeObjectList(List<Uint8List> items) {
  final builder = BytesBuilder(copy: false)
    ..addByte(_kValObjectList)
    ..add(_uint32Bytes(items.length));
  for (final item in items) {
    builder
      ..add(_uint32Bytes(item.length))
      ..add(item);
  }
  return builder.takeBytes();
}

Uint8List _uint32Bytes(int value) {
  final data = ByteData(4)..setUint32(0, value, Endian.little);
  return data.buffer.asUint8List();
}

Map<int, dynamic> _readFieldMap(
  BinaryReader reader, {
  required Set<int> knownKeys,
}) {
  if (reader.availableBytes <= 0) return const <int, dynamic>{};
  final header = reader.readByte();
  if (header == _kLengthPrefixedMapTag) {
    if (reader.availableBytes <= 0) return const <int, dynamic>{};
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{};
    for (var i = 0; i < numOfFields; i++) {
      if (reader.availableBytes < 5) break;
      final key = reader.readByte();
      final byteLen = reader.readUint32();
      if (byteLen > reader.availableBytes) break;
      final valueBytes = reader.readByteList(byteLen);
      if (!knownKeys.contains(key)) continue;
      try {
        fields[key] = _decodeFieldValue(valueBytes);
      } catch (_) {
        // Leave only this corrupt field at its default value so sibling
        // fields and nested list items continue decoding cleanly.
      }
    }
    return fields;
  }

  // Legacy v1 un-prefixed field map compatibility.
  final numOfFields = header;
  final fields = <int, dynamic>{};
  for (var i = 0; i < numOfFields; i++) {
    if (reader.availableBytes <= 0) break;
    final key = reader.readByte();
    if (reader.availableBytes <= 0) break;
    try {
      fields[key] = reader.read();
    } catch (_) {
      break;
    }
  }
  return fields;
}

Map<int, dynamic> _readLengthPrefixedBytes(
  Uint8List bytes, {
  required Set<int> knownKeys,
}) {
  if (bytes.length < 2 || bytes[0] != _kLengthPrefixedMapTag) {
    throw const FormatException('Invalid length-prefixed object header.');
  }
  final view = ByteData.sublistView(bytes);
  final numOfFields = bytes[1];
  var offset = 2;
  final fields = <int, dynamic>{};
  for (var i = 0; i < numOfFields; i++) {
    if (offset + 5 > bytes.length) break;
    final key = bytes[offset++];
    final byteLen = view.getUint32(offset, Endian.little);
    offset += 4;
    if (byteLen > bytes.length - offset) break;
    final valueBytes = Uint8List.sublistView(bytes, offset, offset + byteLen);
    offset += byteLen;
    if (!knownKeys.contains(key)) continue;
    try {
      fields[key] = _decodeFieldValue(valueBytes);
    } catch (_) {
      // Leave only this corrupt field at its default value.
    }
  }
  return fields;
}

dynamic _decodeFieldValue(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final view = ByteData.sublistView(bytes);
  final tag = bytes[0];
  switch (tag) {
    case _kValNull:
      return null;
    case _kValBool:
      if (bytes.length < 2) throw const FormatException('Truncated bool.');
      return bytes[1] != 0;
    case _kValNumber:
      if (bytes.length < 9) throw const FormatException('Truncated number.');
      return view.getFloat64(1, Endian.little);
    case _kValString:
      if (bytes.length < 5) throw const FormatException('Truncated string.');
      final strLen = view.getUint32(1, Endian.little);
      if (strLen > bytes.length - 5) {
        throw const FormatException('Truncated string payload.');
      }
      return utf8.decode(Uint8List.sublistView(bytes, 5, 5 + strLen));
    case _kValStringList:
      if (bytes.length < 5) {
        throw const FormatException('Truncated string list.');
      }
      final count = view.getUint32(1, Endian.little);
      var offset = 5;
      final result = <String>[];
      for (var i = 0; i < count; i++) {
        if (offset + 4 > bytes.length) break;
        final strLen = view.getUint32(offset, Endian.little);
        offset += 4;
        if (strLen > bytes.length - offset) break;
        result.add(
          utf8.decode(Uint8List.sublistView(bytes, offset, offset + strLen)),
        );
        offset += strLen;
      }
      return result;
    case _kValObjectList:
      if (bytes.length < 5) {
        throw const FormatException('Truncated object list.');
      }
      final count = view.getUint32(1, Endian.little);
      var offset = 5;
      final items = <Uint8List>[];
      for (var i = 0; i < count; i++) {
        if (offset + 4 > bytes.length) break;
        final itemLen = view.getUint32(offset, Endian.little);
        offset += 4;
        if (itemLen > bytes.length - offset) break;
        items.add(Uint8List.sublistView(bytes, offset, offset + itemLen));
        offset += itemLen;
      }
      return _RawObjectList(items);
    default:
      throw FormatException('Unknown field value tag: $tag');
  }
}

String _asString(Object? value) {
  if (value == null) return '';
  if (value is String) return value;
  return '$value';
}

int _asInt(Object? value, int fallback) {
  if (value is int) return value;
  if (value is num && value.isFinite) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

bool _asBool(Object? value, bool fallback) {
  if (value is bool) return value;
  return fallback;
}

List<String> _asStringList(Object? value) {
  if (value is! List) return const <String>[];
  final result = <String>[];
  for (final item in value) {
    if (item is String) result.add(item);
  }
  return result;
}

DateTime? _asDateTime(Object? value) {
  if (value is DateTime) return value;
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value.trim());
  }
  if (value is num && value.isFinite) {
    final millis = value.toInt();
    if (millis >= -_kMaxEpochMillis && millis <= _kMaxEpochMillis) {
      return DateTime.fromMillisecondsSinceEpoch(millis);
    }
  }
  return null;
}
