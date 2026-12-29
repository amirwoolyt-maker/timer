import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/gamification/xp_pet_service.dart';
import '../../core/notifications/planner_reminder_coordinator.dart';
import '../../core/platform/platform_services.dart';
import '../../core/platform/task_reminders.dart';
import '../konkoor_db/konkoor_providers.dart';
import '../local/app_database.dart';
import '../repositories/providers.dart';
import 'online_backend.dart';

class SyncResult {
  const SyncResult({
    required this.pushed,
    required this.pulled,
    this.skippedOffline = false,
    this.accountSwitched = false,
    this.serverTime,
  });

  final int pushed;
  final int pulled;
  final bool skippedOffline;
  final bool accountSwitched;
  final String? serverTime;
}

final cloudSyncServiceProvider = Provider<CloudSyncService?>((ref) {
  final backend = ref.watch(onlineBackendProvider);
  if (backend is! CloudflareBackend) return null;
  final db = ref.read(databaseProvider);
  return CloudSyncService(
    db: db,
    backend: backend,
    onAccountSwitch: () async {
      try {
        await ref.read(plannerNotificationServiceProvider).cancelAllManaged();
      } catch (_) {
        // Notification plugin may be unavailable in headless tests.
      }
      try {
        final hiveDb = await ref.read(konkoorDatabaseProvider.future);
        if (hiveDb.isOpen) {
          await hiveDb.clearAll();
        }
      } catch (_) {
        // Hive may be unavailable in headless tests without path_provider.
      }
      try {
        // Second sweep closes any race where a pre-switch debounce timer fired
        // while Hive was opening/clearing.
        await ref.read(plannerNotificationServiceProvider).cancelAllManaged();
      } catch (_) {
        // Notification plugin may be unavailable in headless tests.
      }
    },
  );
});

/// Offline-first sync coordinator between local Drift SQLite / [appPreferences]
/// and Cloudflare D1 `/sync`.
class CloudSyncService {
  CloudSyncService({
    required this.db,
    required this.backend,
    this.onAccountSwitch,
    this.onTasksPulled,
    this.onAlarmsPulled,
  });

  final AppDatabase db;
  final CloudflareBackend backend;
  final Future<void> Function()? onAccountSwitch;
  final Future<void> Function(List<Task> tasks)? onTasksPulled;
  final Future<void> Function(List<Alarm> alarms, List<String> deletedIds)?
  onAlarmsPulled;

  static const int _batchSize = 200;
  static const int _pullPageSize = 500;
  static const String lastAccountPrefKey = 'sync.last_account_id';
  static const String tombstonePrefPrefix = 'sync.tombstones:';

  static String tombstonePrefKey(String entityType) =>
      '$tombstonePrefPrefix$entityType';

  /// Records a tombstone for tables without a `deletedAt` column (`alarms`, `books`).
  static Future<void> recordTombstone(
    AppDatabase db,
    String entityType,
    String entityId, {
    DateTime? deletedAt,
  }) async {
    await db.transaction(() async {
      final key = tombstonePrefKey(entityType);
      final row = await (db.select(
        db.appPreferences,
      )..where((p) => p.key.equals(key))).getSingleOrNull();
      final map = _decodeTombstones(row?.value);
      map[entityId] = (deletedAt ?? DateTime.now()).toUtc().toIso8601String();
      await db.savePreference(key, jsonEncode(map));
    });
  }

