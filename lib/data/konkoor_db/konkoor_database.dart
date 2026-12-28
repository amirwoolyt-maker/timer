import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:hive_ce/hive_ce.dart';
import 'package:path_provider/path_provider.dart';

import 'hive_adapters.dart';
import 'models/daily_schedule.dart';
import 'models/notification_settings.dart';

/// Manages standalone pure-Dart Hive CE boxes for Konkoor planning data.
///
/// Uses `path_provider`'s [getApplicationDocumentsDirectory] in [open] (and
/// IndexedDB via `Hive.init(null)` on web) instead of `hive_ce_flutter` to
/// avoid pulling native C build hooks into mobile/desktop builds.
class KonkoorDatabase {
  KonkoorDatabase._({
    required HiveInterface hive,
    required this.dailySchedulesBox,
    required this.notificationSettingsBox,
    required this.plannerMetaBox,
  }) : _hive = hive;

  static const String dailySchedulesBoxName = 'konkoor_daily_schedules';
  static const String notificationSettingsBoxName =
      'konkoor_notification_settings';
  static const String plannerMetaBoxName = 'konkoor_planner_meta';
  static const String notificationSettingsKey = 'settings';
  static const String customTimeIntervalsKey = 'time_intervals';
  static const String defaultColumnsKey = 'default_columns';
  static const String blockExceptionsKey = 'block_exceptions';
  static const String legacyDriftMigratedKey = 'legacy_drift_migrated';

  /// Tracks in-flight [close] operations per [HiveInterface] so immediate
  /// reopen/provider invalidation waits for box teardown before calling
  /// `openBox`.
  static final Expando<Future<void>> _pendingCloses = Expando<Future<void>>();

  final HiveInterface _hive;
  final Box<DailySchedule> dailySchedulesBox;
  final Box<NotificationSettings> notificationSettingsBox;
  final Box<String> plannerMetaBox;

  bool _closed = false;
  Future<void>? _closeFuture;

  /// Whether all backing Hive boxes are currently open.
  bool get isOpen =>
      !_closed &&
      dailySchedulesBox.isOpen &&
      notificationSettingsBox.isOpen &&
      plannerMetaBox.isOpen;

  /// Registers Konkoor adapters idempotently on [hive] (or global [Hive]).
  static void registerAdapters({HiveInterface? hive}) =>
      registerKonkoorHiveAdapters(hive: hive);

  /// Opens the database in the platform documents directory (or IndexedDB on
  /// web). Safe to call repeatedly across restarts.
  static Future<KonkoorDatabase> open({HiveInterface? hive}) async {
    final targetHive = hive ?? Hive;
    registerKonkoorHiveAdapters(hive: targetHive);

    String? storagePath;
    if (!kIsWeb) {
      final directory = await getApplicationDocumentsDirectory();
      storagePath = directory.path;
      await _awaitPendingCloses(targetHive);
      _assertNoPathMismatch(targetHive, storagePath);
      targetHive.init(storagePath);
    } else {
      await _awaitPendingCloses(targetHive);
      targetHive.init(null);
    }

    return _openBoxes(targetHive, path: storagePath);
  }

  /// Opens the database at an explicit filesystem [path] (ideal for unit tests
  /// and custom storage directories).
  static Future<KonkoorDatabase> openAtPath(
    String path, {
    HiveInterface? hive,
  }) async {
    final targetHive = hive ?? Hive;
    registerKonkoorHiveAdapters(hive: targetHive);
    await _awaitPendingCloses(targetHive);
    _assertNoPathMismatch(targetHive, path);
    targetHive.init(path);
    return _openBoxes(targetHive, path: path);
  }

  static Future<void> _awaitPendingCloses(HiveInterface targetHive) async {
    while (_pendingCloses[targetHive] != null) {
      try {
        await _pendingCloses[targetHive];
      } catch (_) {
        // Wait for the previous close attempt to settle before reopening.
      }
    }
  }

  static void _assertNoPathMismatch(HiveInterface targetHive, String path) {
    if (kIsWeb) return;
    _checkBoxPath<DailySchedule>(targetHive, dailySchedulesBoxName, path);
    _checkBoxPath<NotificationSettings>(
      targetHive,
      notificationSettingsBoxName,
      path,
    );
    _checkBoxPath<String>(targetHive, plannerMetaBoxName, path);
  }

