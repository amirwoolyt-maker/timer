import 'dart:convert';
import '../../data/local/app_database.dart';

/// Device-local metadata for an alarm (sound selection, clip trim range,
/// vibration toggle, and delete-after-solving behavior).
///
/// Stored in `AppPreferences` under `alarm.meta:<alarmId>` so the Drift schema
/// and Cloudflare D1 sync contract stay 100% backward-compatible.
class AlarmMeta {
  const AlarmMeta({
    this.vibrate = true,
    this.deleteAfterFiring = false,
    this.soundType = 'default',
    this.soundTitle = '',
    this.soundUri,
    this.soundStartMs = 0,
    this.soundEndMs = 0,
    this.soundDurationMs = 0,
  });

  final bool vibrate;
  final bool deleteAfterFiring;

  /// One of `'default'`, `'system'`, or `'custom'`.
  final String soundType;
  final String soundTitle;
  final String? soundUri;
  final int soundStartMs;
  final int soundEndMs;
  final int soundDurationMs;

  bool get hasCustomTrim =>
      soundDurationMs > 0 &&
      (soundStartMs > 0 || (soundEndMs > 0 && soundEndMs < soundDurationMs));

  String displaySoundTitle({bool english = false}) {
    final trimmed = soundTitle.trim();
    if (soundType == 'default' || trimmed.isEmpty) {
      return english ? 'Default alarm sound' : 'آهنگ زنگ پیش‌فرض';
    }
    if (soundType == 'system') {
      return english ? 'Default ($trimmed)' : 'آهنگ پیش‌فرض ($trimmed)';
    }
    return trimmed;
  }

  AlarmMeta copyWith({
    bool? vibrate,
    bool? deleteAfterFiring,
    String? soundType,
    String? soundTitle,
    String? soundUri,
    bool clearSoundUri = false,
    int? soundStartMs,
    int? soundEndMs,
    int? soundDurationMs,
  }) => AlarmMeta(
    vibrate: vibrate ?? this.vibrate,
    deleteAfterFiring: deleteAfterFiring ?? this.deleteAfterFiring,
    soundType: soundType ?? this.soundType,
    soundTitle: soundTitle ?? this.soundTitle,
    soundUri: clearSoundUri ? null : soundUri ?? this.soundUri,
    soundStartMs: soundStartMs ?? this.soundStartMs,
    soundEndMs: soundEndMs ?? this.soundEndMs,
    soundDurationMs: soundDurationMs ?? this.soundDurationMs,
  );

  Map<String, Object?> toJson() => {
    'vibrate': vibrate,
    'deleteAfterFiring': deleteAfterFiring,
    'soundType': soundType,
    'soundTitle': soundTitle,
    if (soundUri != null) 'soundUri': soundUri,
    'soundStartMs': soundStartMs,
    'soundEndMs': soundEndMs,
    'soundDurationMs': soundDurationMs,
  };

  static String prefKey(String alarmId) => 'alarm.meta:$alarmId';

  static AlarmMeta fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const AlarmMeta();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const AlarmMeta();
      final type = decoded['soundType'];
      return AlarmMeta(
        vibrate: decoded['vibrate'] is bool ? decoded['vibrate'] as bool : true,
        deleteAfterFiring: decoded['deleteAfterFiring'] == true,
        soundType: type == 'system' || type == 'custom' ? type as String : 'default',
        soundTitle: (decoded['soundTitle'] as String?) ?? '',
        soundUri: decoded['soundUri'] as String?,
        soundStartMs: (decoded['soundStartMs'] as num?)?.toInt() ?? 0,
        soundEndMs: (decoded['soundEndMs'] as num?)?.toInt() ?? 0,
        soundDurationMs: (decoded['soundDurationMs'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const AlarmMeta();
    }
  }

  static AlarmMeta fromPreferences(List<AppPreference> prefs, String alarmId) {
    final key = prefKey(alarmId);
    for (final row in prefs) {
      if (row.key == key) return fromJsonString(row.value);
    }
    return const AlarmMeta();
  }

  static Future<AlarmMeta> load(AppDatabase db, String alarmId) async {
    final row = await (db.select(
      db.appPreferences,
    )..where((p) => p.key.equals(prefKey(alarmId)))).getSingleOrNull();
    return fromJsonString(row?.value);
  }

  static Future<void> save(AppDatabase db, String alarmId, AlarmMeta meta) =>
      db.savePreference(prefKey(alarmId), jsonEncode(meta.toJson()));

  static Future<void> remove(AppDatabase db, String alarmId) =>
      (db.delete(db.appPreferences)..where((p) => p.key.equals(prefKey(alarmId)))).go();
}
