/// Typed identifiers for all 7 boolean notification toggles.
enum NotificationToggle {
  studyBlockReminders,
  breakReminders,
  dailySummary,
  sound,
  vibration,
  dndFocusMode,
  quietHours,
}

/// Immutable notification and break-timer preferences for Konkoor planning.
class NotificationSettings {
  const NotificationSettings({
    this.studyBlockRemindersEnabled = true,
    this.breakRemindersEnabled = true,
    this.dailySummaryEnabled = true,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
    this.dndFocusModeEnabled = false,
    this.reminderMinutesBefore = 10,
    this.shortBreakMinutes = 10,
    this.longBreakMinutes = 25,
    this.sessionsBeforeLongBreak = 4,
    this.dailySummaryHour = 21,
    this.dailySummaryMinute = 0,
    this.quietHoursEnabled = false,
    this.quietStartMinutes = 23 * 60,
    this.quietEndMinutes = 7 * 60,
    this.updatedAt,
  });

  final bool studyBlockRemindersEnabled;
  final bool breakRemindersEnabled;
  final bool dailySummaryEnabled;
  final bool soundEnabled;
  final bool vibrationEnabled;
  final bool dndFocusModeEnabled;
  final int reminderMinutesBefore;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int sessionsBeforeLongBreak;
  final int dailySummaryHour;
  final int dailySummaryMinute;
  final bool quietHoursEnabled;

  /// Minutes since midnight when quiet hours begin (`0..1439`).
  final int quietStartMinutes;

  /// Minutes since midnight when quiet hours end (`0..1440`).
  final int quietEndMinutes;

  final DateTime? updatedAt;

  /// Returns the current value of the given boolean [toggle].
  bool valueOf(NotificationToggle toggle) => switch (toggle) {
    NotificationToggle.studyBlockReminders => studyBlockRemindersEnabled,
    NotificationToggle.breakReminders => breakRemindersEnabled,
    NotificationToggle.dailySummary => dailySummaryEnabled,
    NotificationToggle.sound => soundEnabled,
    NotificationToggle.vibration => vibrationEnabled,
    NotificationToggle.dndFocusMode => dndFocusModeEnabled,
    NotificationToggle.quietHours => quietHoursEnabled,
  };

  /// Returns a copy with [toggle] set to [enabled].
  NotificationSettings withToggle(NotificationToggle toggle, bool enabled) =>
      switch (toggle) {
        NotificationToggle.studyBlockReminders => copyWith(
          studyBlockRemindersEnabled: enabled,
        ),
        NotificationToggle.breakReminders => copyWith(
          breakRemindersEnabled: enabled,
        ),
        NotificationToggle.dailySummary => copyWith(
          dailySummaryEnabled: enabled,
        ),
        NotificationToggle.sound => copyWith(soundEnabled: enabled),
        NotificationToggle.vibration => copyWith(vibrationEnabled: enabled),
        NotificationToggle.dndFocusMode => copyWith(
          dndFocusModeEnabled: enabled,
        ),
        NotificationToggle.quietHours => copyWith(quietHoursEnabled: enabled),
      };

  /// Returns `true` when [time] falls inside the configured quiet-hours window.
  ///
  /// Handles both same-day spans (e.g. `13:00`–`15:00`) and overnight spans
  /// (e.g. `23:00`–`07:00`). Start is inclusive and end is exclusive.
  /// Returns `false` when [quietHoursEnabled] is `false` or start equals end.
  bool isInQuietHours(DateTime time) {
    if (!quietHoursEnabled) return false;
    final current = time.hour * 60 + time.minute;
    final start = quietStartMinutes.clamp(0, 1439);
    final end = quietEndMinutes.clamp(0, 1440);
    if (start == end) return false;
    if (start < end) {
      return current >= start && current < end;
    }
    return current >= start || current < end;
  }

