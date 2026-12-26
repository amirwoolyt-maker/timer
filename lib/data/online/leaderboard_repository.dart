import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/utils/profanity_filter.dart';
import '../catalog/iran_curriculum.dart';
import '../local/app_database.dart';
import '../repositories/providers.dart';
import 'online_backend.dart';

/// Maximum entries displayed on every leaderboard (strictly Top 10).
const kLeaderboardLimit = 10;

/// Describes a single separate leaderboard board:
/// - `pomodoro` for global Pomodoro hours
/// - `general:<id>` for general subjects shared across tracks
/// - `specialized:<track>:<id>` for specialized subjects separated by track
class LeaderboardBoard {
  const LeaderboardBoard({
    required this.id,
    required this.title,
    required this.titleEn,
    required this.isPomodoro,
    required this.isGeneral,
    this.track = StudyTrack.all,
  });

  final String id;
  final String title;
  final String titleEn;
  final bool isPomodoro;
  final bool isGeneral;
  final StudyTrack track;
}

const pomodoroLeaderboardBoard = LeaderboardBoard(
  id: 'pomodoro',
  title: 'پومودورو (همه رشته‌ها)',
  titleEn: 'Pomodoro (all tracks)',
  isPomodoro: true,
  isGeneral: true,
);

/// Builds a canonical leaderboard ID for a curriculum subject.
/// - General subjects are shared across all tracks: `general:<subjectFamily>`
/// - Specialized subjects are strictly isolated per track: `specialized:<track>:<subjectFamily>`
LeaderboardBoard boardForCurriculumSubject(CurriculumSubject subject) {
  final family = _subjectFamilyKey(subject.title);
  if (subject.group == CurriculumGroup.general) {
    return LeaderboardBoard(
      id: 'general:$family',
      title: '${subject.title} (عمومی)',
      titleEn: '${subject.titleEn} (General)',
      isPomodoro: false,
      isGeneral: true,
    );
  }
  return LeaderboardBoard(
    id: 'specialized:${subject.track.name}:$family',
    title: '${subject.title} (${trackLabel(subject.track)})',
    titleEn: '${subject.titleEn} (${trackLabel(subject.track, english: true)})',
    isPomodoro: false,
    isGeneral: false,
    track: subject.track,
  );
}

String _subjectFamilyKey(String title) {
  // Normalize title without grade suffix like "(۳)" so grades share the same subject leaderboard cleanly
  // while keeping specialized tracks strictly separate.
  final cleaned = title
      .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
      .trim()
      .toLowerCase();
  return cleaned.replaceAll(RegExp(r'\s+'), '_');
}

/// Returns all leaderboard boards relevant to a student's profile (Pomodoro + general + track-specific specialized).
List<LeaderboardBoard> leaderboardBoardsForProfile({
  required String grade,
  required StudyTrack track,
  String customMajor = '',
}) {
  final seen = <String>{pomodoroLeaderboardBoard.id};
  final boards = <LeaderboardBoard>[pomodoroLeaderboardBoard];

  if (grade == 'student' || grade == 'graduate') {
    final safeMajor = maskProfanity(customMajor.trim());
    if (safeMajor.isNotEmpty) {
      final slug = safeMajor.replaceAll(RegExp(r'\s+'), '_');
      boards.add(
        LeaderboardBoard(
          id: 'specialized:uni:$slug',
          title: '$safeMajor (دانشجویی)',
          titleEn: '$safeMajor (University)',
          isPomodoro: false,
          isGeneral: false,
        ),
      );
    }
    return boards;
  }

  final grouped = groupedCurriculumSubjects(
    grade: grade == 'elementary' || {'7', '8', '9', '10', '11', '12'}.contains(grade)
        ? grade
        : '12',
    track: track,
  );

  for (final s in [...grouped.specialized, ...grouped.general]) {
    final b = boardForCurriculumSubject(s);
    if (seen.add(b.id)) boards.add(b);
  }
  return boards;
}

