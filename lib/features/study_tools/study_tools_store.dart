import 'dart:convert';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';
import '../../core/gamification/xp_pet_service.dart';
import '../../data/local/app_database.dart';

/// Preference keys owned by Phase 1 study tools (D-Day, solved test logs,
/// and timer anti-cheat / auto-focus preferences).
///
/// All keys are registered in `CloudSyncService._unscopedSyncPrefs`.
abstract final class StudyToolPrefKeys {
  static const String dday = 'tools.dday';
  static const String testLogs = 'study.testLogs';
  static const String timerPrefs = 'tools.timerPrefs';
  static const String syllabusProgress = 'tools.syllabusProgress';
  static const String dailyMit = 'tools.dailyMit';
  static const String studyGoal = 'tools.studyGoal';
  static const String compassState = 'tools.compassState';
}

/// Default anti-cheat cap for stopwatch (free study) sessions.
const int kMaxStudySessionMinutes = 180; // 3 hours

/// Safe Cloudflare Family DNS host for distraction/adult-content shielding.
const String kFamilyDnsHost = 'family.cloudflare-dns.com';

@immutable
class DDayGoal {
  const DDayGoal({
    required this.title,
    required this.targetDate,
  });

  final String title;
  final DateTime targetDate;

  /// Whole calendar days remaining from [now] (negative if past).
  int daysRemaining([DateTime? now]) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final target = DateTime(targetDate.year, targetDate.month, targetDate.day);
    return target.difference(today).inDays;
  }

  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'targetDate': isoDateKey(targetDate),
  };

  static DDayGoal? fromJson(Map<String, dynamic> json) {
    final rawDate = '${json['targetDate'] ?? ''}'.trim();
    final parsed = parseIsoDateKey(rawDate);
    if (parsed == null) return null;
    final title = '${json['title'] ?? ''}'.trim();
    return DDayGoal(
      title: title.isEmpty ? 'کنکور' : title,
      targetDate: parsed,
    );
  }
}

@immutable
class TestLogEntry {
  const TestLogEntry({
    required this.id,
    required this.subject,
    required this.count,
    required this.date,
    this.sessionId,
    this.note = '',
  });

  final String id;
  final String? sessionId;
  final String subject;
  final int count;
  final String date; // canonical yyyy-MM-dd
  final String note;

  Map<String, dynamic> toJson() => {
    'id': id,
    if (sessionId != null && sessionId!.isNotEmpty) 'sessionId': sessionId,
    'subject': subject.trim(),
    'count': count,
    'date': date,
    if (note.trim().isNotEmpty) 'note': note.trim(),
  };

  static TestLogEntry? fromJson(Map<String, dynamic> json) {
    final count = (json['count'] as num?)?.toInt() ?? 0;
    final date = '${json['date'] ?? ''}'.trim();
    if (count <= 0 || parseIsoDateKey(date) == null) return null;
    final id = '${json['id'] ?? ''}'.trim();
    return TestLogEntry(
      id: id.isEmpty ? const Uuid().v4() : id,
      sessionId: json['sessionId'] as String?,
      subject: '${json['subject'] ?? 'مطالعه آزاد'}'.trim(),
      count: count.clamp(1, 5000),
      date: date,
      note: '${json['note'] ?? ''}'.trim(),
    );
  }
}

@immutable
class TimerPrefs {
  const TimerPrefs({
    this.autoFocusLock = false,
    this.sessionCapMinutes = kMaxStudySessionMinutes,
  });

  final bool autoFocusLock;
  final int sessionCapMinutes;

  TimerPrefs copyWith({
    bool? autoFocusLock,
    int? sessionCapMinutes,
  }) => TimerPrefs(
    autoFocusLock: autoFocusLock ?? this.autoFocusLock,
    sessionCapMinutes: (sessionCapMinutes ?? this.sessionCapMinutes).clamp(
      30,
      360,
    ),
  );