  NotificationSettings copyWith({
    bool? studyBlockRemindersEnabled,
    bool? breakRemindersEnabled,
    bool? dailySummaryEnabled,
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? dndFocusModeEnabled,
    int? reminderMinutesBefore,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? sessionsBeforeLongBreak,
    int? dailySummaryHour,
    int? dailySummaryMinute,
    bool? quietHoursEnabled,
    int? quietStartMinutes,
    int? quietEndMinutes,
    DateTime? updatedAt,
  }) {
    return NotificationSettings(
      studyBlockRemindersEnabled:
          studyBlockRemindersEnabled ?? this.studyBlockRemindersEnabled,
      breakRemindersEnabled:
          breakRemindersEnabled ?? this.breakRemindersEnabled,
      dailySummaryEnabled: dailySummaryEnabled ?? this.dailySummaryEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
      dndFocusModeEnabled: dndFocusModeEnabled ?? this.dndFocusModeEnabled,
      reminderMinutesBefore:
          reminderMinutesBefore ?? this.reminderMinutesBefore,
      shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
      longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
      sessionsBeforeLongBreak:
          sessionsBeforeLongBreak ?? this.sessionsBeforeLongBreak,
      dailySummaryHour: dailySummaryHour ?? this.dailySummaryHour,
      dailySummaryMinute: dailySummaryMinute ?? this.dailySummaryMinute,
      quietHoursEnabled: quietHoursEnabled ?? this.quietHoursEnabled,
      quietStartMinutes: quietStartMinutes ?? this.quietStartMinutes,
      quietEndMinutes: quietEndMinutes ?? this.quietEndMinutes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'studyBlockRemindersEnabled': studyBlockRemindersEnabled,
    'breakRemindersEnabled': breakRemindersEnabled,
    'dailySummaryEnabled': dailySummaryEnabled,
    'soundEnabled': soundEnabled,
    'vibrationEnabled': vibrationEnabled,
    'dndFocusModeEnabled': dndFocusModeEnabled,
    'reminderMinutesBefore': reminderMinutesBefore,
    'shortBreakMinutes': shortBreakMinutes,
    'longBreakMinutes': longBreakMinutes,
    'sessionsBeforeLongBreak': sessionsBeforeLongBreak,
    'dailySummaryHour': dailySummaryHour,
    'dailySummaryMinute': dailySummaryMinute,
    'quietHoursEnabled': quietHoursEnabled,
    'quietStartMinutes': quietStartMinutes,
    'quietEndMinutes': quietEndMinutes,
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    final rawUpdated = json['updatedAt'];
    DateTime? updatedAt;
    if (rawUpdated is String && rawUpdated.trim().isNotEmpty) {
      updatedAt = DateTime.tryParse(rawUpdated.trim());
    } else if (rawUpdated is num) {
      updatedAt = _safeDateTimeFromMillis(rawUpdated);
    }

    int intOr(String key, int fallback, int min, int max) {
      final value = json[key];
      if (value is int) return value.clamp(min, max);
      if (value is num && value.isFinite) return value.toInt().clamp(min, max);
      return fallback;
    }

    bool boolOr(String key, bool fallback) {
      final value = json[key];
      if (value is bool) return value;
      return fallback;
    }

    return NotificationSettings(
      studyBlockRemindersEnabled: boolOr('studyBlockRemindersEnabled', true),
      breakRemindersEnabled: boolOr('breakRemindersEnabled', true),
      dailySummaryEnabled: boolOr('dailySummaryEnabled', true),
      soundEnabled: boolOr('soundEnabled', true),
      vibrationEnabled: boolOr('vibrationEnabled', true),
      dndFocusModeEnabled: boolOr('dndFocusModeEnabled', false),
      reminderMinutesBefore: intOr('reminderMinutesBefore', 10, 0, 180),
      shortBreakMinutes: intOr('shortBreakMinutes', 10, 1, 120),
      longBreakMinutes: intOr('longBreakMinutes', 25, 1, 240),
      sessionsBeforeLongBreak: intOr('sessionsBeforeLongBreak', 4, 1, 20),
      dailySummaryHour: intOr('dailySummaryHour', 21, 0, 23),
      dailySummaryMinute: intOr('dailySummaryMinute', 0, 0, 59),
      quietHoursEnabled: boolOr('quietHoursEnabled', false),
      quietStartMinutes: intOr('quietStartMinutes', 23 * 60, 0, 1439),
      quietEndMinutes: intOr('quietEndMinutes', 7 * 60, 0, 1440),
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is NotificationSettings &&
        other.studyBlockRemindersEnabled == studyBlockRemindersEnabled &&
        other.breakRemindersEnabled == breakRemindersEnabled &&
        other.dailySummaryEnabled == dailySummaryEnabled &&
        other.soundEnabled == soundEnabled &&
        other.vibrationEnabled == vibrationEnabled &&
        other.dndFocusModeEnabled == dndFocusModeEnabled &&
        other.reminderMinutesBefore == reminderMinutesBefore &&
        other.shortBreakMinutes == shortBreakMinutes &&
        other.longBreakMinutes == longBreakMinutes &&
        other.sessionsBeforeLongBreak == sessionsBeforeLongBreak &&
        other.dailySummaryHour == dailySummaryHour &&
        other.dailySummaryMinute == dailySummaryMinute &&
        other.quietHoursEnabled == quietHoursEnabled &&
        other.quietStartMinutes == quietStartMinutes &&
        other.quietEndMinutes == quietEndMinutes &&
        other.updatedAt == updatedAt;
  }

  @override
  int get hashCode => Object.hash(
    studyBlockRemindersEnabled,
    breakRemindersEnabled,
    dailySummaryEnabled,
    soundEnabled,
    vibrationEnabled,
    dndFocusModeEnabled,
    reminderMinutesBefore,
    shortBreakMinutes,
    longBreakMinutes,
    sessionsBeforeLongBreak,
    dailySummaryHour,
    dailySummaryMinute,
    quietHoursEnabled,
    quietStartMinutes,
    quietEndMinutes,
    updatedAt,
  );

  @override
  String toString() =>
      'NotificationSettings(reminders: $studyBlockRemindersEnabled, '
      'breaks: $breakRemindersEnabled, summary: $dailySummaryEnabled, '
      'sound: $soundEnabled, vibration: $vibrationEnabled, '
      'dnd: $dndFocusModeEnabled, quietHours: $quietHoursEnabled '
      '$quietStartMinutes-$quietEndMinutes)';
}

const int _kMaxEpochMillis = 8640000000000000;

DateTime? _safeDateTimeFromMillis(num value) {
  if (!value.isFinite) return null;
  final millis = value.toInt();
  if (millis < -_kMaxEpochMillis || millis > _kMaxEpochMillis) return null;
  return DateTime.fromMillisecondsSinceEpoch(millis);
}