  static void _checkBoxPath<E>(
    HiveInterface targetHive,
    String boxName,
    String requestedDirPath,
  ) {
    if (!targetHive.isBoxOpen(boxName)) return;
    final existingBox = targetHive.box<E>(boxName);
    final existingPath = existingBox.path;
    if (existingPath == null) return;
    final expectedFile = _expectedBoxFilePath(requestedDirPath, boxName);
    final actualFile = _normalizePath(existingPath);
    if (expectedFile != actualFile) {
      throw StateError(
        'Hive box "$boxName" is already open at "$existingPath". '
        'Close the existing KonkoorDatabase before opening "$requestedDirPath".',
      );
    }
  }

  static String _normalizePath(String rawPath) {
    var normalized = rawPath.replaceAll('\\', '/').replaceAll(RegExp(r'/+$'), '');
    normalized = normalized.replaceAll(RegExp(r'/+'), '/');
    if (defaultTargetPlatform == TargetPlatform.windows) {
      normalized = normalized.toLowerCase();
    }
    return normalized;
  }

  static String _expectedBoxFilePath(String dirPath, String boxName) =>
      '${_normalizePath(dirPath)}/${boxName.toLowerCase()}.hive';

  static Future<KonkoorDatabase> _openBoxes(
    HiveInterface targetHive, {
    required String? path,
  }) async {
    final schedulesAlreadyOpen = targetHive.isBoxOpen(dailySchedulesBoxName);
    final schedulesBox = await targetHive.openBox<DailySchedule>(
      dailySchedulesBoxName,
      path: path,
    );
    final settingsAlreadyOpen = targetHive.isBoxOpen(
      notificationSettingsBoxName,
    );
    Box<NotificationSettings>? settingsBox;
    try {
      settingsBox = await targetHive.openBox<NotificationSettings>(
        notificationSettingsBoxName,
        path: path,
      );
      final metaBox = await targetHive.openBox<String>(
        plannerMetaBoxName,
        path: path,
      );
      return KonkoorDatabase._(
        hive: targetHive,
        dailySchedulesBox: schedulesBox,
        notificationSettingsBox: settingsBox,
        plannerMetaBox: metaBox,
      );
    } catch (_) {
      if (!settingsAlreadyOpen && settingsBox != null && settingsBox.isOpen) {
        await settingsBox.close();
      }
      if (!schedulesAlreadyOpen && schedulesBox.isOpen) {
        await schedulesBox.close();
      }
      rethrow;
    }
  }

  /// Clears all persisted schedules, notification settings, and planner
  /// metadata (for sign-out or account switching so stale user state cannot
  /// leak across accounts).
  Future<void> clearAll() async {
    _ensureOpen();
    await dailySchedulesBox.clear();
    await notificationSettingsBox.clear();
    await plannerMetaBox.clear();
    await dailySchedulesBox.flush();
    await notificationSettingsBox.flush();
    await plannerMetaBox.flush();
  }

  /// Closes the Konkoor Hive boxes cleanly without closing unrelated boxes.
  Future<void> close() {
    final existing = _closeFuture;
    if (existing != null) return existing;
    _closed = true;
    final future = _closeInternal();
    _closeFuture = future;
    final previous = _pendingCloses[_hive];
    final tracked = previous == null
        ? future
        : Future.wait<void>(<Future<void>>[previous, future]);
    _pendingCloses[_hive] = tracked;
    unawaited(
      tracked
          .then<void>((_) {}, onError: (Object _, StackTrace _) {})
          .whenComplete(() {
            if (identical(_pendingCloses[_hive], tracked)) {
              _pendingCloses[_hive] = null;
            }
          }),
    );
    return future;
  }

  Future<void> _closeInternal() async {
    if (dailySchedulesBox.isOpen) {
      await dailySchedulesBox.close();
    }
    if (notificationSettingsBox.isOpen) {
      await notificationSettingsBox.close();
    }
    if (plannerMetaBox.isOpen) {
      await plannerMetaBox.close();
    }
  }

  void _ensureOpen() {
    if (!isOpen) {
      throw StateError('KonkoorDatabase is closed.');
    }
  }
}