  Map<String, dynamic> toJson() => {
    'autoFocusLock': autoFocusLock,
    'sessionCapMinutes': sessionCapMinutes,
  };

  factory TimerPrefs.fromJson(Map<String, dynamic> json) => TimerPrefs(
    autoFocusLock: json['autoFocusLock'] == true,
    sessionCapMinutes:
        ((json['sessionCapMinutes'] as num?)?.toInt() ??
                kMaxStudySessionMinutes)
            .clamp(30, 360),
  );
}

DDayGoal? loadDDay(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != StudyToolPrefKeys.dday || pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is Map) {
        return DDayGoal.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return null;
    }
  }
  return null;
}

List<TestLogEntry> loadTestLogs(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != StudyToolPrefKeys.testLogs || pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! List) return const <TestLogEntry>[];
      final out = <TestLogEntry>[];
      for (final item in decoded) {
        if (item is Map) {
          final parsed = TestLogEntry.fromJson(Map<String, dynamic>.from(item));
          if (parsed != null) out.add(parsed);
        }
      }
      return out;
    } catch (_) {
      return const <TestLogEntry>[];
    }
  }
  return const <TestLogEntry>[];
}

TimerPrefs loadTimerPrefs(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != StudyToolPrefKeys.timerPrefs || pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is Map) {
        return TimerPrefs.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return const TimerPrefs();
    }
  }
  return const TimerPrefs();
}

int sumTestLogsInWindow(
  List<TestLogEntry> logs, {
  required DateTime start,
  required DateTime end,
  String subject = 'all',
}) {
  final startDay = DateTime(start.year, start.month, start.day);
  final endDay = DateTime(end.year, end.month, end.day);
  var total = 0;
  for (final log in logs) {
    final day = parseIsoDateKey(log.date);
    if (day == null || day.isBefore(startDay) || day.isAfter(endDay)) continue;
    if (subject != 'all' && log.subject.trim() != subject.trim()) continue;
    total += log.count;
  }
  return total;
}

Future<String?> _readStudyPref(AppDatabase db, String key) async {
  final row = await (db.select(
    db.appPreferences,
  )..where((p) => p.key.equals(key))).getSingleOrNull();
  return row?.value;
}

Future<void> _writeStudyPref(AppDatabase db, String key, String value) async {
  await db.into(db.appPreferences).insertOnConflictUpdate(
    AppPreferencesCompanion(key: Value(key), value: Value(value)),
  );
}

Future<void> saveDDay(AppDatabase db, DDayGoal? goal) async {
  if (goal == null) {
    await _writeStudyPref(db, StudyToolPrefKeys.dday, '');
    return;
  }
  await _writeStudyPref(db, StudyToolPrefKeys.dday, jsonEncode(goal.toJson()));
}

Future<void> appendTestLog(AppDatabase db, TestLogEntry entry) async {
  if (entry.count <= 0) return;
  final raw = await _readStudyPref(db, StudyToolPrefKeys.testLogs);
  final items = <Map<String, dynamic>>[];
  if (raw != null && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final row in decoded.whereType<Map>()) {
          items.add(Map<String, dynamic>.from(row));
        }
      }
    } catch (_) {}
  }
  items.add(entry.toJson());
  await _writeStudyPref(db, StudyToolPrefKeys.testLogs, jsonEncode(items));
}

Future<void> saveTimerPrefs(AppDatabase db, TimerPrefs prefs) async {
  await _writeStudyPref(
    db,
    StudyToolPrefKeys.timerPrefs,
    jsonEncode(prefs.toJson()),
  );
}

// =============================================================================
// Phase 2 — Daily MIT, Reality Check & Syllabus Progress
// =============================================================================

@immutable
class DailyMit {
  const DailyMit({
    required this.title,
    required this.dateKey,
    this.completed = false,
  });

  final String title;
  final String dateKey; // canonical yyyy-MM-dd
  final bool completed;