/// Single entry on a whole-hour leaderboard.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.userId,
    required this.boardId,
    required this.displayName,
    required this.hours,
    this.avatar = '',
    this.grade = '',
    this.track = '',
    this.resetReason,
    this.resetAt,
    required this.updatedAt,
    this.isCurrentUser = false,
  });

  final String userId;
  final String boardId;
  final String displayName;
  /// Strictly whole completed hours (minutes ~/ 60).
  final int hours;
  final String avatar;
  final String grade;
  final String track;
  final String? resetReason;
  final DateTime? resetAt;
  final DateTime updatedAt;
  final bool isCurrentUser;

  bool get wasReset => resetReason != null && resetReason!.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'boardId': boardId,
    'displayName': maskProfanity(displayName),
    'hours': hours,
    'avatar': avatar,
    'grade': grade,
    'track': track,
    'resetReason': resetReason,
    'resetAt': resetAt?.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory LeaderboardEntry.fromJson(
    Map<String, dynamic> map, {
    String? currentUserId,
  }) {
    final uid = '${map['userId'] ?? ''}';
    return LeaderboardEntry(
      userId: uid,
      boardId: '${map['boardId'] ?? 'pomodoro'}',
      displayName: maskProfanity('${map['displayName'] ?? 'همراه راهیار'}'),
      hours: ((map['hours'] as num?)?.toInt() ?? 0).clamp(0, 100000),
      avatar: '${map['avatar'] ?? ''}',
      grade: '${map['grade'] ?? ''}',
      track: '${map['track'] ?? ''}',
      resetReason: (map['resetReason'] as String?)?.trim().isEmpty == true
          ? null
          : map['resetReason'] as String?,
      resetAt: DateTime.tryParse('${map['resetAt'] ?? ''}'),
      updatedAt:
          DateTime.tryParse('${map['updatedAt'] ?? ''}') ?? DateTime.now(),
      isCurrentUser: currentUserId != null && currentUserId == uid,
    );
  }
}

/// Abstract repository so switching from Appwrite to Cloudflare Workers + D1
/// only requires replacing this provider implementation.
abstract class LeaderboardRepository {
  Future<List<LeaderboardEntry>> fetchTop10(String boardId, {String? currentUserId});
  Future<void> publishWholeHours({
    required String boardId,
    required CloudUser user,
    required int totalMinutes,
  });
  Future<LeaderboardEntry?> fetchResetNotice(String boardId, String userId);
  Future<void> resetUserScore({
    required String boardId,
    required String userId,
    required String reason,
  });
}

/// Stores whole-hour scores & anti-cheat resets in local preferences when offline,
/// and syncs via `OnlineBackend` (`scores` table) when online.
class HybridLeaderboardRepository implements LeaderboardRepository {
  HybridLeaderboardRepository({
    required this.db,
    required this.backend,
  });

  final AppDatabase db;
  final OnlineBackend? backend;

  static const _resetPrefix = 'leaderboard.reset:';
  static const _cachePrefix = 'leaderboard.board:';

  Future<Map<String, String>> _prefs() async {
    final rows = await db.select(db.appPreferences).get();
    return {for (final r in rows) r.key: r.value};
  }