  static Map<String, String> _decodeTombstones(String? raw) {
    if (raw == null || raw.trim().isEmpty) return <String, String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, String>{};
      return {
        for (final entry in decoded.entries)
          if (entry.value is String && (entry.value as String).isNotEmpty)
            '${entry.key}': entry.value as String,
      };
    } catch (_) {
      return <String, String>{};
    }
  }

  static const List<String> _unscopedSyncPrefs = <String>[
    'tools.habits',
    'tools.customQuests',
    'tools.cycles',
    'tools.dday',
    'tools.timerPrefs',
    'tools.syllabusProgress',
    'tools.dailyMit',
    'tools.studyGoal',
    'tools.compassState',
    'study.testLogs',
    'tools.trash',
    'tools.templates',
    'tools.rooms',
    'tools.chat',
    'tools.chatGroups',
    'tools.resources',
    'tools.resourceBookmarks',
    'tools.places',
    'tools.universities',
    'tools.postComments',
    'tools.postLikes',
    'profile.grade',
    'profile.name',
    'profile.subject',
    'profile.photoPath',
    'activeStudyTimer',
    'weekly.slots',
    'weekly.exceptions',
    'weekly.migratedToHive',
    'gamification.pet',
  ];

  static const List<String> _unscopedSyncPrefPrefixes = <String>[
    tombstonePrefPrefix,
    'taskConfig:',
    'project.meta:',
    'note.meta:',
    'alarm.meta:',
    'gamification.',
  ];

  String _lastSyncKey(String userId) => 'sync.last_server_time:$userId';
  String _metaKey(String userId) => 'sync.entity_meta:$userId';

  Future<Map<String, Map<String, String>>> _readMeta(String userId) async {
    final raw = await _readPref(_metaKey(userId));
    if (raw == null) return <String, Map<String, String>>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, Map<String, String>>{};
      final out = <String, Map<String, String>>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map) {
          final inner = Map<String, dynamic>.from(entry.value as Map);
          out['${entry.key}'] = {
            'hash': '${inner['hash'] ?? ''}',
            'updatedAt': '${inner['updatedAt'] ?? ''}',
          };
        }
      }
      return out;
    } catch (_) {
      return <String, Map<String, String>>{};
    }
  }

  Future<void> _saveMeta(
    String userId,
    Map<String, Map<String, String>> meta,
  ) async {
    await db.savePreference(_metaKey(userId), jsonEncode(meta));
  }

  Future<void> _clearLocalSyncedDataForAccountSwitch(
    String newUserId,
    String? previousUserId,
  ) async {
    var oldTaskIds = const <String>[];
    var oldAlarmIds = const <String>[];
    await db.transaction(() async {
      oldTaskIds = (await db.select(db.tasks).get()).map((t) => t.id).toList();
      oldAlarmIds = (await db.select(db.alarms).get()).map((a) => a.id).toList();
      await db.delete(db.tasks).go();
      await db.delete(db.notes).go();
      await db.delete(db.projects).go();
      await db.delete(db.studySessions).go();
      await db.delete(db.alarms).go();
      await db.delete(db.books).go();

      final prevMetaKey = (previousUserId != null && previousUserId.isNotEmpty)
          ? _metaKey(previousUserId)
          : null;
      final allPrefs = await db.select(db.appPreferences).get();
      final keysToDelete = <String>[];
      for (final pref in allPrefs) {
        final key = pref.key;
        if (_unscopedSyncPrefs.contains(key) ||
            _unscopedSyncPrefPrefixes.any(key.startsWith) ||
            key == prevMetaKey ||
            key == _lastSyncKey(newUserId)) {
          keysToDelete.add(key);
        }
      }
      if (keysToDelete.isNotEmpty) {
        await (db.delete(
          db.appPreferences,
        )..where((p) => p.key.isIn(keysToDelete))).go();
      }
      await db.savePreference(lastAccountPrefKey, newUserId);
    });

    if (PlatformServices.supportsBackgroundAlarms) {
      for (final id in oldTaskIds) {
        try {
          await PlatformServices.cancelTask(id);
        } catch (_) {}
      }
      for (final id in oldAlarmIds) {
        try {
          await PlatformServices.cancelAlarm(id);
        } catch (_) {}
      }
    }
  }

  Future<SyncResult> syncNow(CloudUser user) async {
    if (user.isOffline) {
      return const SyncResult(pushed: 0, pulled: 0, skippedOffline: true);
    }

    final lastAccountId = await _readPref(lastAccountPrefKey);
    final isAccountSwitch =
        lastAccountId != null && lastAccountId != user.id;

    Map<String, Map<String, String>> meta;
    var pushed = 0;

    if (isAccountSwitch) {
      // Never push previous account's local data into the newly signed-in account.
      await _clearLocalSyncedDataForAccountSwitch(user.id, lastAccountId);
      if (onAccountSwitch != null) {
        await onAccountSwitch!();
      }
      meta = <String, Map<String, String>>{};
    } else {
      await db.savePreference(lastAccountPrefKey, user.id);
      meta = await _readMeta(user.id);
    }

    final lastSince = isAccountSwitch
        ? null
        : await _readPref(_lastSyncKey(user.id));

    // Pull first so newer cloud edits merge locally before we collect outgoing pushes.
    final allRemoteItems = <Map<String, dynamic>>[];
    String? serverTime;
    int? offset;
    var hasMore = true;
    while (hasMore) {
      final pullRes = await backend.syncPull(
        since: lastSince,
        limit: _pullPageSize,
        offset: offset,
      );
      allRemoteItems.addAll(pullRes.items);
      // Anchor cursor to the first page's serverTime so concurrent writes during
      // multi-page pagination are not skipped on the next `since` pull.
      serverTime ??= pullRes.serverTime;
      final nextOffset = pullRes.nextOffset;
      if (pullRes.hasMore && nextOffset != null && nextOffset != offset) {
        offset = nextOffset;
      } else {
        hasMore = false;
      }
    }

    final pullOutcome = await _applyRemoteItems(allRemoteItems, meta);

    if (!isAccountSwitch) {
      final outgoing = await _collectLocalItems(
        meta,
        skipKeys: pullOutcome.pulledKeys,
      );
      for (var i = 0; i < outgoing.length; i += _batchSize) {
        final chunk = outgoing.sublist(
          i,
          (i + _batchSize).clamp(0, outgoing.length),
        );
        final res = await backend.syncPush(chunk);
        pushed += res.accepted;
      }
    }

    // Keep cursor anchored to pull serverTime so concurrent remote writes aren't skipped.
    final nextCursor = serverTime ?? DateTime.now().toUtc().toIso8601String();
    await db.savePreference(_lastSyncKey(user.id), nextCursor);
    await _saveMeta(user.id, meta);

    await _reschedulePulledItems(
      pullOutcome.pulledTasks,
      pullOutcome.pulledAlarms,
      pullOutcome.deletedAlarmIds,
    );

    return SyncResult(
      pushed: pushed,
      pulled: pullOutcome.applied,
      accountSwitched: isAccountSwitch,
      serverTime: nextCursor,
    );
  }

  Future<void> _reschedulePulledItems(
    List<Task> tasks,
    List<Alarm> alarms,
    List<String> deletedAlarmIds,
  ) async {
    if (tasks.isNotEmpty) {
      if (onTasksPulled != null) {
        try {
          await onTasksPulled!(tasks);
        } catch (_) {}
      } else {
        for (final task in tasks) {
          try {
            await TaskReminders.sync(task, requestPermission: false);
          } catch (_) {}
        }
      }
    }
    if (alarms.isNotEmpty || deletedAlarmIds.isNotEmpty) {
      if (onAlarmsPulled != null) {
        try {
          await onAlarmsPulled!(alarms, deletedAlarmIds);
        } catch (_) {}
      } else {
        for (final id in deletedAlarmIds) {
          try {
            await PlatformServices.cancelAlarm(id);
          } catch (_) {}
        }
        for (final alarm in alarms) {
          try {
            if (alarm.enabled) {
              await PlatformServices.scheduleAlarm(
                alarm.id,
                alarm.hour,
                alarm.minute,
                alarm.label,
              );
            } else {
              await PlatformServices.unscheduleAlarm(alarm.id);
            }
          } catch (_) {}
        }
      }
    }
  }

  Future<String?> _readPref(String key) async {
    final row = await (db.select(
      db.appPreferences,
    )..where((p) => p.key.equals(key))).getSingleOrNull();
    final val = row?.value.trim();
    return (val == null || val.isEmpty) ? null : val;
  }

  String _taskHash(Task t) => jsonEncode([
    t.title,
    t.description,
    t.category,
    t.priority,
    t.dueAt?.toUtc().toIso8601String(),
    t.completed,
    t.completedAt?.toUtc().toIso8601String(),
    t.deletedAt?.toUtc().toIso8601String(),
  ]);

  String _projectHash(Project p) => jsonEncode([
    p.name,
    p.description,
    p.color,
    p.deadline?.toUtc().toIso8601String(),
    p.deletedAt?.toUtc().toIso8601String(),
  ]);

  String _alarmHash(Alarm a) => jsonEncode([
    a.label,
    a.hour,
    a.minute,
    a.enabled,
    a.challengeLevel,
    a.wrongAttempts,
  ]);

  String _bookHash(Book b) => jsonEncode([
    b.title,
    b.grade,
    b.subject,
  ]);

  String _noteHash(Note n) => jsonEncode([
    n.title,
    n.body,
    n.pinned,
    n.updatedAt.toUtc().toIso8601String(),
    n.deletedAt?.toUtc().toIso8601String(),
  ]);

  String _studySessionHash(StudySession s) => jsonEncode([
    s.subject,
    s.durationMinutes,
    s.startedAt.toUtc().toIso8601String(),
  ]);

  String _bumpIso(DateTime nowUtc, String? prevUpdatedAtRaw) {
    final prev = DateTime.tryParse(prevUpdatedAtRaw ?? '')?.toUtc();
    if (prev != null && !nowUtc.isAfter(prev)) {
      return prev.add(const Duration(milliseconds: 1)).toIso8601String();
    }
    return nowUtc.toIso8601String();
  }

  Future<Map<String, String>> _readTombstones(String entityType) async {
    return _decodeTombstones(await _readPref(tombstonePrefKey(entityType)));
  }

  Future<void> _saveTombstones(
    String entityType,
    Map<String, String> map,
  ) async {
    final key = tombstonePrefKey(entityType);
    if (map.isEmpty) {
      await (db.delete(db.appPreferences)..where((p) => p.key.equals(key))).go();
    } else {
      await db.savePreference(key, jsonEncode(map));
    }
  }

  Future<List<Map<String, dynamic>>> _collectLocalItems(
    Map<String, Map<String, String>> meta, {
    Set<String> skipKeys = const <String>{},
  }) async {
    final items = <Map<String, dynamic>>[];
    final nowUtc = DateTime.now().toUtc();

    final tasks = await db.select(db.tasks).get();
    for (final t in tasks) {
      final key = 'tasks:${t.id}';
      if (skipKeys.contains(key)) continue;
      final hash = _taskHash(t);
      final prev = meta[key];
      final String updatedAt;
      if (t.deletedAt != null) {
        updatedAt = t.deletedAt!.toUtc().toIso8601String();
      } else if (prev != null &&
          prev['hash'] == hash &&
          (prev['updatedAt'] ?? '').isNotEmpty) {
        updatedAt = prev['updatedAt']!;
      } else if (prev != null && prev['hash'] != hash) {
        // Task was modified locally (e.g., unchecked or edited) -> bump timestamp.
        updatedAt = _bumpIso(nowUtc, prev['updatedAt']);
      } else {
        updatedAt = (t.completedAt ?? t.createdAt).toUtc().toIso8601String();
      }
      meta[key] = {'hash': hash, 'updatedAt': updatedAt};
      items.add({
        'entityType': 'tasks',
        'entityId': t.id,
        'updatedAt': updatedAt,
        if (t.deletedAt != null)
          'deletedAt': t.deletedAt!.toUtc().toIso8601String(),
        'payload': {
          'id': t.id,
          'title': t.title,
          'description': t.description,
          'category': t.category,
          'priority': t.priority,
          // Always emit dueAt & completedAt (including null) so remote clears propagate.
          'dueAt': t.dueAt?.toUtc().toIso8601String(),
          'completed': t.completed,
          'completedAt': t.completedAt?.toUtc().toIso8601String(),
          'createdAt': t.createdAt.toUtc().toIso8601String(),
        },
      });
    }

    // Hash-gate notes so unchanged rows aren't re-pushed on every sync.
    final notes = await db.select(db.notes).get();
    for (final n in notes) {
      final key = 'notes:${n.id}';
      if (skipKeys.contains(key)) continue;
      final hash = _noteHash(n);
      final prev = meta[key];
      if (prev != null && prev['hash'] == hash) continue;
      final rawUpdatedAt = (n.deletedAt ?? n.updatedAt).toUtc();
      final updatedAt = prev != null
          ? _bumpIso(rawUpdatedAt, prev['updatedAt'])
          : rawUpdatedAt.toIso8601String();
      meta[key] = {'hash': hash, 'updatedAt': updatedAt};
      items.add({
        'entityType': 'notes',
        'entityId': n.id,
        'updatedAt': updatedAt,
        if (n.deletedAt != null)
          'deletedAt': n.deletedAt!.toUtc().toIso8601String(),
        'payload': {
          'id': n.id,
          'title': n.title,
          'body': n.body,
          'pinned': n.pinned,
          'updatedAt': n.updatedAt.toUtc().toIso8601String(),
        },
      });
    }

    final projects = await db.select(db.projects).get();
    for (final p in projects) {
      final key = 'projects:${p.id}';
      if (skipKeys.contains(key)) continue;
      final hash = _projectHash(p);
      final prev = meta[key];
      final String updatedAt;
      if (p.deletedAt != null) {
        updatedAt = p.deletedAt!.toUtc().toIso8601String();
      } else if (prev != null &&
          prev['hash'] == hash &&
          (prev['updatedAt'] ?? '').isNotEmpty) {
        updatedAt = prev['updatedAt']!;
      } else {
        updatedAt = _bumpIso(nowUtc, prev?['updatedAt']);
      }
      meta[key] = {'hash': hash, 'updatedAt': updatedAt};
      items.add({
        'entityType': 'projects',
        'entityId': p.id,
        'updatedAt': updatedAt,
        if (p.deletedAt != null)
          'deletedAt': p.deletedAt!.toUtc().toIso8601String(),
        'payload': {
          'id': p.id,
          'name': p.name,
          'description': p.description,
          'color': p.color,
          // Always emit deadline (including null) so remote clears propagate.
          'deadline': p.deadline?.toUtc().toIso8601String(),
        },
      });
    }

    // Hash-gate study sessions so unchanged rows aren't re-pushed on every sync.
    final sessions = await db.select(db.studySessions).get();
    for (final s in sessions) {
      final key = 'study_sessions:${s.id}';
      if (skipKeys.contains(key)) continue;
      final hash = _studySessionHash(s);
      final prev = meta[key];
      if (prev != null && prev['hash'] == hash) continue;
      final updatedAt = s.startedAt.toUtc().toIso8601String();
      meta[key] = {'hash': hash, 'updatedAt': updatedAt};
      items.add({
        'entityType': 'study_sessions',
        'entityId': s.id,
        'updatedAt': updatedAt,
        'payload': {
          'id': s.id,
          'subject': s.subject,
          'durationMinutes': s.durationMinutes,
          'startedAt': updatedAt,
        },
      });
    }

    final alarms = await db.select(db.alarms).get();
    final alarmTombstones = await _readTombstones('alarms');
    var alarmTombstonesDirty = false;
    final liveAlarmIds = <String>{};
    for (final a in alarms) {
      liveAlarmIds.add(a.id);
      if (alarmTombstones.remove(a.id) != null) {
        alarmTombstonesDirty = true;
      }
      final key = 'alarms:${a.id}';
      if (skipKeys.contains(key)) continue;
      final hash = _alarmHash(a);
      final prev = meta[key];
      final updatedAt = (prev != null &&
              prev['hash'] == hash &&
              (prev['updatedAt'] ?? '').isNotEmpty)
          ? prev['updatedAt']!
          : _bumpIso(nowUtc, prev?['updatedAt']);
      meta[key] = {'hash': hash, 'updatedAt': updatedAt};
      items.add({
        'entityType': 'alarms',
        'entityId': a.id,
        'updatedAt': updatedAt,
        'payload': {
          'id': a.id,
          'label': a.label,
          'hour': a.hour,
          'minute': a.minute,
          'enabled': a.enabled,
          'challengeLevel': a.challengeLevel,
          'wrongAttempts': a.wrongAttempts,
        },
      });
    }
    for (final entry in alarmTombstones.entries) {
      if (liveAlarmIds.contains(entry.key)) continue;
      final key = 'alarms:${entry.key}';
      if (skipKeys.contains(key)) continue;
      final rawDeletedAt = DateTime.tryParse(entry.value)?.toUtc() ?? nowUtc;
      final prev = meta[key];
      final prevUpdated = DateTime.tryParse(prev?['updatedAt'] ?? '')?.toUtc();
      if (prev != null &&
          prev['hash'] == 'deleted' &&
          prevUpdated != null &&
          !rawDeletedAt.isAfter(prevUpdated)) {
        continue;
      }
      final deletedAtIso = _bumpIso(rawDeletedAt, prev?['updatedAt']);
      meta[key] = {'hash': 'deleted', 'updatedAt': deletedAtIso};
      items.add({
        'entityType': 'alarms',
        'entityId': entry.key,
        'updatedAt': deletedAtIso,
        'deletedAt': deletedAtIso,
        'payload': {'id': entry.key},
      });
    }
    if (alarmTombstonesDirty) {
      await _saveTombstones('alarms', alarmTombstones);
    }

    final books = await db.select(db.books).get();
    final bookTombstones = await _readTombstones('books');
    var bookTombstonesDirty = false;
    final liveBookIds = <String>{};
    for (final b in books) {
      liveBookIds.add(b.id);
      if (bookTombstones.remove(b.id) != null) {
        bookTombstonesDirty = true;
      }
      final key = 'books:${b.id}';
      if (skipKeys.contains(key)) continue;
      final hash = _bookHash(b);
      final prev = meta[key];
      final updatedAt = (prev != null &&
              prev['hash'] == hash &&
              (prev['updatedAt'] ?? '').isNotEmpty)
          ? prev['updatedAt']!
          : _bumpIso(nowUtc, prev?['updatedAt']);
      meta[key] = {'hash': hash, 'updatedAt': updatedAt};
      items.add({
        'entityType': 'books',
        'entityId': b.id,
        'updatedAt': updatedAt,
        'payload': {
          'id': b.id,
          'title': b.title,
          'grade': b.grade,
          'subject': b.subject,
        },
      });
    }
    for (final entry in bookTombstones.entries) {
      if (liveBookIds.contains(entry.key)) continue;
      final key = 'books:${entry.key}';
      if (skipKeys.contains(key)) continue;
      final rawDeletedAt = DateTime.tryParse(entry.value)?.toUtc() ?? nowUtc;
      final prev = meta[key];
      final prevUpdated = DateTime.tryParse(prev?['updatedAt'] ?? '')?.toUtc();
      if (prev != null &&
          prev['hash'] == 'deleted' &&
          prevUpdated != null &&
          !rawDeletedAt.isAfter(prevUpdated)) {
        continue;
      }
      final deletedAtIso = _bumpIso(rawDeletedAt, prev?['updatedAt']);
      meta[key] = {'hash': 'deleted', 'updatedAt': deletedAtIso};
      items.add({
        'entityType': 'books',
        'entityId': entry.key,
        'updatedAt': deletedAtIso,
        'deletedAt': deletedAtIso,
        'payload': {'id': entry.key},
      });
    }
    if (bookTombstonesDirty) {
      await _saveTombstones('books', bookTombstones);
    }

    // Preference-backed collections
    final prefMappings = <({String prefKey, String entityType, String entityId})>[
      (prefKey: 'tools.habits', entityType: 'habits', entityId: 'tools.habits'),
      (prefKey: 'tools.customQuests', entityType: 'custom_quests', entityId: 'tools.customQuests'),
      (prefKey: 'weekly.slots', entityType: 'weekly_slots', entityId: 'weekly.slots'),
      (prefKey: 'weekly.exceptions', entityType: 'weekly_exceptions', entityId: 'weekly.exceptions'),
      (prefKey: 'gamification.pet', entityType: 'gamification', entityId: 'gamification.pet'),
      (prefKey: GamificationPrefKeys.loginDays, entityType: 'gamification', entityId: GamificationPrefKeys.loginDays),
      (prefKey: GamificationPrefKeys.alarmSolved, entityType: 'gamification', entityId: GamificationPrefKeys.alarmSolved),
      (prefKey: GamificationPrefKeys.leaderboardRewards, entityType: 'gamification', entityId: GamificationPrefKeys.leaderboardRewards),
      (prefKey: GamificationPrefKeys.questAwards, entityType: 'gamification', entityId: GamificationPrefKeys.questAwards),
    ];

    final allPrefs = await db.select(db.appPreferences).get();
    final prefMap = {for (final p in allPrefs) p.key: p.value};

    for (final m in prefMappings) {
      final raw = prefMap[m.prefKey];
      if (raw == null || raw.trim().isEmpty) continue;
      final key = '${m.entityType}:${m.entityId}';
      if (skipKeys.contains(key)) continue;
      final prev = meta[key];
      String? updatedAt;
      if (m.entityType == 'gamification' && m.entityId == GamificationPrefKeys.pet) {
        try {
          final pet = PetCompanion.fromJson(
            Map<String, dynamic>.from(jsonDecode(raw) as Map),
          );
          if (pet.updatedAt != null) {
            updatedAt = pet.updatedAt!.toUtc().toIso8601String();
          }
        } catch (_) {}
      }
      updatedAt ??= (prev != null &&
              prev['hash'] == raw &&
              (prev['updatedAt'] ?? '').isNotEmpty)
          ? prev['updatedAt']!
          : _bumpIso(nowUtc, prev?['updatedAt']);
      meta[key] = {'hash': raw, 'updatedAt': updatedAt};
      items.add({
        'entityType': m.entityType,
        'entityId': m.entityId,
        'updatedAt': updatedAt,
        'payload': {'raw': raw},
      });
    }

    // Prefix-backed preference metadata collections
    for (final entry in prefMap.entries) {
      final prefKey = entry.key;
      final raw = entry.value;
      if (raw.trim().isEmpty) continue;
      String? entityType;
      if (prefKey.startsWith('taskConfig:')) {
        entityType = 'task_configs';
      } else if (prefKey.startsWith('project.meta:')) {
        entityType = 'project_metas';
      } else if (prefKey.startsWith('note.meta:')) {
        entityType = 'note_metas';
      }
      if (entityType == null) continue;
      final metaKey = '$entityType:$prefKey';
      if (skipKeys.contains(metaKey)) continue;
      final prev = meta[metaKey];
      final updatedAt = (prev != null &&
              prev['hash'] == raw &&
              (prev['updatedAt'] ?? '').isNotEmpty)
          ? prev['updatedAt']!
          : _bumpIso(nowUtc, prev?['updatedAt']);
      meta[metaKey] = {'hash': raw, 'updatedAt': updatedAt};
      items.add({
        'entityType': entityType,
        'entityId': prefKey,
        'updatedAt': updatedAt,
        'payload': {'raw': raw},
      });
    }

    return items;
  }

  Future<({
    int applied,
    Set<String> pulledKeys,
    List<Task> pulledTasks,
    List<Alarm> pulledAlarms,
    List<String> deletedAlarmIds,
  })> _applyRemoteItems(
    List<Map<String, dynamic>> remoteItems,
    Map<String, Map<String, String>> meta,
  ) async {
    final pulledKeys = <String>{};
    final pulledTasks = <Task>[];
    final pulledAlarms = <Alarm>[];
    final deletedAlarmIds = <String>[];
    if (remoteItems.isEmpty) {
      return (
        applied: 0,
        pulledKeys: pulledKeys,
        pulledTasks: pulledTasks,
        pulledAlarms: pulledAlarms,
        deletedAlarmIds: deletedAlarmIds,
      );
    }
    var applied = 0;
    final nowUtc = DateTime.now().toUtc();

    await db.transaction(() async {
      final alarmTombstones = await _readTombstones('alarms');
      final bookTombstones = await _readTombstones('books');
      var alarmTombstonesDirty = false;
      var bookTombstonesDirty = false;

      for (final item in remoteItems) {
        final entityType = '${item['entityType'] ?? ''}';
        final entityId = '${item['entityId'] ?? ''}';
        final payloadRaw = item['payload'];
        if (entityId.isEmpty || payloadRaw is! Map) continue;
        final payload = Map<String, dynamic>.from(payloadRaw);
        final remoteUpdatedAt =
            DateTime.tryParse('${item['updatedAt'] ?? ''}')?.toUtc();
        final remoteDeletedAt = item['deletedAt'] is String
            ? DateTime.tryParse(item['deletedAt'] as String)?.toUtc()
            : null;
        final effectiveRemoteUpdated = remoteDeletedAt ?? remoteUpdatedAt;

        switch (entityType) {
          case 'tasks':
            final metaKey = 'tasks:$entityId';
            final existing = await (db.select(
              db.tasks,
            )..where((t) => t.id.equals(entityId))).getSingleOrNull();
            final taskMetaUpdated = DateTime.tryParse(
              meta[metaKey]?['updatedAt'] ?? '',
            )?.toUtc();
            final localUpdated = existing == null
                ? null
                : (existing.deletedAt?.toUtc() ??
                      taskMetaUpdated ??
                      (existing.completedAt ?? existing.createdAt).toUtc());
            if (localUpdated != null &&
                effectiveRemoteUpdated != null &&
                !effectiveRemoteUpdated.isAfter(localUpdated)) {
              continue;
            }
            final nextTitle = '${payload['title'] ?? existing?.title ?? ''}';
            final nextDesc =
                '${payload['description'] ?? existing?.description ?? ''}';
            final nextCategory =
                '${payload['category'] ?? existing?.category ?? 'درسی'}';
            final nextPriority =
                '${payload['priority'] ?? existing?.priority ?? 'متوسط'}';
            final nextDueAt = payload.containsKey('dueAt')
                ? (payload['dueAt'] is String
                      ? DateTime.tryParse(payload['dueAt'] as String)?.toLocal()
                      : null)
                : existing?.dueAt;
            final nextCompleted = payload['completed'] is bool
                ? payload['completed'] as bool
                : (existing?.completed ?? false);
            final nextCompletedAt = payload.containsKey('completedAt')
                ? (payload['completedAt'] is String
                      ? DateTime.tryParse(
                          payload['completedAt'] as String,
                        )?.toLocal()
                      : null)
                : (nextCompleted ? existing?.completedAt : null);
            final nextDeletedAt = remoteDeletedAt?.toLocal();
            final nextCreatedAt =
                (payload['createdAt'] is String
                        ? DateTime.tryParse(
                            payload['createdAt'] as String,
                          )?.toLocal()
                        : null) ??
                    existing?.createdAt ??
                    DateTime.now();
            final savedTask = Task(
              id: entityId,
              title: nextTitle,
              description: nextDesc,
              category: nextCategory,
              priority: nextPriority,
              dueAt: nextDueAt,
              completed: nextCompleted,
              completedAt: nextCompletedAt,
              deletedAt: nextDeletedAt,
              createdAt: nextCreatedAt,
            );
            await db.into(db.tasks).insertOnConflictUpdate(
              TasksCompanion(
                id: Value(entityId),
                title: Value(nextTitle),
                description: Value(nextDesc),
                category: Value(nextCategory),
                priority: Value(nextPriority),
                dueAt: Value(nextDueAt),
                completed: Value(nextCompleted),
                completedAt: Value(nextCompletedAt),
                deletedAt: Value(nextDeletedAt),
                createdAt: Value(nextCreatedAt),
              ),
            );
            meta[metaKey] = {
              'hash': _taskHash(savedTask),
              'updatedAt':
                  (effectiveRemoteUpdated ?? nowUtc).toUtc().toIso8601String(),
            };
            pulledKeys.add(metaKey);
            pulledTasks.add(savedTask);
            applied++;

          case 'notes':
            final metaKey = 'notes:$entityId';
            final existing = await (db.select(
              db.notes,
            )..where((n) => n.id.equals(entityId))).getSingleOrNull();
            final localUpdated = existing == null
                ? null
                : (existing.deletedAt ?? existing.updatedAt).toUtc();
            if (localUpdated != null &&
                effectiveRemoteUpdated != null &&
                !effectiveRemoteUpdated.isAfter(localUpdated)) {
              continue;
            }
            final nextTitle = '${payload['title'] ?? existing?.title ?? ''}';
            final nextBody = '${payload['body'] ?? existing?.body ?? ''}';
            final nextPinned = payload['pinned'] is bool
                ? payload['pinned'] as bool
                : (existing?.pinned ?? false);
            final nextUpdatedAt =
                (remoteUpdatedAt ?? nowUtc).toLocal();
            final nextDeletedAt = remoteDeletedAt?.toLocal();
            final savedNote = Note(
              id: entityId,
              title: nextTitle,
              body: nextBody,
              pinned: nextPinned,
              updatedAt: nextUpdatedAt,
              deletedAt: nextDeletedAt,
            );
            await db.into(db.notes).insertOnConflictUpdate(
              NotesCompanion(
                id: Value(entityId),
                title: Value(nextTitle),
                body: Value(nextBody),
                pinned: Value(nextPinned),
                updatedAt: Value(nextUpdatedAt),
                deletedAt: Value(nextDeletedAt),
              ),
            );
            meta[metaKey] = {
              'hash': _noteHash(savedNote),
              'updatedAt':
                  (effectiveRemoteUpdated ?? nowUtc).toUtc().toIso8601String(),
            };
            pulledKeys.add(metaKey);
            applied++;

          case 'projects':
            final metaKey = 'projects:$entityId';
            final existing = await (db.select(
              db.projects,
            )..where((p) => p.id.equals(entityId))).getSingleOrNull();
            final projMetaUpdated = DateTime.tryParse(
              meta[metaKey]?['updatedAt'] ?? '',
            )?.toUtc();
            final localProjUpdated = existing == null
                ? null
                : (existing.deletedAt?.toUtc() ?? projMetaUpdated ?? nowUtc);
            if (localProjUpdated != null &&
                effectiveRemoteUpdated != null &&
                !effectiveRemoteUpdated.isAfter(localProjUpdated)) {
              continue;
            }
            final nextDeadline = payload.containsKey('deadline')
                ? (payload['deadline'] is String
                      ? DateTime.tryParse(
                          payload['deadline'] as String,
                        )?.toLocal()
                      : null)
                : existing?.deadline;
            final nextName = '${payload['name'] ?? existing?.name ?? ''}';
            final nextDesc =
                '${payload['description'] ?? existing?.description ?? ''}';
            final nextColor =
                '${payload['color'] ?? existing?.color ?? '#10B981'}';
            final nextDeleted = remoteDeletedAt?.toLocal();
            await db.into(db.projects).insertOnConflictUpdate(
              ProjectsCompanion(
                id: Value(entityId),
                name: Value(nextName),
                description: Value(nextDesc),
                color: Value(nextColor),
                deadline: Value(nextDeadline),
                deletedAt: Value(nextDeleted),
              ),
            );
            meta[metaKey] = {
              'hash': jsonEncode([
                nextName,
                nextDesc,
                nextColor,
                nextDeadline?.toUtc().toIso8601String(),
                nextDeleted?.toUtc().toIso8601String(),
              ]),
              'updatedAt':
                  (effectiveRemoteUpdated ?? nowUtc).toUtc().toIso8601String(),
            };
            pulledKeys.add(metaKey);
            applied++;

          case 'study_sessions':
            final metaKey = 'study_sessions:$entityId';
            final minutes = (payload['durationMinutes'] as num?)?.toInt();
            final startedAt = payload['startedAt'] is String
                ? DateTime.tryParse(payload['startedAt'] as String)?.toLocal()
                : null;
            if (minutes == null || startedAt == null) continue;
            final existing = await (db.select(
              db.studySessions,
            )..where((s) => s.id.equals(entityId))).getSingleOrNull();
            final localMetaUpdated = DateTime.tryParse(
              meta[metaKey]?['updatedAt'] ?? '',
            )?.toUtc();
            final localSessionUpdated = existing == null
                ? null
                : (localMetaUpdated ?? existing.startedAt.toUtc());
            if (localSessionUpdated != null &&
                effectiveRemoteUpdated != null &&
                !effectiveRemoteUpdated.isAfter(localSessionUpdated)) {
              continue;
            }
            final savedSession = StudySession(
              id: entityId,
              subject: '${payload['subject'] ?? 'مطالعه آزاد'}',
              durationMinutes: minutes,
              startedAt: startedAt,
            );
            final hash = _studySessionHash(savedSession);
            if (meta[metaKey]?['hash'] == hash) {
              continue;
            }
            await db.into(db.studySessions).insertOnConflictUpdate(
              StudySessionsCompanion(
                id: Value(entityId),
                subject: Value(savedSession.subject),
                durationMinutes: Value(minutes),
                startedAt: Value(startedAt),
              ),
            );
            meta[metaKey] = {
              'hash': hash,
              'updatedAt':
                  (effectiveRemoteUpdated ?? startedAt.toUtc())
                      .toUtc()
                      .toIso8601String(),
            };
            pulledKeys.add(metaKey);
            applied++;

          case 'alarms':
            final metaKey = 'alarms:$entityId';
            final existing = await (db.select(
              db.alarms,
            )..where((a) => a.id.equals(entityId))).getSingleOrNull();
            final localMetaUpdated = DateTime.tryParse(
              meta[metaKey]?['updatedAt'] ?? '',
            )?.toUtc();
            final localTombstone = DateTime.tryParse(
              alarmTombstones[entityId] ?? '',
            )?.toUtc();
            final localAlarmUpdated =
                localTombstone ??
                (existing == null ? localMetaUpdated : (localMetaUpdated ?? nowUtc));
            if (localAlarmUpdated != null &&
                effectiveRemoteUpdated != null &&
                !effectiveRemoteUpdated.isAfter(localAlarmUpdated)) {
              continue;
            }
            if (remoteDeletedAt != null) {
              await (db.delete(db.alarms)..where((a) => a.id.equals(entityId)))
                  .go();
              if (alarmTombstones.remove(entityId) != null) {
                alarmTombstonesDirty = true;
              }
              meta[metaKey] = {
                'hash': 'deleted',
                'updatedAt': effectiveRemoteUpdated!.toIso8601String(),
              };
              deletedAlarmIds.add(entityId);
              pulledKeys.add(metaKey);
              applied++;
              continue;
            }
            if (alarmTombstones.remove(entityId) != null) {
              alarmTombstonesDirty = true;
            }
            final nextLabel = '${payload['label'] ?? existing?.label ?? ''}';
            final nextHour = (payload['hour'] as num?)?.toInt() ?? existing?.hour ?? 7;
            final nextMinute = (payload['minute'] as num?)?.toInt() ?? existing?.minute ?? 0;
            final nextEnabled = payload['enabled'] is bool
                ? payload['enabled'] as bool
                : (existing?.enabled ?? true);
            final nextChallenge =
                '${payload['challengeLevel'] ?? existing?.challengeLevel ?? 'آسان'}';
            final nextWrong =
                (payload['wrongAttempts'] as num?)?.toInt() ?? existing?.wrongAttempts ?? 0;
            final savedAlarm = Alarm(
              id: entityId,
              label: nextLabel,
              hour: nextHour,
              minute: nextMinute,
              enabled: nextEnabled,
              challengeLevel: nextChallenge,
              wrongAttempts: nextWrong,
            );
            await db.into(db.alarms).insertOnConflictUpdate(
              AlarmsCompanion(
                id: Value(entityId),
                label: Value(nextLabel),
                hour: Value(nextHour),
                minute: Value(nextMinute),
                enabled: Value(nextEnabled),
                challengeLevel: Value(nextChallenge),
                wrongAttempts: Value(nextWrong),
              ),
            );
            meta[metaKey] = {
              'hash': _alarmHash(savedAlarm),
              'updatedAt':
                  (effectiveRemoteUpdated ?? nowUtc).toUtc().toIso8601String(),
            };
            pulledAlarms.add(savedAlarm);
            pulledKeys.add(metaKey);
            applied++;

          case 'books':
            final metaKey = 'books:$entityId';
            final existing = await (db.select(
              db.books,
            )..where((b) => b.id.equals(entityId))).getSingleOrNull();
            final localMetaUpdated = DateTime.tryParse(
              meta[metaKey]?['updatedAt'] ?? '',
            )?.toUtc();
            final localTombstone = DateTime.tryParse(
              bookTombstones[entityId] ?? '',
            )?.toUtc();
            final localBookUpdated =
                localTombstone ??
                (existing == null ? localMetaUpdated : (localMetaUpdated ?? nowUtc));
            if (localBookUpdated != null &&
                effectiveRemoteUpdated != null &&
                !effectiveRemoteUpdated.isAfter(localBookUpdated)) {
              continue;
            }
            if (remoteDeletedAt != null) {
              await (db.delete(db.books)..where((b) => b.id.equals(entityId)))
                  .go();
              if (bookTombstones.remove(entityId) != null) {
                bookTombstonesDirty = true;
              }
              meta[metaKey] = {
                'hash': 'deleted',
                'updatedAt': effectiveRemoteUpdated!.toIso8601String(),
              };
              pulledKeys.add(metaKey);
              applied++;
              continue;
            }
            if (bookTombstones.remove(entityId) != null) {
              bookTombstonesDirty = true;
            }
            final nextTitle = '${payload['title'] ?? existing?.title ?? ''}';
            final nextGrade = '${payload['grade'] ?? existing?.grade ?? ''}';
            final nextSubject = '${payload['subject'] ?? existing?.subject ?? ''}';
            await db.into(db.books).insertOnConflictUpdate(
              BooksCompanion(
                id: Value(entityId),
                title: Value(nextTitle),
                grade: Value(nextGrade),
                subject: Value(nextSubject),
              ),
            );
            meta[metaKey] = {
              'hash': jsonEncode([nextTitle, nextGrade, nextSubject]),
              'updatedAt':
                  (effectiveRemoteUpdated ?? nowUtc).toUtc().toIso8601String(),
            };
            pulledKeys.add(metaKey);
            applied++;

          case 'habits':
          case 'custom_quests':
          case 'weekly_slots':
          case 'weekly_exceptions':
          case 'gamification':
          case 'task_configs':
          case 'project_metas':
          case 'note_metas':
            final raw = payload['raw'];
            if (raw is String) {
              final metaKey = '$entityType:$entityId';
              final existingPref = await (db.select(
                db.appPreferences,
              )..where((p) => p.key.equals(entityId))).getSingleOrNull();
              DateTime? localPrefUpdated = DateTime.tryParse(
                meta[metaKey]?['updatedAt'] ?? '',
              )?.toUtc();
              final trimmedLocal = existingPref?.value.trim() ?? '';
              final hasMeaningfulLocalPref =
                  trimmedLocal.isNotEmpty &&
                  trimmedLocal != '[]' &&
                  trimmedLocal != '{}';
              if (localPrefUpdated == null && hasMeaningfulLocalPref) {
                if (entityType == 'gamification' && entityId == GamificationPrefKeys.pet) {
                  try {
                    final pet = PetCompanion.fromJson(
                      Map<String, dynamic>.from(
                        jsonDecode(trimmedLocal) as Map,
                      ),
                    );
                    localPrefUpdated = pet.updatedAt?.toUtc();
                  } catch (_) {}
                }
                localPrefUpdated ??= nowUtc;
              }
              if (localPrefUpdated != null &&
                  effectiveRemoteUpdated != null &&
                  !effectiveRemoteUpdated.isAfter(localPrefUpdated)) {
                continue;
              }
              await db.savePreference(entityId, raw);
              meta[metaKey] = {
                'hash': raw,
                'updatedAt':
                    (effectiveRemoteUpdated ?? nowUtc).toUtc().toIso8601String(),
              };
              pulledKeys.add(metaKey);
              applied++;
            }
        }
      }

      if (alarmTombstonesDirty) {
        await _saveTombstones('alarms', alarmTombstones);
      }
      if (bookTombstonesDirty) {
        await _saveTombstones('books', bookTombstones);
      }
    });

    return (
      applied: applied,
      pulledKeys: pulledKeys,
      pulledTasks: pulledTasks,
      pulledAlarms: pulledAlarms,
      deletedAlarmIds: deletedAlarmIds,
    );
  }
}
