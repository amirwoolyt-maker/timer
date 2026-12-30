import 'dart:async';
import 'dart:convert';

import 'package:hive_ce/hive_ce.dart';

import 'konkoor_database.dart';
import 'models/daily_schedule.dart';
import 'models/notification_settings.dart';
import 'models/study_block.dart';

/// Repository over [KonkoorDatabase] for daily schedules, study blocks,
/// dynamic columns, notification preferences, and JSON backup/restore.
class KonkoorPlannerRepository {
  KonkoorPlannerRepository(this._database, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const int exportSchemaVersion = 1;

  final KonkoorDatabase _database;
  final DateTime Function() _clock;

  /// Returns the persisted [DailySchedule] for [dateIso] (`yyyy-MM-dd`), or
  /// `null` if none exists.
  DailySchedule? getSchedule(String dateIso) {
    final key = dateIso.trim();
    if (key.isEmpty) return null;
    return _database.dailySchedulesBox.get(key);
  }

  /// Returns all persisted schedules sorted ascending by [DailySchedule.id].
  List<DailySchedule> getAllSchedules() {
    final schedules = _database.dailySchedulesBox.values.toList()
      ..sort((a, b) => a.id.compareTo(b.id));
    return List<DailySchedule>.unmodifiable(schedules);
  }

  /// Returns persisted schedules falling within the 7 consecutive days
  /// starting at [weekStart], sorted ascending by [DailySchedule.id].
  List<DailySchedule> getWeek(DateTime weekStart) {
    final keys = _weekKeys(weekStart);
    final schedules = <DailySchedule>[];
    for (final key in keys) {
      final schedule = _database.dailySchedulesBox.get(key);
      if (schedule != null) schedules.add(schedule);
    }
    return List<DailySchedule>.unmodifiable(schedules);
  }

  /// Emits the current schedule for [dateIso] immediately, then re-emits on
  /// every subsequent change or deletion of that key.
  Stream<DailySchedule?> watchSchedule(String dateIso) {
    final key = dateIso.trim();
    if (key.isEmpty) {
      return _database.isOpen
          ? Stream<DailySchedule?>.value(null)
          : const Stream<DailySchedule?>.empty();
    }
    return _watchBox<DailySchedule?>(
      openEvents: () => _database.dailySchedulesBox.watch(key: key),
      readCurrent: () => getSchedule(key),
    );
  }

  /// Emits all persisted schedules sorted ascending by [DailySchedule.id]
  /// immediately, then re-emits whenever any schedule changes or is deleted.
  Stream<List<DailySchedule>> watchAllSchedules() {
    return _watchBox<List<DailySchedule>>(
      openEvents: () => _database.dailySchedulesBox.watch(),
      readCurrent: getAllSchedules,
    );
  }

  /// Emits persisted schedules in the 7-day range starting at [weekStart]
  /// immediately, then re-emits whenever any day key in that range changes.
  ///
  /// Only saved schedules are included in the emitted list (days without a
  /// stored record are omitted).
  Stream<List<DailySchedule>> watchWeek(DateTime weekStart) {
    final keySet = _weekKeys(weekStart).toSet();
    return _watchBox<List<DailySchedule>>(
      openEvents: () => _database.dailySchedulesBox.watch(),
      readCurrent: () => getWeek(weekStart),
      shouldEmit: (event) => keySet.contains(event.key),
    );
  }

  /// Persists [schedule] under its ISO key and stamps `updatedAt`.
  Future<DailySchedule> upsertSchedule(DailySchedule schedule) =>
      _putSchedule(schedule, _clock());

  /// Persists many [schedules] atomically with a single box flush.
  Future<void> upsertSchedules(Iterable<DailySchedule> schedules) async {
    final now = _clock();
    final map = <String, DailySchedule>{};
    for (final schedule in schedules) {
      final key = _requireValidDateIso(schedule.id);
      map[key] = schedule.copyWith(id: key, updatedAt: now);
    }
    if (map.isEmpty) return;
    await _database.dailySchedulesBox.putAll(map);
    await _database.dailySchedulesBox.flush();
  }

  /// Replaces schedules cleanly inside Hive and writes [schedules] with a single flush.
  Future<void> replaceAllSchedules(Iterable<DailySchedule> schedules) async {
    final now = _clock();
    final map = <String, DailySchedule>{};
    for (final schedule in schedules) {
      final key = _requireValidDateIso(schedule.id);
      map[key] = schedule.copyWith(id: key, updatedAt: now);
    }
    await _database.dailySchedulesBox.clear();
    if (map.isNotEmpty) {
      await _database.dailySchedulesBox.putAll(map);
    }
    await _database.dailySchedulesBox.flush();
  }

  Future<DailySchedule> _putSchedule(
    DailySchedule schedule,
    DateTime timestamp,
  ) async {
    final stamped = schedule.copyWith(updatedAt: timestamp);
    await _database.dailySchedulesBox.put(stamped.id, stamped);
    await _database.dailySchedulesBox.flush();
    return stamped;
  }

  /// Deletes the schedule stored under [dateIso], if present.
  Future<void> deleteSchedule(String dateIso) async {
    final key = dateIso.trim();
    if (key.isEmpty) return;
    await _database.dailySchedulesBox.delete(key);
    await _database.dailySchedulesBox.flush();
  }

  /// Adds or replaces [block] inside the schedule for [dateIso].
  ///
  /// Creates a schedule with [DailySchedule.defaultKonkoorColumns] if none
  /// exists yet for that valid ISO date.
  Future<DailySchedule> upsertBlock(String dateIso, StudyBlock block) async {
    final key = _requireValidDateIso(dateIso);
    if (block.id.trim().isEmpty) {
      throw ArgumentError.value(
        block.id,
        'block.id',
        'Expected a non-empty study block id.',
      );
    }
    final now = _clock();
    final existing =
        getSchedule(key) ??
        DailySchedule(
          id: key,
          date: DailySchedule.parseDateIso(key)!,
          updatedAt: now,
        );
    final stampedBlock = block.copyWith(updatedAt: now);
    final nextBlocks = List<StudyBlock>.of(existing.blocks);
    final index = nextBlocks.indexWhere((b) => b.id == stampedBlock.id);
    if (index >= 0) {
      nextBlocks[index] = stampedBlock;
    } else {
      nextBlocks.add(stampedBlock);
    }
    return _putSchedule(existing.copyWith(blocks: nextBlocks), now);
  }

  /// Toggles [StudyBlock.isCompleted] for [blockId] inside [dateIso].
  ///
  /// Returns `null` if the schedule or block does not exist.
  Future<DailySchedule?> toggleBlockCompletion(
    String dateIso,
    String blockId,
  ) async {
    final existing = getSchedule(dateIso);
    if (existing == null) return null;
    final index = existing.blocks.indexWhere((b) => b.id == blockId);
    if (index < 0) return null;
    final now = _clock();
    final nextBlocks = List<StudyBlock>.of(existing.blocks);
    final current = nextBlocks[index];
    nextBlocks[index] = current.copyWith(
      isCompleted: !current.isCompleted,
      updatedAt: now,
    );
    return _putSchedule(existing.copyWith(blocks: nextBlocks), now);
  }

  /// Deletes [blockId] from the schedule for [dateIso].
  ///
  /// Returns `null` if the schedule does not exist. Returns the unchanged
  /// schedule without writing if [blockId] is not present.
  Future<DailySchedule?> deleteBlock(String dateIso, String blockId) async {
    final existing = getSchedule(dateIso);
    if (existing == null) return null;
    final nextBlocks = existing.blocks.where((b) => b.id != blockId).toList();
    if (nextBlocks.length == existing.blocks.length) return existing;
    return upsertSchedule(existing.copyWith(blocks: nextBlocks));
  }

  /// Adds or replaces a dynamic [column] inside the schedule for [dateIso].
  ///
  /// Creates a schedule with [DailySchedule.defaultKonkoorColumns] if none
  /// exists yet for that valid ISO date.
  Future<DailySchedule> upsertColumn(
    String dateIso,
    ScheduleColumn column,
  ) async {
    final key = _requireValidDateIso(dateIso);
    if (column.id.trim().isEmpty) {
      throw ArgumentError.value(
        column.id,
        'column.id',
        'Expected a non-empty schedule column id.',
      );
    }
    final now = _clock();
    final existing =
        getSchedule(key) ??
        DailySchedule(
          id: key,
          date: DailySchedule.parseDateIso(key)!,
          updatedAt: now,
        );
    final nextColumns = List<ScheduleColumn>.of(existing.dynamicColumns);
    final index = nextColumns.indexWhere((c) => c.id == column.id);
    if (index >= 0) {
      nextColumns[index] = column;
    } else {
      nextColumns.add(column);
    }
    return _putSchedule(existing.copyWith(dynamicColumns: nextColumns), now);
  }

  /// Removes [columnId] from the schedule for [dateIso].
  ///
  /// When [removeBlocks] is `true`, blocks belonging to [columnId] are also
  /// removed; otherwise they are preserved. Returns `null` if the schedule
  /// does not exist.
  Future<DailySchedule?> removeColumn(
    String dateIso,
    String columnId, {
    bool removeBlocks = false,
  }) async {
    final existing = getSchedule(dateIso);
    if (existing == null) return null;
    final nextColumns = existing.dynamicColumns
        .where((c) => c.id != columnId)
        .toList();
    final nextBlocks = removeBlocks
        ? existing.blocks.where((b) => b.columnId != columnId).toList()
        : existing.blocks;
    if (nextColumns.length == existing.dynamicColumns.length &&
        nextBlocks.length == existing.blocks.length) {
      return existing;
    }
    return upsertSchedule(
      existing.copyWith(dynamicColumns: nextColumns, blocks: nextBlocks),
    );
  }

  /// Returns persisted [NotificationSettings], or defaults when none are saved.
  NotificationSettings getNotificationSettings() =>
      _database.notificationSettingsBox.get(
        KonkoorDatabase.notificationSettingsKey,
      ) ??
      const NotificationSettings();

  /// Emits the current [NotificationSettings] immediately, then re-emits on
  /// every subsequent update or clear.
  Stream<NotificationSettings> watchNotificationSettings() {
    return _watchBox<NotificationSettings>(
      openEvents: () => _database.notificationSettingsBox.watch(
        key: KonkoorDatabase.notificationSettingsKey,
      ),
      readCurrent: getNotificationSettings,
    );
  }

  /// Persists [settings] and stamps `updatedAt`.
  Future<NotificationSettings> saveNotificationSettings(
    NotificationSettings settings,
  ) async {
    final stamped = settings.copyWith(updatedAt: _clock());
    await _database.notificationSettingsBox.put(
      KonkoorDatabase.notificationSettingsKey,
      stamped,
    );
    await _database.notificationSettingsBox.flush();
    return stamped;
  }

  /// Flips [toggle] (or sets it to [value] when provided) and persists.
  Future<NotificationSettings> toggleNotificationFlag(
    NotificationToggle toggle, [
    bool? value,
  ]) async {
    final current = getNotificationSettings();
    final nextValue = value ?? !current.valueOf(toggle);
    return saveNotificationSettings(current.withToggle(toggle, nextValue));
  }

  /// Returns persisted custom hourly interval rows, or `null` when defaults
  /// should be used.
  List<TimeSlotRange>? getCustomTimeIntervals() {
    final raw = _database.plannerMetaBox.get(
      KonkoorDatabase.customTimeIntervalsKey,
    );
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final parsed = decoded
          .whereType<Map>()
          .map(
            (entry) =>
                TimeSlotRange.fromJson(Map<String, dynamic>.from(entry)),
          )
          .toList();
      return TimeSlotRange.normalizeList(parsed);
    } catch (_) {
      return null;
    }
  }