  /// Parses `scores` entry body: supports either legacy integer minutes (`"120"`)
  /// or structured JSON (`{"boardId":"...","hours":2,"avatar":"...","resetReason":"..."}`).
  LeaderboardEntry? _parseCloudEntry(
    CloudEntry entry,
    String targetBoardId,
    String? currentUserId,
  ) {
    final raw = entry.body.trim();
    if (raw.startsWith('{')) {
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final boardId = '${map['boardId'] ?? 'pomodoro'}';
        if (boardId != targetBoardId) return null;
        return LeaderboardEntry(
          userId: entry.ownerId,
          boardId: boardId,
          displayName: maskProfanity(entry.name),
          hours: ((map['hours'] as num?)?.toInt() ?? 0).clamp(0, 100000),
          avatar: '${map['avatar'] ?? ''}',
          grade: '${map['grade'] ?? ''}',
          track: '${map['track'] ?? ''}',
          resetReason: (map['resetReason'] as String?)?.trim().isEmpty == true
              ? null
              : map['resetReason'] as String?,
          resetAt: DateTime.tryParse('${map['resetAt'] ?? ''}'),
          updatedAt: entry.createdAt,
          isCurrentUser: currentUserId != null && currentUserId == entry.ownerId,
        );
      } catch (_) {
        return null;
      }
    }
    // Legacy integer minutes map to `pomodoro` whole hours.
    if (targetBoardId != 'pomodoro') return null;
    final mins = int.tryParse(raw);
    if (mins == null) return null;
    return LeaderboardEntry(
      userId: entry.ownerId,
      boardId: 'pomodoro',
      displayName: maskProfanity(entry.name),
      hours: (mins ~/ 60).clamp(0, 100000),
      updatedAt: entry.createdAt,
      isCurrentUser: currentUserId != null && currentUserId == entry.ownerId,
    );
  }

  @override
  Future<List<LeaderboardEntry>> fetchTop10(
    String boardId, {
    String? currentUserId,
  }) async {
    final byUser = <String, LeaderboardEntry>{};

    // 1. Load cached board entries first (offline resilience).
    final prefs = await _prefs();
    final cachedRaw = prefs['$_cachePrefix$boardId'];
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final list = jsonDecode(cachedRaw) as List;
        for (final item in list.whereType<Map>()) {
          final parsed = LeaderboardEntry.fromJson(
            Map<String, dynamic>.from(item),
            currentUserId: currentUserId,
          );
          byUser[parsed.userId] = parsed;
        }
      } catch (_) {
        // Ignore corrupt local cache.
      }
    }

    // 2. Fetch live records from OnlineBackend if connected.
    if (backend != null) {
      try {
        final entries = await backend!
            .watch('scores')
            .first
            .timeout(const Duration(seconds: 6));
        for (final e in entries) {
          final parsed = _parseCloudEntry(e, boardId, currentUserId);
          if (parsed != null) {
            byUser[parsed.userId] = parsed;
          }
        }
        // Cache merged snapshot locally for offline access.
        final snapshot = byUser.values.toList()
          ..sort((a, b) => b.hours.compareTo(a.hours));
        await db.savePreference(
          '$_cachePrefix$boardId',
          jsonEncode(snapshot.take(kLeaderboardLimit).map((e) => e.toJson()).toList()),
        );
      } catch (_) {
        // Remain offline-safe with cached entries.
      }
    }

    // 3. Apply any local reset record reason (admin cheat reset).
    for (final entry in byUser.entries.toList()) {
      final resetRaw = prefs['$_resetPrefix$boardId:${entry.key}'];
      if (resetRaw != null && resetRaw.isNotEmpty) {
        try {
          final r = jsonDecode(resetRaw) as Map<String, dynamic>;
          byUser[entry.key] = LeaderboardEntry(
            userId: entry.value.userId,
            boardId: boardId,
            displayName: entry.value.displayName,
            hours: 0,
            avatar: entry.value.avatar,
            grade: entry.value.grade,
            track: entry.value.track,
            resetReason: '${r['reason'] ?? ''}',
            resetAt: DateTime.tryParse('${r['resetAt'] ?? ''}'),
            updatedAt: entry.value.updatedAt,
            isCurrentUser: entry.value.isCurrentUser,
          );
        } catch (_) {}
      }
    }

    final sorted = byUser.values.where((e) => e.hours > 0).toList()
      ..sort((a, b) {
        final byHours = b.hours.compareTo(a.hours);
        if (byHours != 0) return byHours;
        return a.updatedAt.compareTo(b.updatedAt);
      });

    return sorted.take(kLeaderboardLimit).toList();
  }

  @override
  Future<void> publishWholeHours({
    required String boardId,
    required CloudUser user,
    required int totalMinutes,
  }) async {
    final wholeHours = (totalMinutes ~/ 60).clamp(0, 100000);
    if (wholeHours <= 0) return;

    final existingReset = await fetchResetNotice(boardId, user.id);
    // Keep reset reason visible unless admin clears it server-side.
    final payload = jsonEncode({
      'boardId': boardId,
      'hours': wholeHours,
      'avatar': user.profile.avatar,
      'grade': user.profile.grade,
      'track': user.profile.subject,
      if (existingReset?.resetReason != null) 'resetReason': existingReset!.resetReason,
      if (existingReset?.resetAt != null) 'resetAt': existingReset!.resetAt!.toIso8601String(),
    });

    if (backend != null && !user.isOffline) {
      await backend!.write(
        'scores',
        user,
        payload,
        parentId: boardId,
        id: '${user.id}_${boardId.hashCode.abs()}',
      );
    }

    // Update local cache immediately.
    final current = await fetchTop10(boardId, currentUserId: user.id);
    final updated = [
      ...current.where((e) => e.userId != user.id),
      LeaderboardEntry(
        userId: user.id,
        boardId: boardId,
        displayName: maskProfanity(user.displayName),
        hours: wholeHours,
        avatar: user.profile.avatar,
        grade: user.profile.grade,
        track: user.profile.subject,
        resetReason: existingReset?.resetReason,
        resetAt: existingReset?.resetAt,
        updatedAt: DateTime.now(),
        isCurrentUser: true,
      ),
    ]..sort((a, b) => b.hours.compareTo(a.hours));

    await db.savePreference(
      '$_cachePrefix$boardId',
      jsonEncode(updated.take(kLeaderboardLimit).map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<LeaderboardEntry?> fetchResetNotice(String boardId, String userId) async {
    final prefs = await _prefs();
    final raw = prefs['$_resetPrefix$boardId:$userId'];
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final reason = '${map['reason'] ?? ''}'.trim();
      if (reason.isEmpty) return null;
      return LeaderboardEntry(
        userId: userId,
        boardId: boardId,
        displayName: '',
        hours: 0,
        resetReason: reason,
        resetAt: DateTime.tryParse('${map['resetAt'] ?? ''}'),
        updatedAt: DateTime.now(),
        isCurrentUser: true,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> resetUserScore({
    required String boardId,
    required String userId,
    required String reason,
  }) async {
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw ArgumentError('Reset reason is required.');
    }
    await db.savePreference(
      '$_resetPrefix$boardId:$userId',
      jsonEncode({
        'reason': cleanReason,
        'resetAt': DateTime.now().toIso8601String(),
      }),
    );
    // Remove from local top-10 cache immediately.
    final prefs = await _prefs();
    final cachedRaw = prefs['$_cachePrefix$boardId'];
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final list = (jsonDecode(cachedRaw) as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((e) => '${e['userId']}' != userId)
            .toList();
        await db.savePreference('$_cachePrefix$boardId', jsonEncode(list));
      } catch (_) {}
    }
  }
}

/// Uses Cloudflare Worker `/leaderboard/:boardId`, `/leaderboard/publish`, and
/// `/admin/leaderboard/reset` endpoints with local SQLite preference caching
/// for offline resilience.
class CloudflareLeaderboardRepository implements LeaderboardRepository {
  CloudflareLeaderboardRepository({
    required this.db,
    required this.backend,
  });

  final AppDatabase db;
  final CloudflareBackend backend;

  static const _resetPrefix = 'leaderboard.reset:';
  static const _cachePrefix = 'leaderboard.board:';

  Future<Map<String, String>> _prefs() async {
    final rows = await db.select(db.appPreferences).get();
    return {for (final r in rows) r.key: r.value};
  }

  @override
  Future<List<LeaderboardEntry>> fetchTop10(
    String boardId, {
    String? currentUserId,
  }) async {
    final byUser = <String, LeaderboardEntry>{};
    final prefs = await _prefs();
    final cachedRaw = prefs['$_cachePrefix$boardId'];
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final list = jsonDecode(cachedRaw) as List;
        for (final item in list.whereType<Map>()) {
          final parsed = LeaderboardEntry.fromJson(
            Map<String, dynamic>.from(item),
            currentUserId: currentUserId,
          );
          byUser[parsed.userId] = parsed;
        }
      } catch (_) {
        // Ignore corrupt local cache.
      }
    }

    try {
      final data = await backend
          .requestJson(
            'GET',
            '/leaderboard/${Uri.encodeComponent(boardId)}',
          )
          .timeout(const Duration(seconds: 6));

      final rawEntries = data['entries'];
      if (rawEntries is List) {
        byUser.clear();
        for (final item in rawEntries.whereType<Map>()) {
          final parsed = LeaderboardEntry.fromJson(
            Map<String, dynamic>.from(item),
            currentUserId: currentUserId,
          );
          byUser[parsed.userId] = parsed;
        }
        final snapshot = byUser.values.toList()
          ..sort((a, b) => b.hours.compareTo(a.hours));
        await db.savePreference(
          '$_cachePrefix$boardId',
          jsonEncode(
            snapshot.take(kLeaderboardLimit).map((e) => e.toJson()).toList(),
          ),
        );
      }

      final resetNotice = data['resetNotice'];
      if (resetNotice is Map && currentUserId != null) {
        final reason = '${resetNotice['reason'] ?? ''}'.trim();
        if (reason.isNotEmpty) {
          await db.savePreference(
            '$_resetPrefix$boardId:$currentUserId',
            jsonEncode({
              'reason': reason,
              'resetAt': '${resetNotice['createdAt'] ?? ''}',
            }),
          );
        }
      }
    } catch (_) {
      // Remain offline-safe with cached entries.
    }

    final latestPrefs = await _prefs();
    for (final entry in byUser.entries.toList()) {
      final resetRaw = latestPrefs['$_resetPrefix$boardId:${entry.key}'];
      if (resetRaw != null && resetRaw.isNotEmpty) {
        try {
          final r = jsonDecode(resetRaw) as Map<String, dynamic>;
          byUser[entry.key] = LeaderboardEntry(
            userId: entry.value.userId,
            boardId: boardId,
            displayName: entry.value.displayName,
            hours: 0,
            avatar: entry.value.avatar,
            grade: entry.value.grade,
            track: entry.value.track,
            resetReason: '${r['reason'] ?? ''}',
            resetAt: DateTime.tryParse('${r['resetAt'] ?? ''}'),
            updatedAt: entry.value.updatedAt,
            isCurrentUser: entry.value.isCurrentUser,
          );
        } catch (_) {}
      }
    }

    final sorted = byUser.values.where((e) => e.hours > 0).toList()
      ..sort((a, b) {
        final byHours = b.hours.compareTo(a.hours);
        if (byHours != 0) return byHours;
        return a.updatedAt.compareTo(b.updatedAt);
      });

    return sorted.take(kLeaderboardLimit).toList();
  }

  @override
  Future<void> publishWholeHours({
    required String boardId,
    required CloudUser user,
    required int totalMinutes,
  }) async {
    final wholeHours = (totalMinutes ~/ 60).clamp(0, 10000);
    if (wholeHours <= 0) return;

    final existingReset = await fetchResetNotice(boardId, user.id);

    if (!user.isOffline) {
      await backend.requestJson(
        'POST',
        '/leaderboard/publish',
        body: {'boardId': boardId, 'hours': wholeHours},
      );
    }

    final current = await fetchTop10(boardId, currentUserId: user.id);
    final updated = [
      ...current.where((e) => e.userId != user.id),
      LeaderboardEntry(
        userId: user.id,
        boardId: boardId,
        displayName: maskProfanity(user.displayName),
        hours: wholeHours,
        avatar: user.profile.avatar,
        grade: user.profile.grade,
        track: user.profile.subject,
        resetReason: existingReset?.resetReason,
        resetAt: existingReset?.resetAt,
        updatedAt: DateTime.now(),
        isCurrentUser: true,
      ),
    ]..sort((a, b) => b.hours.compareTo(a.hours));

    await db.savePreference(
      '$_cachePrefix$boardId',
      jsonEncode(updated.take(kLeaderboardLimit).map((e) => e.toJson()).toList()),
    );
  }

  @override
  Future<LeaderboardEntry?> fetchResetNotice(String boardId, String userId) async {
    try {
      final data = await backend
          .requestJson(
            'GET',
            '/leaderboard/${Uri.encodeComponent(boardId)}',
          )
          .timeout(const Duration(seconds: 6));
      final resetNotice = data['resetNotice'];
      if (resetNotice is Map) {
        final reason = '${resetNotice['reason'] ?? ''}'.trim();
        if (reason.isNotEmpty) {
          await db.savePreference(
            '$_resetPrefix$boardId:$userId',
            jsonEncode({
              'reason': reason,
              'resetAt': '${resetNotice['createdAt'] ?? ''}',
            }),
          );
          return LeaderboardEntry(
            userId: userId,
            boardId: boardId,
            displayName: '',
            hours: 0,
            resetReason: reason,
            resetAt: DateTime.tryParse('${resetNotice['createdAt'] ?? ''}'),
            updatedAt: DateTime.now(),
            isCurrentUser: true,
          );
        }
      }
    } catch (_) {
      // Fallback to local reset notice cache.
    }

    final prefs = await _prefs();
    final raw = prefs['$_resetPrefix$boardId:$userId'];
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final reason = '${map['reason'] ?? ''}'.trim();
      if (reason.isEmpty) return null;
      return LeaderboardEntry(
        userId: userId,
        boardId: boardId,
        displayName: '',
        hours: 0,
        resetReason: reason,
        resetAt: DateTime.tryParse('${map['resetAt'] ?? ''}'),
        updatedAt: DateTime.now(),
        isCurrentUser: true,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> resetUserScore({
    required String boardId,
    required String userId,
    required String reason,
    String? adminSecret,
  }) async {
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw ArgumentError('Reset reason is required.');
    }
    await db.savePreference(
      '$_resetPrefix$boardId:$userId',
      jsonEncode({
        'reason': cleanReason,
        'resetAt': DateTime.now().toIso8601String(),
      }),
    );

    final prefs = await _prefs();
    final cachedRaw = prefs['$_cachePrefix$boardId'];
    if (cachedRaw != null && cachedRaw.isNotEmpty) {
      try {
        final list = (jsonDecode(cachedRaw) as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((e) => '${e['userId']}' != userId)
            .toList();
        await db.savePreference('$_cachePrefix$boardId', jsonEncode(list));
      } catch (_) {}
    }

    try {
      await backend.requestJson(
        'POST',
        '/admin/leaderboard/reset',
        body: {
          'boardId': boardId,
          'userId': userId,
          'reason': cleanReason,
        },
        extraHeaders: {
          if (adminSecret != null && adminSecret.isNotEmpty)
            'x-admin-secret': adminSecret,
        },
      );
    } catch (_) {
      // Best-effort remote reset; local reset notice & cache removal already applied.
    }
  }
}

final leaderboardRepositoryProvider = Provider<LeaderboardRepository>((ref) {
  final db = ref.watch(databaseProvider);
  final backend = ref.watch(onlineBackendProvider);
  if (backend is CloudflareBackend) {
    return CloudflareLeaderboardRepository(db: db, backend: backend);
  }
  return HybridLeaderboardRepository(db: db, backend: backend);
});
