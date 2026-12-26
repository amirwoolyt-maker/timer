import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/gamification/xp_pet_service.dart';
import '../local/app_database.dart';
import '../repositories/providers.dart';
import 'online_backend.dart';

class SyncResult {
  const SyncResult({
    required this.pushed,
    required this.pulled,
    this.skippedOffline = false,
    this.serverTime,
  });

  final int pushed;
  final int pulled;
  final bool skippedOffline;
  final String? serverTime;
}

final cloudSyncServiceProvider = Provider<CloudSyncService?>((ref) {
  final backend = ref.watch(onlineBackendProvider);
  if (backend is! CloudflareBackend) return null;
  final db = ref.read(databaseProvider);
  return CloudSyncService(db: db, backend: backend);
});

/// Offline-first sync coordinator between local Drift SQLite / [appPreferences]
/// and Cloudflare D1 `/sync`.
class CloudSyncService {
  CloudSyncService({required this.db, required this.backend});

  final AppDatabase db;
  final CloudflareBackend backend;

  static const int _batchSize = 200;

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

  Future<SyncResult> syncNow(CloudUser user) async {
    if (user.isOffline) {
      return const SyncResult(pushed: 0, pulled: 0, skippedOffline: true);
    }

    final meta = await _readMeta(user.id);
    final outgoing = await _collectLocalItems(meta);
    var pushed = 0;
    for (var i = 0; i < outgoing.length; i += _batchSize) {
      final chunk = outgoing.sublist(
        i,
        (i + _batchSize).clamp(0, outgoing.length),
      );
      final res = await backend.syncPush(chunk);
      pushed += res.accepted;
    }

    final lastSince = await _readPref(_lastSyncKey(user.id));
    final pullRes = await backend.syncPull(since: lastSince);
    final applied = await _applyRemoteItems(pullRes.items, meta);

    final nextCursor = pullRes.serverTime ?? DateTime.now().toUtc().toIso8601String();
    await db.savePreference(_lastSyncKey(user.id), nextCursor);
    await _saveMeta(user.id, meta);

    return SyncResult(
      pushed: pushed,
      pulled: applied,
      serverTime: nextCursor,
    );
  }

  Future<String?> _readPref(String key) async {
    final row = await (db.select(
      db.appPreferences,
    )..where((p) => p.key.equals(key))).getSingleOrNull();
    final val = row?.value.trim();
    return (val == null || val.isEmpty) ? null : val;
  }

  String _projectHash(Project p) => jsonEncode([
    p.name,
    p.description,
    p.color,
    p.deadline?.toUtc().toIso8601String(),
    p.deletedAt?.toUtc().toIso8601String(),
  ]);