  bool isForToday([DateTime? now]) => dateKey == isoDateKey(now ?? DateTime.now());

  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'dateKey': dateKey,
    'completed': completed,
  };

  static DailyMit? fromJson(Map<String, dynamic> json) {
    final title = '${json['title'] ?? ''}'.trim();
    final dateKey = '${json['dateKey'] ?? ''}'.trim();
    if (title.isEmpty || parseIsoDateKey(dateKey) == null) return null;
    return DailyMit(
      title: title,
      dateKey: dateKey,
      completed: json['completed'] == true,
    );
  }
}

@immutable
class StudyGoalPrefs {
  const StudyGoalPrefs({this.dailyMinutes = 240});

  /// Daily study goal in minutes (default 4 hours = 240 min).
  final int dailyMinutes;

  Map<String, dynamic> toJson() => {'dailyMinutes': dailyMinutes};

  factory StudyGoalPrefs.fromJson(Map<String, dynamic> json) => StudyGoalPrefs(
    dailyMinutes: ((json['dailyMinutes'] as num?)?.toInt() ?? 240).clamp(
      30,
      960,
    ),
  );
}

@immutable
class RealityCheckResult {
  const RealityCheckResult({
    required this.goalMinutes,
    required this.studiedTodayMinutes,
    required this.remainingGoalMinutes,
    required this.minutesUntilMidnight,
    required this.isUnrealistic,
    required this.isGoalMet,
  });

  final int goalMinutes;
  final int studiedTodayMinutes;
  final int remainingGoalMinutes;
  final int minutesUntilMidnight;
  final bool isUnrealistic;
  final bool isGoalMet;
}

int remainingMinutesUntilMidnight([DateTime? now]) {
  final ref = now ?? DateTime.now();
  final midnight = DateTime(ref.year, ref.month, ref.day + 1);
  return midnight.difference(ref).inMinutes.clamp(0, 1440);
}

RealityCheckResult computeRealityCheck({
  required int goalMinutes,
  required int studiedTodayMinutes,
  DateTime? now,
}) {
  final remainingGoal = (goalMinutes - studiedTodayMinutes).clamp(0, 1440);
  final untilMidnight = remainingMinutesUntilMidnight(now);
  return RealityCheckResult(
    goalMinutes: goalMinutes,
    studiedTodayMinutes: studiedTodayMinutes,
    remainingGoalMinutes: remainingGoal,
    minutesUntilMidnight: untilMidnight,
    isGoalMet: remainingGoal == 0,
    isUnrealistic: remainingGoal > 0 && remainingGoal > untilMidnight,
  );
}

@immutable
class SyllabusItemProgress {
  const SyllabusItemProgress({
    this.completed = false,
    this.solvedTests = 0,
    this.lastDate,
  });

  final bool completed;
  final int solvedTests;
  final String? lastDate;

  Map<String, dynamic> toJson() => {
    'completed': completed,
    if (solvedTests > 0) 'solvedTests': solvedTests,
    if (lastDate != null && lastDate!.isNotEmpty) 'lastDate': lastDate,
  };

  factory SyllabusItemProgress.fromJson(Map<String, dynamic> json) =>
      SyllabusItemProgress(
        completed: json['completed'] == true,
        solvedTests: ((json['solvedTests'] as num?)?.toInt() ?? 0).clamp(
          0,
          50000,
        ),
        lastDate: json['lastDate'] as String?,
      );
}

DailyMit? loadDailyMit(List<AppPreference> prefs, [DateTime? now]) {
  for (final pref in prefs) {
    if (pref.key != StudyToolPrefKeys.dailyMit || pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is Map) {
        final mit = DailyMit.fromJson(Map<String, dynamic>.from(decoded));
        if (mit != null && mit.isForToday(now)) return mit;
      }
    } catch (_) {
      return null;
    }
  }
  return null;
}

Future<void> saveDailyMit(AppDatabase db, DailyMit? mit) async {
  if (mit == null || mit.title.trim().isEmpty) {
    await _writeStudyPref(db, StudyToolPrefKeys.dailyMit, '');
    return;
  }
  await _writeStudyPref(
    db,
    StudyToolPrefKeys.dailyMit,
    jsonEncode(mit.toJson()),
  );
}