  /// Returns active hourly interval rows (custom if configured, else defaults).
  List<TimeSlotRange> getEffectiveTimeIntervals() =>
      getCustomTimeIntervals() ?? TimeSlotRange.defaults;

  /// Emits the active hourly interval rows immediately and on every update.
  Stream<List<TimeSlotRange>> watchTimeIntervals() {
    return _watchBox<List<TimeSlotRange>>(
      openEvents: () => _database.plannerMetaBox.watch(
        key: KonkoorDatabase.customTimeIntervalsKey,
      ),
      readCurrent: getEffectiveTimeIntervals,
    );
  }

  /// Persists normalized custom hourly [intervals] in Hive.
  Future<List<TimeSlotRange>> saveTimeIntervals(
    Iterable<TimeSlotRange> intervals,
  ) async {
    final normalized = TimeSlotRange.normalizeList(intervals);
    await _database.plannerMetaBox.put(
      KonkoorDatabase.customTimeIntervalsKey,
      jsonEncode(normalized.map((e) => e.toJson()).toList()),
    );
    await _database.plannerMetaBox.flush();
    return normalized;
  }

  /// Adds [interval] to the persisted hourly interval rows.
  Future<List<TimeSlotRange>> addTimeInterval(TimeSlotRange interval) async {
    if (!interval.hasValidRange) {
      throw ArgumentError.value(
        interval,
        'interval',
        'Expected a valid time range with startMinutes < endMinutes.',
      );
    }
    final current = getEffectiveTimeIntervals();
    return saveTimeIntervals(<TimeSlotRange>[...current, interval]);
  }