  Future<List<Map<String, dynamic>>> _collectLocalItems(
    Map<String, Map<String, String>> meta,
  ) async {
    final items = <Map<String, dynamic>>[];
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final tasks = await db.select(db.tasks).get();
    for (final t in tasks) {
      final updatedAt = (t.deletedAt ?? t.completedAt ?? t.createdAt)
          .toUtc()
          .toIso8601String();
      items.add({
        'entityType': 'tasks',
        'entityId': t.id,
        'updatedAt': updatedAt,
        if (t.deletedAt != null) 'deletedAt': t.deletedAt!.toUtc().toIso8601String(),
        'payload': {
          'id': t.id,
          'title': t.title,
          'description': t.description,
          'category': t.category,
          'priority': t.priority,
          if (t.dueAt != null) 'dueAt': t.dueAt!.toUtc().toIso8601String(),
          'completed': t.completed,
          if (t.completedAt != null)
            'completedAt': t.completedAt!.toUtc().toIso8601String(),
          'createdAt': t.createdAt.toUtc().toIso8601String(),
        },
      });
    }

    final notes = await db.select(db.notes).get();
    for (final n in notes) {
      final updatedAt = (n.deletedAt ?? n.updatedAt).toUtc().toIso8601String();
      items.add({
        'entityType': 'notes',
        'entityId': n.id,
        'updatedAt': updatedAt,
        if (n.deletedAt != null) 'deletedAt': n.deletedAt!.toUtc().toIso8601String(),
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
        updatedAt = nowIso;
      }
      meta[key] = {'hash': hash, 'updatedAt': updatedAt};
      items.add({
        'entityType': 'projects',
        'entityId': p.id,
        'updatedAt': updatedAt,
        if (p.deletedAt != null) 'deletedAt': p.deletedAt!.toUtc().toIso8601String(),
        'payload': {
          'id': p.id,
          'name': p.name,
          'description': p.description,
          'color': p.color,
          if (p.deadline != null) 'deadline': p.deadline!.toUtc().toIso8601String(),
        },
      });
    }

    final sessions = await db.select(db.studySessions).get();
    for (final s in sessions) {
      items.add({
        'entityType': 'study_sessions',
        'entityId': s.id,
        'updatedAt': s.startedAt.toUtc().toIso8601String(),
        'payload': {
          'id': s.id,
          'subject': s.subject,
          'durationMinutes': s.durationMinutes,
          'startedAt': s.startedAt.toUtc().toIso8601String(),
        },
      });
    }

    // Preference-backed collections
    final prefMappings = <({String prefKey, String entityType, String entityId})>[
      (prefKey: 'tools.habits', entityType: 'habits', entityId: 'tools.habits'),
      (prefKey: 'tools.customQuests', entityType: 'custom_quests', entityId: 'tools.customQuests'),
      (prefKey: 'weekly.slots', entityType: 'weekly_slots', entityId: 'weekly.slots'),
      (prefKey: 'weekly.exceptions', entityType: 'weekly_exceptions', entityId: 'weekly.exceptions'),
      (prefKey: 'gamification.pet', entityType: 'gamification', entityId: 'gamification.pet'),
    ];

    final allPrefs = await db.select(db.appPreferences).get();
    final prefMap = {for (final p in allPrefs) p.key: p.value};

    for (final m in prefMappings) {
      final raw = prefMap[m.prefKey];
      if (raw == null || raw.trim().isEmpty) continue;
      final key = '${m.entityType}:${m.entityId}';
      final prev = meta[key];
      String? updatedAt;
      if (m.entityType == 'gamification') {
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
          : nowIso;
      meta[key] = {'hash': raw, 'updatedAt': updatedAt};
      items.add({
        'entityType': m.entityType,
        'entityId': m.entityId,
        'updatedAt': updatedAt,
        'payload': {'raw': raw},
      });
    }

    return items;
  }

  Future<int> _applyRemoteItems(
    List<Map<String, dynamic>> remoteItems,
    Map<String, Map<String, String>> meta,
  ) async {
    if (remoteItems.isEmpty) return 0;
    var applied = 0;

    await db.transaction(() async {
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

        switch (entityType) {
          case 'tasks':
            final existing = await (db.select(
              db.tasks,
            )..where((t) => t.id.equals(entityId))).getSingleOrNull();
            final localUpdated = existing == null
                ? null
                : (existing.deletedAt ?? existing.completedAt ?? existing.createdAt)
                    .toUtc();
            if (localUpdated != null &&
                remoteUpdatedAt != null &&
                remoteUpdatedAt.isBefore(localUpdated)) {
              continue;
            }
            await db.into(db.tasks).insertOnConflictUpdate(
              TasksCompanion(
                id: Value(entityId),
                title: Value('${payload['title'] ?? existing?.title ?? ''}'),
                description: Value(
                  '${payload['description'] ?? existing?.description ?? ''}',
                ),
                category: Value(
                  '${payload['category'] ?? existing?.category ?? 'درسی'}',
                ),
                priority: Value(
                  '${payload['priority'] ?? existing?.priority ?? 'متوسط'}',
                ),
                dueAt: Value(
                  payload['dueAt'] is String
                      ? DateTime.tryParse(payload['dueAt'] as String)?.toLocal()
                      : existing?.dueAt,
                ),
                completed: Value(
                  payload['completed'] is bool
                      ? payload['completed'] as bool
                      : (existing?.completed ?? false),
                ),
                completedAt: Value(
                  payload['completedAt'] is String
                      ? DateTime.tryParse(
                          payload['completedAt'] as String,
                        )?.toLocal()
                      : null,
                ),
                deletedAt: Value(remoteDeletedAt?.toLocal()),
                createdAt: Value(
                  (payload['createdAt'] is String
                          ? DateTime.tryParse(
                              payload['createdAt'] as String,
                            )?.toLocal()
                          : null) ??
                      existing?.createdAt ??
                      DateTime.now(),
                ),
              ),
            );
            applied++;

          case 'notes':
            final existing = await (db.select(
              db.notes,
            )..where((n) => n.id.equals(entityId))).getSingleOrNull();
            final localUpdated = existing == null
                ? null
                : (existing.deletedAt ?? existing.updatedAt).toUtc();
            if (localUpdated != null &&
                remoteUpdatedAt != null &&
                remoteUpdatedAt.isBefore(localUpdated)) {
              continue;
            }
            await db.into(db.notes).insertOnConflictUpdate(
              NotesCompanion(
                id: Value(entityId),
                title: Value('${payload['title'] ?? existing?.title ?? ''}'),
                body: Value('${payload['body'] ?? existing?.body ?? ''}'),
                pinned: Value(
                  payload['pinned'] is bool
                      ? payload['pinned'] as bool
                      : (existing?.pinned ?? false),
                ),
                updatedAt: Value(
                  (remoteUpdatedAt ?? DateTime.now()).toLocal(),
                ),
                deletedAt: Value(remoteDeletedAt?.toLocal()),
              ),
            );
            applied++;

          case 'projects':
            final existing = await (db.select(
              db.projects,
            )..where((p) => p.id.equals(entityId))).getSingleOrNull();
            final projMetaUpdated = DateTime.tryParse(
              meta['projects:$entityId']?['updatedAt'] ?? '',
            )?.toUtc();
            final localProjUpdated =
                existing?.deletedAt?.toUtc() ?? projMetaUpdated;
            if (localProjUpdated != null &&
                remoteUpdatedAt != null &&
                remoteUpdatedAt.isBefore(localProjUpdated)) {
              continue;
            }
            final nextDeadline = payload['deadline'] is String
                ? DateTime.tryParse(
                    payload['deadline'] as String,
                  )?.toLocal()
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
            meta['projects:$entityId'] = {
              'hash': jsonEncode([
                nextName,
                nextDesc,
                nextColor,
                nextDeadline?.toUtc().toIso8601String(),
                nextDeleted?.toUtc().toIso8601String(),
              ]),
              'updatedAt':
                  (remoteUpdatedAt ?? DateTime.now()).toUtc().toIso8601String(),
            };
            applied++;

          case 'study_sessions':
            final minutes = (payload['durationMinutes'] as num?)?.toInt();
            final startedAt = payload['startedAt'] is String
                ? DateTime.tryParse(payload['startedAt'] as String)?.toLocal()
                : null;
            if (minutes == null || startedAt == null) continue;
            await db.into(db.studySessions).insertOnConflictUpdate(
              StudySessionsCompanion(
                id: Value(entityId),
                subject: Value('${payload['subject'] ?? 'مطالعه آزاد'}'),
                durationMinutes: Value(minutes),
                startedAt: Value(startedAt),
              ),
            );
            applied++;

          case 'habits':
          case 'custom_quests':
          case 'weekly_slots':
          case 'weekly_exceptions':
          case 'gamification':
            final raw = payload['raw'];
            if (raw is String) {
              final metaKey = '$entityType:$entityId';
              final localPrefUpdated = DateTime.tryParse(
                meta[metaKey]?['updatedAt'] ?? '',
              )?.toUtc();
              if (localPrefUpdated != null &&
                  remoteUpdatedAt != null &&
                  remoteUpdatedAt.isBefore(localPrefUpdated)) {
                continue;
              }
              await db.savePreference(entityId, raw);
              meta[metaKey] = {
                'hash': raw,
                'updatedAt':
                    (remoteUpdatedAt ?? DateTime.now()).toUtc().toIso8601String(),
              };
              applied++;
            }
        }
      }
    });

    return applied;
  }
}