StudyGoalPrefs loadStudyGoal(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != StudyToolPrefKeys.studyGoal || pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is Map) {
        return StudyGoalPrefs.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return const StudyGoalPrefs();
    }
  }
  return const StudyGoalPrefs();
}

Future<void> saveStudyGoal(AppDatabase db, StudyGoalPrefs goal) async {
  await _writeStudyPref(
    db,
    StudyToolPrefKeys.studyGoal,
    jsonEncode(goal.toJson()),
  );
}

Map<String, SyllabusItemProgress> loadSyllabusProgress(
  List<AppPreference> prefs,
) {
  for (final pref in prefs) {
    if (pref.key != StudyToolPrefKeys.syllabusProgress ||
        pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! Map) return const {};
      final out = <String, SyllabusItemProgress>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map) {
          out['${entry.key}'] = SyllabusItemProgress.fromJson(
            Map<String, dynamic>.from(entry.value as Map),
          );
        }
      }
      return out;
    } catch (_) {
      return const {};
    }
  }
  return const {};
}

Future<void> toggleSyllabusSubtopic(
  AppDatabase db, {
  required String subtopicKey,
  required bool completed,
  DateTime? now,
}) async {
  final raw = await _readStudyPref(db, StudyToolPrefKeys.syllabusProgress);
  final map = <String, dynamic>{};
  if (raw != null && raw.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        map.addAll(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
  }
  final existing = map[subtopicKey];
  final prev = existing is Map
      ? SyllabusItemProgress.fromJson(Map<String, dynamic>.from(existing))
      : const SyllabusItemProgress();
  final updated = SyllabusItemProgress(
    completed: completed,
    solvedTests: prev.solvedTests,
    lastDate: completed ? isoDateKey(now ?? DateTime.now()) : prev.lastDate,
  );
  map[subtopicKey] = updated.toJson();
  await _writeStudyPref(db, StudyToolPrefKeys.syllabusProgress, jsonEncode(map));
}

@immutable
class CompassFeedbackState {
  const CompassFeedbackState({
    this.snoozedUntilMs = 0,
    this.likedSubjectIds = const [],
    this.dislikedSubjectIds = const [],
  });

  final int snoozedUntilMs;
  final List<String> likedSubjectIds;
  final List<String> dislikedSubjectIds;

  bool isSnoozed([DateTime? now]) =>
      snoozedUntilMs > (now ?? DateTime.now()).millisecondsSinceEpoch;

  Map<String, dynamic> toJson() => {
    if (snoozedUntilMs > 0) 'snoozedUntilMs': snoozedUntilMs,
    if (likedSubjectIds.isNotEmpty) 'liked': likedSubjectIds,
    if (dislikedSubjectIds.isNotEmpty) 'disliked': dislikedSubjectIds,
  };

  factory CompassFeedbackState.fromJson(Map<String, dynamic> json) =>
      CompassFeedbackState(
        snoozedUntilMs: (json['snoozedUntilMs'] as num?)?.toInt() ?? 0,
        likedSubjectIds: (json['liked'] is List)
            ? (json['liked'] as List).map((e) => '$e').toList()
            : const [],
        dislikedSubjectIds: (json['disliked'] is List)
            ? (json['disliked'] as List).map((e) => '$e').toList()
            : const [],
      );
}

CompassFeedbackState loadCompassState(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != StudyToolPrefKeys.compassState ||
        pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is Map) {
        return CompassFeedbackState.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {
      return const CompassFeedbackState();
    }
  }
  return const CompassFeedbackState();
}

Future<void> saveCompassState(AppDatabase db, CompassFeedbackState state) async {
  await _writeStudyPref(
    db,
    StudyToolPrefKeys.compassState,
    jsonEncode(state.toJson()),
  );
}