  /// Removes the interval with [intervalId] from the persisted interval rows.
  Future<List<TimeSlotRange>> removeTimeInterval(String intervalId) async {
    final current = getEffectiveTimeIntervals();
    final next = current.where((item) => item.id != intervalId).toList();
    return saveTimeIntervals(next);
  }

  /// Clears custom hourly interval rows so defaults apply again.
  Future<void> resetTimeIntervals() async {
    await _database.plannerMetaBox.delete(
      KonkoorDatabase.customTimeIntervalsKey,
    );
    await _database.plannerMetaBox.flush();
  }

  /// Returns persisted default planner columns for unsaved days, or `null`.
  List<ScheduleColumn>? getDefaultColumns() {
    final raw = _database.plannerMetaBox.get(KonkoorDatabase.defaultColumnsKey);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      final parsed = decoded
          .whereType<Map>()
          .map(
            (entry) =>
                ScheduleColumn.fromJson(Map<String, dynamic>.from(entry)),
          )
          .where((col) => col.id.trim().isNotEmpty)
          .toList();
      return List<ScheduleColumn>.unmodifiable(parsed);
    } catch (_) {
      return null;
    }
  }

  /// Returns effective default columns for unsaved days.
  List<ScheduleColumn> getEffectiveDefaultColumns() =>
      getDefaultColumns() ?? DailySchedule.defaultKonkoorColumns;

  /// Emits effective default columns immediately and on every update.
  Stream<List<ScheduleColumn>> watchDefaultColumns() {
    return _watchBox<List<ScheduleColumn>>(
      openEvents: () => _database.plannerMetaBox.watch(
        key: KonkoorDatabase.defaultColumnsKey,
      ),
      readCurrent: getEffectiveDefaultColumns,
    );
  }

  /// Persists default planner [columns] used for days without a custom record.
  Future<List<ScheduleColumn>> saveDefaultColumns(
    Iterable<ScheduleColumn> columns,
  ) async {
    final clean = columns.where((col) => col.id.trim().isNotEmpty).toList();
    await _database.plannerMetaBox.put(
      KonkoorDatabase.defaultColumnsKey,
      jsonEncode(clean.map((c) => c.toJson()).toList()),
    );
    await _database.plannerMetaBox.flush();
    return List<ScheduleColumn>.unmodifiable(clean);
  }

  /// Resets default planner columns back to [DailySchedule.defaultKonkoorColumns].
  Future<void> resetDefaultColumns() async {
    await _database.plannerMetaBox.delete(KonkoorDatabase.defaultColumnsKey);
    await _database.plannerMetaBox.flush();
  }

  /// Returns per-block exception reasons keyed by `dateIso -> (blockId -> reason)`.
  Map<String, Map<String, String>> getBlockExceptions() {
    final raw = _database.plannerMetaBox.get(
      KonkoorDatabase.blockExceptionsKey,
    );
    if (raw == null || raw.trim().isEmpty) {
      return const <String, Map<String, String>>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const <String, Map<String, String>>{};
      final result = <String, Map<String, String>>{};
      decoded.forEach((dateKey, value) {
        if (dateKey is! String || value is! Map) return;
        final inner = <String, String>{};
        value.forEach((blockId, reason) {
          if (blockId is String && blockId.trim().isNotEmpty) {
            inner[blockId] = reason == null ? '' : '$reason';
          }
        });
        if (inner.isNotEmpty) {
          result[dateKey] = Map<String, String>.unmodifiable(inner);
        }
      });
      return Map<String, Map<String, String>>.unmodifiable(result);
    } catch (_) {
      return const <String, Map<String, String>>{};
    }
  }

  /// Emits per-block exception map immediately and on every update.
  Stream<Map<String, Map<String, String>>> watchBlockExceptions() {
    return _watchBox<Map<String, Map<String, String>>>(
      openEvents: () => _database.plannerMetaBox.watch(
        key: KonkoorDatabase.blockExceptionsKey,
      ),
      readCurrent: getBlockExceptions,
    );
  }

  /// Sets or clears a per-block exception for [blockId] on [dateIso].
  Future<void> setBlockException(
    String dateIso,
    String blockId, {
    String? reason,
  }) async {
    final key = _requireValidDateIso(dateIso);
    final trimmedBlockId = blockId.trim();
    if (trimmedBlockId.isEmpty) return;
    final mutable = <String, Map<String, String>>{
      for (final entry in getBlockExceptions().entries)
        entry.key: Map<String, String>.of(entry.value),
    };
    if (reason == null) {
      final dayMap = mutable[key];
      if (dayMap == null || !dayMap.containsKey(trimmedBlockId)) return;
      dayMap.remove(trimmedBlockId);
      if (dayMap.isEmpty) mutable.remove(key);
    } else {
      (mutable[key] ??= <String, String>{})[trimmedBlockId] = reason.trim();
    }
    await _saveBlockExceptions(mutable);
  }

  /// Removes all exceptions referencing [blockId] across every date.
  Future<void> removeBlockExceptionsForBlock(String blockId) async {
    final trimmedBlockId = blockId.trim();
    if (trimmedBlockId.isEmpty) return;
    final current = getBlockExceptions();
    var changed = false;
    final mutable = <String, Map<String, String>>{};
    for (final entry in current.entries) {
      final inner = Map<String, String>.of(entry.value);
      if (inner.remove(trimmedBlockId) != null) {
        changed = true;
      }
      if (inner.isNotEmpty) {
        mutable[entry.key] = inner;
      }
    }
    if (!changed) return;
    await _saveBlockExceptions(mutable);
  }

  Future<void> _saveBlockExceptions(
    Map<String, Map<String, String>> data,
  ) async {
    if (data.isEmpty) {
      await _database.plannerMetaBox.delete(KonkoorDatabase.blockExceptionsKey);
    } else {
      await _database.plannerMetaBox.put(
        KonkoorDatabase.blockExceptionsKey,
        jsonEncode(data),
      );
    }
    await _database.plannerMetaBox.flush();
  }

  /// Whether one-time legacy Drift `weekly.slots` migration has already run.
  bool get isLegacyDriftMigrated =>
      _database.plannerMetaBox.get(KonkoorDatabase.legacyDriftMigratedKey) ==
      'true';

  /// Marks one-time legacy Drift migration as completed.
  Future<void> markLegacyDriftMigrated() async {
    await _database.plannerMetaBox.put(
      KonkoorDatabase.legacyDriftMigratedKey,
      'true',
    );
    await _database.plannerMetaBox.flush();
  }

  /// Exports all schedules and notification settings as a JSON-encodable map.
  Map<String, dynamic> exportJson() {
    final customIntervals = getCustomTimeIntervals();
    final customColumns = getDefaultColumns();
    final blockExceptions = getBlockExceptions();
    return <String, dynamic>{
      'schemaVersion': exportSchemaVersion,
      'exportedAt': _clock().toIso8601String(),
      'dailySchedules': getAllSchedules().map((s) => s.toJson()).toList(),
      'notificationSettings': getNotificationSettings().toJson(),
      if (customIntervals != null)
        'timeIntervals': customIntervals.map((i) => i.toJson()).toList(),
      if (customColumns != null)
        'defaultColumns': customColumns.map((c) => c.toJson()).toList(),
      if (blockExceptions.isNotEmpty) 'blockExceptions': blockExceptions,
    };
  }

  /// Imports schedules and notification settings from an [exportJson] map.
  ///
  /// Entries in `dailySchedules` that lack both a valid `date` and a valid ISO
  /// `id` are skipped so corrupt objects never create bogus `1970-01-01` rows.
  /// When [replaceExisting] is `true`, existing schedules are cleared only if
  /// `dailySchedules` is a valid [List] (parsed before clearing), and an
  /// explicit `'notificationSettings': null` resets settings to defaults.
  Future<void> importJson(
    Map<String, dynamic> payload, {
    bool replaceExisting = false,
  }) async {
    final rawSchedules = payload['dailySchedules'];
    final hasValidSchedulesList = rawSchedules is List;
    final toPut = <String, DailySchedule>{};
    if (hasValidSchedulesList) {
      for (final entry in rawSchedules) {
        if (entry is! Map) continue;
        final map = Map<String, dynamic>.from(entry);
        final rawId = '${map['id'] ?? ''}'.trim();
        final hasValidDate = DailySchedule.tryParseDate(map['date']) != null;
        final hasValidIsoId = DailySchedule.parseDateIso(rawId) != null;
        if (!hasValidDate && !hasValidIsoId) continue;
        final schedule = DailySchedule.fromJson(map);
        toPut[schedule.id] = schedule;
      }
    }

    final hasSettingsKey = payload.containsKey('notificationSettings');
    final rawSettings = payload['notificationSettings'];
    final parsedSettings = rawSettings is Map
        ? NotificationSettings.fromJson(Map<String, dynamic>.from(rawSettings))
        : null;

    if (hasValidSchedulesList) {
      if (replaceExisting) {
        await _database.dailySchedulesBox.clear();
      }
      if (toPut.isNotEmpty) {
        await _database.dailySchedulesBox.putAll(toPut);
      }
      await _database.dailySchedulesBox.flush();
    }

    if (parsedSettings != null) {
      await _database.notificationSettingsBox.put(
        KonkoorDatabase.notificationSettingsKey,
        parsedSettings,
      );
      await _database.notificationSettingsBox.flush();
    } else if (replaceExisting && hasSettingsKey && rawSettings == null) {
      await _database.notificationSettingsBox.delete(
        KonkoorDatabase.notificationSettingsKey,
      );
      await _database.notificationSettingsBox.flush();
    }

    final hasIntervalsKey = payload.containsKey('timeIntervals');
    final rawIntervals = payload['timeIntervals'];
    if (rawIntervals is List) {
      final parsed = rawIntervals
          .whereType<Map>()
          .map(
            (entry) =>
                TimeSlotRange.fromJson(Map<String, dynamic>.from(entry)),
          )
          .toList();
      await saveTimeIntervals(parsed);
    } else if (replaceExisting && hasIntervalsKey && rawIntervals == null) {
      await resetTimeIntervals();
    }

    final hasColumnsKey = payload.containsKey('defaultColumns');
    final rawColumns = payload['defaultColumns'];
    if (rawColumns is List) {
      final parsed = rawColumns
          .whereType<Map>()
          .map(
            (entry) =>
                ScheduleColumn.fromJson(Map<String, dynamic>.from(entry)),
          )
          .toList();
      await saveDefaultColumns(parsed);
    } else if (replaceExisting && hasColumnsKey && rawColumns == null) {
      await resetDefaultColumns();
    }

    final hasBlockExKey = payload.containsKey('blockExceptions');
    final rawBlockEx = payload['blockExceptions'];
    if (rawBlockEx is Map) {
      final parsed = <String, Map<String, String>>{};
      rawBlockEx.forEach((dateKey, value) {
        if (dateKey is! String ||
            DailySchedule.parseDateIso(dateKey.trim()) == null ||
            value is! Map) {
          return;
        }
        final inner = <String, String>{};
        value.forEach((blockId, reason) {
          if (blockId is String && blockId.trim().isNotEmpty) {
            inner[blockId.trim()] = reason == null ? '' : '$reason';
          }
        });
        if (inner.isNotEmpty) parsed[dateKey.trim()] = inner;
      });
      await _saveBlockExceptions(parsed);
    } else if (replaceExisting && hasBlockExKey && rawBlockEx == null) {
      await _saveBlockExceptions(const <String, Map<String, String>>{});
    }
  }

  Stream<T> _watchBox<T>({
    required Stream<BoxEvent> Function() openEvents,
    required T Function() readCurrent,
    bool Function(BoxEvent event)? shouldEmit,
  }) {
    // Use StreamController instead of async* + await for because Dart 3.14 can
    // hang on subscription.cancel() for async* generators awaiting filtered
    // broadcast streams.
    late final StreamController<T> controller;
    StreamSubscription<BoxEvent>? subscription;
    controller = StreamController<T>(
      onListen: () {
        if (!_database.isOpen) {
          unawaited(controller.close());
          return;
        }
        controller.add(readCurrent());
        subscription = openEvents().listen(
          (event) {
            if (controller.isClosed) return;
            if (!_database.isOpen) {
              unawaited(controller.close());
              return;
            }
            if (shouldEmit == null || shouldEmit(event)) {
              controller.add(readCurrent());
            }
          },
          onError: controller.addError,
          onDone: () {
            if (!controller.isClosed) unawaited(controller.close());
          },
        );
      },
      onPause: () => subscription?.pause(),
      onResume: () => subscription?.resume(),
      onCancel: () => subscription?.cancel(),
    );
    return controller.stream;
  }

  List<String> _weekKeys(DateTime weekStart) {
    final start = DailySchedule.normalizeDate(weekStart);
    return List<String>.generate(
      7,
      (offset) => DailySchedule.formatDateIso(
        DateTime(start.year, start.month, start.day + offset),
      ),
    );
  }

  String _requireValidDateIso(String dateIso) {
    final key = dateIso.trim();
    if (DailySchedule.parseDateIso(key) == null) {
      throw ArgumentError.value(
        dateIso,
        'dateIso',
        'Expected a valid calendar date in yyyy-MM-dd format.',
      );
    }
    return key;
  }
}
