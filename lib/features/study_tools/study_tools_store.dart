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
