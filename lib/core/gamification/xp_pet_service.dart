import 'dart:convert';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import '../../data/local/app_database.dart';
import '../utils/formatters.dart';

/// Fixed maximum level cap (strictly 8 challenging levels).
const int kMaxXpLevel = 8;

/// Cumulative XP thresholds required to reach each level (`1..8`).
///
/// Tuned so reaching Level 2 takes at least ~10 full high-effort days
/// (`~1,200–1,500 XP/day`), and reaching Level 8 (`900,000 XP`) is a true
/// long-term milestone:
/// - Level 1 -> 2: `15,000` XP (total `15,000`)
/// - Level 2 -> 3: `30,000` XP (total `45,000`)
/// - Level 3 -> 4: `55,000` XP (total `100,000`)
/// - Level 4 -> 5: `90,000` XP (total `190,000`)
/// - Level 5 -> 6: `140,000` XP (total `330,000`)
/// - Level 6 -> 7: `220,000` XP (total `550,000`)
/// - Level 7 -> 8: `350,000` XP (total `900,000`)
const List<int> kXpLevelCumulativeThresholds = <int>[
  0,
  15000,
  45000,
  100000,
  190000,
  330000,
  550000,
  900000,
];

/// Step XP required to advance from level `L` (`1..8`) to `L + 1`.
/// Level 8 is the cap (`0` remaining).
const List<int> kXpLevelStepRequirements = <int>[
  15000,
  30000,
  55000,
  90000,
  140000,
  220000,
  350000,
  0,
];

/// Formats an integer XP value with thousands separators (`15,000` / `۱۵٬۰۰۰`).
String formatXpNumber(int value, {bool english = false}) {
  final sign = value < 0 ? '-' : '';
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final posFromRight = digits.length - i;
    if (i > 0 && posFromRight % 3 == 0) {
      buffer.write(english ? ',' : '٬');
    }
    buffer.write(digits[i]);
  }
  final formatted = '$sign$buffer';
  return english ? formatted : faDigits(formatted);
}

/// Preference keys owned by the unified gamification system.
///
/// All keys start with `gamification.` so `CloudSyncService` clears them on
/// account switch via `_unscopedSyncPrefPrefixes`.
abstract final class GamificationPrefKeys {
  static const String prefix = 'gamification.';
  static const String pet = 'gamification.pet';
  static const String loginDays = 'gamification.loginDays';
  static const String alarmSolved = 'gamification.alarmSolved';
  static const String leaderboardRewards = 'gamification.leaderboardRewards';
  static const String questAwards = 'gamification.questAwards';
}

/// Single immutable source of truth for ALL XP awards in Rahyar.
///
/// Users cannot edit or define custom XP values anywhere in the app.
abstract final class XpRules {
  // Core daily & consistency actions
  static const int dailyLogin = 15;
  static const int taskCompleted = 20;
  static const int studyMinute = 2;
  static const int fullHourBonus = 20;
  static const int habitCheckIn = 12;
  static const int habitWeekStreakBonus = 30;

  // Fixed system quests (daily & weekly)
  static const int dailyTasksQuest = 45;
  static const int dailyStudyQuest = 50;
  static const int dailyHabitsQuest = 30;
  static const int weeklyTasksQuest = 120;
  static const int weeklyStudyQuest = 150;
  static const int weeklyNotesQuest = 60;

  // Personal quests (flat fixed reward; legacy manual `xp` values ignored)
  static const int personalQuestCompleted = 40;
  static const int maxPersonalQuestsPerDay = 3;
  static const int maxLegacyPersonalQuests = 10;

  // Projects, weekly planner, notes & smart alarms
  static const int projectMilestone = 60;
  static const int projectCompletedBonus = 100;
  static const int plannerBlockCompleted = 20;
  static const int noteActive = 15;
  static const int maxNotesCount = 50;
  static const int alarmChallengeSolved = 25;
  static const int maxAlarmsPerDay = 5;

  // Streak milestone bonuses (awarded once per longest consecutive run)
  static const Map<int, int> streakMilestones = <int, int>{
    3: 75,
    7: 200,
    14: 450,
    30: 1000,
    60: 2200,
    100: 4500,
  };

  /// Escalating bonus awarded on each consecutive active day (`streakDay >= 2`).
  /// Maintaining a streak yields substantially more XP than isolated days.
  static int streakDailyBonus(int streakDay) {
    if (streakDay >= 30) return 40;
    if (streakDay >= 14) return 30;
    if (streakDay >= 7) return 20;
    if (streakDay >= 2) return 10;
    return 0;
  }

  /// Fixed Top-10 leaderboard bonuses per ISO week per board (`rank 1..10`).
  /// Applies to every leaderboard board: Pomodoro, general subjects,
  /// specialized track subjects, and university majors.
  static const List<int> leaderboardTop10Bonuses = <int>[
    250, // #1
    200, // #2
    160, // #3
    130, // #4
    110, // #5
    95, // #6
    80, // #7
    70, // #8
    60, // #9
    50, // #10
  ];

  static int leaderboardBonusForRank(int rank) {
    if (rank < 1 || rank > leaderboardTop10Bonuses.length) return 0;
    return leaderboardTop10Bonuses[rank - 1];
  }

  /// Fixed XP lookup for built-in system quest IDs. Unknown IDs yield `0`.
  static int questXpById(String questId) => switch (questId) {
    'daily_tasks' => dailyTasksQuest,
    'daily_study' => dailyStudyQuest,
    'daily_habits' => dailyHabitsQuest,
    'weekly_tasks' => weeklyTasksQuest,
    'weekly_study' => weeklyStudyQuest,
    'weekly_notes' => weeklyNotesQuest,
    _ => 0,
  };

  static const Set<String> dailyQuestIds = <String>{
    'daily_tasks',
    'daily_study',
    'daily_habits',
  };

  static const Set<String> weeklyQuestIds = <String>{
    'weekly_tasks',
    'weekly_study',
    'weekly_notes',
  };
}

/// Evolution stages for the user's study companion pet, mapped across levels `1..8`.
enum PetStage {
  egg,
  sprout,
  companion,
  guardian,
  legend;

  static PetStage forLevel(int level) {
    if (level >= 8) return PetStage.legend;
    if (level >= 7) return PetStage.guardian;
    if (level >= 5) return PetStage.companion;
    if (level >= 3) return PetStage.sprout;
    return PetStage.egg;
  }

  String label({bool english = false}) => switch (this) {
    PetStage.egg => english ? 'Mystic Egg' : 'تخم همراه',
    PetStage.sprout => english ? 'Little Sprout' : 'جوانهٔ کنجکاو',
    PetStage.companion => english ? 'Study Buddy' : 'هم‌مسیر پویا',
    PetStage.guardian => english ? 'Focus Guardian' : 'نگهبان تمرکز',
    PetStage.legend => english ? 'Cosmic Legend' : 'افسانهٔ کیهانی',
  };
}

/// Commands for interacting with the Pet Companion state machine.
enum PetActionCommand {
  feed,
  studyBoost,
  evolveOnLevelUp,
  equip,
  syncPetState,
}

@immutable
class PetCompanion {
  const PetCompanion({
    this.id = 'default_pet',
    this.name = 'راهیارک',
    this.species = 'starlight_owl',
    this.stage = PetStage.egg,
    this.level = 1,
    this.mood = 80,
    this.energy = 80,
    this.equippedAccessory,
    this.lastFedAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String species;
  final PetStage stage;
  final int level;
  final int mood;
  final int energy;
  final String? equippedAccessory;
  final DateTime? lastFedAt;
  final DateTime? updatedAt;

  String displayName({required bool english}) =>
      (english && name == 'راهیارک') ? 'Rahyarak' : name;

  PetCompanion copyWith({
    String? id,
    String? name,
    String? species,
    PetStage? stage,
    int? level,
    int? mood,
    int? energy,
    String? equippedAccessory,
    bool clearAccessory = false,
    DateTime? lastFedAt,
    DateTime? updatedAt,
  }) {
    return PetCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      species: species ?? this.species,
      stage: stage ?? this.stage,
      level: level ?? this.level,
      mood: mood ?? this.mood,
      energy: energy ?? this.energy,
      equippedAccessory: clearAccessory
          ? null
          : (equippedAccessory ?? this.equippedAccessory),
      lastFedAt: lastFedAt ?? this.lastFedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'species': species,
    'stage': stage.name,
    'level': level,
    'mood': mood,
    'energy': energy,
    if (equippedAccessory != null) 'equippedAccessory': equippedAccessory,
    if (lastFedAt != null) 'lastFedAt': lastFedAt!.toUtc().toIso8601String(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  factory PetCompanion.fromJson(Map<String, dynamic> json) {
    final stageName = '${json['stage'] ?? 'egg'}';
    final stage = PetStage.values.firstWhere(
      (s) => s.name == stageName,
      orElse: () => PetStage.egg,
    );
    return PetCompanion(
      id: '${json['id'] ?? 'default_pet'}',
      name: '${json['name'] ?? 'راهیارک'}',
      species: '${json['species'] ?? 'starlight_owl'}',
      stage: stage,
      level: (json['level'] as num?)?.toInt().clamp(1, kMaxXpLevel) ?? 1,
      mood: (json['mood'] as num?)?.toInt().clamp(0, 100) ?? 80,
      energy: (json['energy'] as num?)?.toInt().clamp(0, 100) ?? 80,
      equippedAccessory: json['equippedAccessory'] as String?,
      lastFedAt: json['lastFedAt'] is String
          ? DateTime.tryParse(json['lastFedAt'] as String)
          : null,
      updatedAt: json['updatedAt'] is String
          ? DateTime.tryParse(json['updatedAt'] as String)
          : null,
    );
  }
}

/// Applies a [PetActionCommand] to [pet] and returns the updated state.
PetCompanion applyPetCommand(
  PetCompanion pet,
  PetActionCommand command, {
  int? newLevel,
  String? accessoryId,
  DateTime? now,
}) {
  final timestamp = (now ?? DateTime.now()).toUtc();
  final targetLevel = (newLevel ?? pet.level).clamp(1, kMaxXpLevel);

  switch (command) {
    case PetActionCommand.feed:
      return pet.copyWith(
        energy: (pet.energy + 25).clamp(0, 100),
        mood: (pet.mood + 15).clamp(0, 100),
        lastFedAt: timestamp,
        updatedAt: timestamp,
      );
    case PetActionCommand.studyBoost:
      return pet.copyWith(
        mood: (pet.mood + 10).clamp(0, 100),
        energy: (pet.energy - 5).clamp(0, 100),
        stage: PetStage.forLevel(targetLevel),
        level: targetLevel,
        updatedAt: timestamp,
      );
    case PetActionCommand.evolveOnLevelUp:
      final nextStage = PetStage.forLevel(targetLevel);
      return pet.copyWith(
        level: targetLevel,
        stage: nextStage,
        mood: nextStage != pet.stage ? 100 : pet.mood,
        updatedAt: timestamp,
      );
    case PetActionCommand.equip:
      return pet.copyWith(
        equippedAccessory: accessoryId,
        clearAccessory: accessoryId == null || accessoryId.trim().isEmpty,
        updatedAt: timestamp,
      );
    case PetActionCommand.syncPetState:
      return pet.copyWith(updatedAt: timestamp);
  }
}

/// Deterministic streak summary and escalating XP bonus calculation.
@immutable
class ActivityStreakStats {
  const ActivityStreakStats({
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.streakDailyBonusXp = 0,
    this.streakMilestoneXp = 0,
    this.nextMilestoneDays,
    this.nextMilestoneXp,
  });

  final int currentStreak;
  final int longestStreak;
  final int streakDailyBonusXp;
  final int streakMilestoneXp;
  final int? nextMilestoneDays;
  final int? nextMilestoneXp;

  int get totalStreakXp => streakDailyBonusXp + streakMilestoneXp;
}

/// Per-category XP breakdown under the single fixed rule table.
@immutable
class XpBreakdown {
  const XpBreakdown({
    this.loginXp = 0,
    this.streakDailyXp = 0,
    this.streakMilestoneXp = 0,
    this.tasksXp = 0,
    this.studyMinutesXp = 0,
    this.fullHoursXp = 0,
    this.habitsXp = 0,
    this.habitStreaksXp = 0,
    this.systemQuestsXp = 0,
    this.personalQuestsXp = 0,
    this.projectMilestonesXp = 0,
    this.projectCompletionsXp = 0,
    this.plannerBlocksXp = 0,
    this.notesXp = 0,
    this.alarmsXp = 0,
    this.leaderboardXp = 0,
  });

  final int loginXp;
  final int streakDailyXp;
  final int streakMilestoneXp;
  final int tasksXp;
  final int studyMinutesXp;
  final int fullHoursXp;
  final int habitsXp;
  final int habitStreaksXp;
  final int systemQuestsXp;
  final int personalQuestsXp;
  final int projectMilestonesXp;
  final int projectCompletionsXp;
  final int plannerBlocksXp;
  final int notesXp;
  final int alarmsXp;
  final int leaderboardXp;

  int get studyTotalXp => studyMinutesXp + fullHoursXp;
  int get streakTotalXp => streakDailyXp + streakMilestoneXp;
  int get habitsTotalXp => habitsXp + habitStreaksXp;
  int get projectsTotalXp => projectMilestonesXp + projectCompletionsXp;
  int get questsTotalXp => systemQuestsXp + personalQuestsXp;

  int get total =>
      loginXp +
      streakDailyXp +
      streakMilestoneXp +
      tasksXp +
      studyMinutesXp +
      fullHoursXp +
      habitsXp +
      habitStreaksXp +
      systemQuestsXp +
      personalQuestsXp +
      projectMilestonesXp +
      projectCompletionsXp +
      plannerBlocksXp +
      notesXp +
      alarmsXp +
      leaderboardXp;
}

/// Unified XP, 8-Level progression, breakdown, and Pet snapshot.
@immutable
class XpPetSnapshot {
  const XpPetSnapshot({
    required this.totalXp,
    required this.level,
    required this.currentLevelXp,
    required this.nextLevelXp,
    required this.levelProgress,
    required this.levelPercent,
    required this.pet,
    required this.leveledUpPet,
    this.breakdown = const XpBreakdown(),
    this.streakStats = const ActivityStreakStats(),
  });

  final int totalXp;
  final int level;
  final int currentLevelXp;
  final int nextLevelXp;
  final double levelProgress;
  final int levelPercent;
  final PetCompanion pet;
  final bool leveledUpPet;
  final XpBreakdown breakdown;
  final ActivityStreakStats streakStats;

  bool get isMaxLevel => level >= kMaxXpLevel;

  int get xpToNextLevel =>
      isMaxLevel ? 0 : (nextLevelXp - currentLevelXp).clamp(0, nextLevelXp);

  /// Neutral numeric level label.
  ///
  /// TODO(ranks): Replace neutral labels with user-defined rank titles for
  /// levels 1..8 once specified.
  String levelTitle({bool english = false}) {
    final safeLevel = level.clamp(1, kMaxXpLevel);
    return english ? 'Level $safeLevel' : 'سطح ${faDigits(safeLevel)}';
  }
}

/// Formats a local calendar date as canonical `yyyy-MM-dd`.
String isoDateKey(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

/// Parses a canonical `yyyy-MM-dd` string to local midnight, or `null`.
DateTime? parseIsoDateKey(String raw) {
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw.trim());
  if (match == null) return null;
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  if (year == null || month == null || day == null) return null;
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

/// Formats a local calendar date into its ISO-8601 week key (`yyyy-Www`).
String isoWeekKey(DateTime value) {
  final local = DateTime(value.year, value.month, value.day);
  // Shift to Thursday of the same ISO week (Monday=1..Sunday=7).
  final thursday = local.add(Duration(days: 4 - local.weekday));
  final jan1 = DateTime(thursday.year, 1, 1);
  final dayOfYear = thursday.difference(jan1).inDays + 1;
  final weekNumber = ((dayOfYear - 1) ~/ 7) + 1;
  return '${thursday.year}-W${weekNumber.toString().padLeft(2, '0')}';
}

/// Cumulative XP threshold required to reach [level] (`1..8`).
int cumulativeXpForLevel(int level) {
  final safeLevel = level.clamp(1, kMaxXpLevel);
  return kXpLevelCumulativeThresholds[safeLevel - 1];
}

/// XP required to advance from [level] to [level + 1].
/// At [kMaxXpLevel] (`8`), returns `0`.
int xpRequiredForNextLevel(int level) {
  final safeLevel = level.clamp(1, kMaxXpLevel);
  return kXpLevelStepRequirements[safeLevel - 1];
}

/// Builds an [XpPetSnapshot] from a pre-computed [XpBreakdown].
XpPetSnapshot buildSnapshotFromBreakdown(
  XpBreakdown breakdown, {
  ActivityStreakStats streakStats = const ActivityStreakStats(),
  PetCompanion? currentPet,
}) {
  final totalXp = breakdown.total < 0 ? 0 : breakdown.total;

  var level = 1;
  while (level < kMaxXpLevel &&
      totalXp >= kXpLevelCumulativeThresholds[level]) {
    level += 1;
  }

  final isMax = level >= kMaxXpLevel;
  final levelFloor = kXpLevelCumulativeThresholds[level - 1];
  final stepReq = isMax
      ? kXpLevelStepRequirements[kMaxXpLevel - 2]
      : kXpLevelStepRequirements[level - 1];
  final currentLevelXp = isMax ? stepReq : (totalXp - levelFloor).clamp(0, stepReq);
  final progress = isMax ? 1.0 : (currentLevelXp / stepReq).clamp(0.0, 1.0);
  final percent = (progress * 100).round().clamp(0, 100);

  final basePet = currentPet ?? const PetCompanion();
  final leveledUpPet =
      level > basePet.level || PetStage.forLevel(level) != basePet.stage;
  final updatedPet = leveledUpPet
      ? applyPetCommand(
          basePet,
          PetActionCommand.evolveOnLevelUp,
          newLevel: level,
        )
      : basePet;

  return XpPetSnapshot(
    totalXp: totalXp,
    level: level,
    currentLevelXp: currentLevelXp,
    nextLevelXp: stepReq,
    levelProgress: progress,
    levelPercent: percent,
    pet: updatedPet,
    leveledUpPet: leveledUpPet,
    breakdown: breakdown,
    streakStats: streakStats,
  );
}

/// Calculates streak length, longest run, escalating daily streak bonus XP,
/// and unlocked milestone bonuses across all provided active calendar dates.
ActivityStreakStats computeActivityStreakStats(
  Iterable<DateTime> activeDates, {
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  final uniqueDays = <DateTime>{
    for (final d in activeDates)
      if (!DateTime(d.year, d.month, d.day).isAfter(today))
        DateTime(d.year, d.month, d.day),
  };
  if (uniqueDays.isEmpty) {
    final firstMilestone = XpRules.streakMilestones.entries.first;
    return ActivityStreakStats(
      nextMilestoneDays: firstMilestone.key,
      nextMilestoneXp: firstMilestone.value,
    );
  }

  final sorted = uniqueDays.toList()..sort();
  var longest = 0;
  var run = 0;
  var dailyBonusXp = 0;
  DateTime? prev;
  for (final day in sorted) {
    if (prev != null && day.difference(prev).inDays == 1) {
      run += 1;
    } else {
      run = 1;
    }
    if (run > longest) longest = run;
    dailyBonusXp += XpRules.streakDailyBonus(run);
    prev = day;
  }

  var current = 0;
  var cursor = uniqueDays.contains(today)
      ? today
      : today.subtract(const Duration(days: 1));
  while (uniqueDays.contains(cursor)) {
    current += 1;
    cursor = cursor.subtract(const Duration(days: 1));
  }

  var milestoneXp = 0;
  int? nextDays;
  int? nextXp;
  for (final entry in XpRules.streakMilestones.entries) {
    if (longest >= entry.key) {
      milestoneXp += entry.value;
    } else if (nextDays == null) {
      nextDays = entry.key;
      nextXp = entry.value;
    }
  }

  return ActivityStreakStats(
    currentStreak: current,
    longestStreak: longest,
    streakDailyBonusXp: dailyBonusXp,
    streakMilestoneXp: milestoneXp,
    nextMilestoneDays: nextDays,
    nextMilestoneXp: nextXp,
  );
}

/// Calculates the simplified [XpPetSnapshot] from activity totals using the
/// unified fixed [XpRules] and 8-level curve.
XpPetSnapshot calculateXpPetSnapshot({
  required int completedTasks,
  required int totalStudyMinutes,
  int completedHabits = 0,
  int completedQuestsXp = 0,
  int loginDaysCount = 0,
  int habitWeekStreakBonuses = 0,
  int completedPlannerBlocks = 0,
  int activeNotesCount = 0,
  int solvedAlarmChallenges = 0,
  int leaderboardBonusXp = 0,
  int projectCompletedCount = 0,
  ActivityStreakStats streakStats = const ActivityStreakStats(),
  PetCompanion? currentPet,
}) {
  final safeTasks = completedTasks < 0 ? 0 : completedTasks;
  final safeMinutes = totalStudyMinutes < 0 ? 0 : totalStudyMinutes;
  final safeHabits = completedHabits < 0 ? 0 : completedHabits;
  final safeQuestsXp = completedQuestsXp < 0 ? 0 : completedQuestsXp;
  final safeLogins = loginDaysCount < 0 ? 0 : loginDaysCount;
  final safeHabitStreaks =
      habitWeekStreakBonuses < 0 ? 0 : habitWeekStreakBonuses;
  final safePlanner = completedPlannerBlocks < 0 ? 0 : completedPlannerBlocks;
  final safeNotes = (activeNotesCount < 0 ? 0 : activeNotesCount).clamp(
    0,
    XpRules.maxNotesCount,
  );
  final safeAlarms = solvedAlarmChallenges < 0 ? 0 : solvedAlarmChallenges;
  final safeLeaderboard = leaderboardBonusXp < 0 ? 0 : leaderboardBonusXp;
  final safeProjectDone = projectCompletedCount < 0 ? 0 : projectCompletedCount;

  final breakdown = XpBreakdown(
    loginXp: safeLogins * XpRules.dailyLogin,
    streakDailyXp: streakStats.streakDailyBonusXp,
    streakMilestoneXp: streakStats.streakMilestoneXp,
    tasksXp: safeTasks * XpRules.taskCompleted,
    studyMinutesXp: safeMinutes * XpRules.studyMinute,
    fullHoursXp: (safeMinutes ~/ 60) * XpRules.fullHourBonus,
    habitsXp: safeHabits * XpRules.habitCheckIn,
    habitStreaksXp: safeHabitStreaks * XpRules.habitWeekStreakBonus,
    systemQuestsXp: safeQuestsXp,
    projectCompletionsXp: safeProjectDone * XpRules.projectCompletedBonus,
    plannerBlocksXp: safePlanner * XpRules.plannerBlockCompleted,
    notesXp: safeNotes * XpRules.noteActive,
    alarmsXp: safeAlarms * XpRules.alarmChallengeSolved,
    leaderboardXp: safeLeaderboard,
  );

  return buildSnapshotFromBreakdown(
    breakdown,
    streakStats: streakStats,
    currentPet: currentPet,
  );
}

/// Counts total completed habit check-ins stored in `tools.habits`.
int countCompletedHabits(List<AppPreference> prefs) =>
    parseHabitsGamification(prefs).checkIns;

/// Parses habit check-ins, 7-day habit streaks, and unique active ISO dates.
({int checkIns, int weekStreakBonuses, Set<String> days})
parseHabitsGamification(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != 'tools.habits') continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! List) {
        return (checkIns: 0, weekStreakBonuses: 0, days: const <String>{});
      }
      var checkIns = 0;
      var weekStreakBonuses = 0;
      final allIsoDays = <String>{};
      for (final row in decoded) {
        if (row is! Map) continue;
        final rawDays = row['days'];
        if (rawDays is! List) continue;
        final validDates = <DateTime>{};
        for (final entry in rawDays) {
          final parsed = parseIsoDateKey('$entry');
          if (parsed != null) {
            validDates.add(parsed);
            allIsoDays.add(isoDateKey(parsed));
          }
        }
        checkIns += validDates.length;
        if (validDates.length >= 7) {
          final sorted = validDates.toList()..sort();
          var run = 0;
          DateTime? prev;
          for (final d in sorted) {
            if (prev != null && d.difference(prev).inDays == 1) {
              run += 1;
            } else {
              run = 1;
            }
            if (run == 7) {
              weekStreakBonuses += 1;
              run = 0; // Award once per distinct 7-day block.
            }
            prev = d;
          }
        }
      }
      return (
        checkIns: checkIns,
        weekStreakBonuses: weekStreakBonuses,
        days: allIsoDays,
      );
    } catch (_) {
      return (checkIns: 0, weekStreakBonuses: 0, days: const <String>{});
    }
  }
  return (checkIns: 0, weekStreakBonuses: 0, days: const <String>{});
}

/// Counts XP-eligible completed personal quests stored in `tools.customQuests`.
///
/// Completely ignores any legacy manual `row['xp']` value.
/// Enforces [XpRules.maxPersonalQuestsPerDay] for entries with `completedAt`
/// and [XpRules.maxLegacyPersonalQuests] for legacy rows lacking `completedAt`.
int countCompletedPersonalQuests(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != 'tools.customQuests' || pref.value.trim().isEmpty) {
      continue;
    }
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! List) return 0;
      final byDay = <String, int>{};
      var legacyCount = 0;
      for (final row in decoded) {
        if (row is! Map) continue;
        final current = (row['current'] as num?)?.toInt() ?? 0;
        final target = ((row['target'] as num?)?.toInt() ?? 1).clamp(1, 999);
        if (current < target && row['completed'] != true) continue;
        final rawCompletedAt = row['completedAt'];
        final parsedDay = rawCompletedAt is String
            ? (parseIsoDateKey(rawCompletedAt) ??
                  DateTime.tryParse(rawCompletedAt))
            : null;
        if (parsedDay != null) {
          final key = isoDateKey(parsedDay);
          final next = (byDay[key] ?? 0) + 1;
          byDay[key] = next > XpRules.maxPersonalQuestsPerDay
              ? XpRules.maxPersonalQuestsPerDay
              : next;
        } else {
          if (legacyCount < XpRules.maxLegacyPersonalQuests) {
            legacyCount += 1;
          }
        }
      }
      final datedCount = byDay.values.fold<int>(0, (sum, v) => sum + v);
      return datedCount + legacyCount;
    } catch (_) {
      return 0;
    }
  }
  return 0;
}

/// Parses completed project milestones and completed projects from `project.meta:*`.
({int milestonesCount, int completedProjectsCount}) parseProjectsGamification(
  List<AppPreference> prefs,
) {
  var milestonesCount = 0;
  var completedProjectsCount = 0;
  for (final pref in prefs) {
    if (!pref.key.startsWith('project.meta:')) continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! Map) continue;
      var projectDoneMilestones = 0;
      final milestones = decoded['milestones'];
      if (milestones is List) {
        for (final item in milestones) {
          if (item is Map && item['done'] == true) {
            projectDoneMilestones += 1;
          }
        }
      }
      milestonesCount += projectDoneMilestones;
      final status = '${decoded['status'] ?? ''}';
      if (status == 'completed' && projectDoneMilestones > 0) {
        completedProjectsCount += 1;
      }
    } catch (_) {
      // Skip malformed project metadata.
    }
  }
  return (
    milestonesCount: milestonesCount,
    completedProjectsCount: completedProjectsCount,
  );
}

/// Counts fixed XP earned from completed project milestones (`project.meta:*`).
int countCompletedProjectMilestonesXp(List<AppPreference> prefs) =>
    parseProjectsGamification(prefs).milestonesCount * XpRules.projectMilestone;

/// Reads unique validated local login dates (`gamification.loginDays`).
Set<String> loadLoginDays(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != GamificationPrefKeys.loginDays) continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! List) return const <String>{};
      final out = <String>{};
      for (final item in decoded) {
        final parsed = parseIsoDateKey('$item');
        if (parsed != null) out.add(isoDateKey(parsed));
      }
      return out;
    } catch (_) {
      return const <String>{};
    }
  }
  return const <String>{};
}

/// Reads XP-eligible solved real alarm keys (`gamification.alarmSolved`),
/// capped at [XpRules.maxAlarmsPerDay] per calendar day.
Set<String> loadAlarmSolvedEntries(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != GamificationPrefKeys.alarmSolved) continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! List) return const <String>{};
      final perDayCount = <String, int>{};
      final out = <String>{};
      for (final raw in decoded) {
        final entry = '$raw'.trim();
        final colon = entry.indexOf(':');
        if (colon <= 0 || colon == entry.length - 1) continue;
        final dateStr = entry.substring(0, colon);
        if (parseIsoDateKey(dateStr) == null) continue;
        if (out.contains(entry)) continue;
        final count = perDayCount[dateStr] ?? 0;
        if (count >= XpRules.maxAlarmsPerDay) continue;
        perDayCount[dateStr] = count + 1;
        out.add(entry);
      }
      return out;
    } catch (_) {
      return const <String>{};
    }
  }
  return const <String>{};
}

/// Reads best Top-10 rank per `<isoWeek>:<boardId>` (`gamification.leaderboardRewards`).
Map<String, int> loadLeaderboardTop10Rewards(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != GamificationPrefKeys.leaderboardRewards) continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! Map) return const <String, int>{};
      final out = <String, int>{};
      for (final entry in decoded.entries) {
        final key = '${entry.key}'.trim();
        final rank = (entry.value as num?)?.toInt() ?? 0;
        if (key.isEmpty || !key.contains(':') || rank < 1 || rank > 10) {
          continue;
        }
        out[key] = rank;
      }
      return out;
    } catch (_) {
      return const <String, int>{};
    }
  }
  return const <String, int>{};
}

/// Sums Top-10 leaderboard bonus XP across all recorded boards & weeks.
int calculateLeaderboardBonusXp(Map<String, int> bestRanks) =>
    bestRanks.values.fold<int>(
      0,
      (sum, rank) => sum + XpRules.leaderboardBonusForRank(rank),
    );

/// Reads idempotent awarded system quest keys (`gamification.questAwards`).
/// Format: `<yyyy-MM-dd>:<daily_quest_id>` or `<yyyy-Www>:<weekly_quest_id>`.
Set<String> loadQuestAwards(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != GamificationPrefKeys.questAwards) continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! List) return const <String>{};
      final out = <String>{};
      for (final raw in decoded) {
        final entry = '$raw'.trim();
        final colon = entry.indexOf(':');
        if (colon <= 0 || colon == entry.length - 1) continue;
        final period = entry.substring(0, colon);
        final questId = entry.substring(colon + 1);
        if (XpRules.dailyQuestIds.contains(questId) &&
            parseIsoDateKey(period) != null) {
          out.add('$period:$questId');
        } else if (XpRules.weeklyQuestIds.contains(questId) &&
            RegExp(r'^\d{4}-W\d{2}$').hasMatch(period)) {
          out.add('$period:$questId');
        }
      }
      return out;
    } catch (_) {
      return const <String>{};
    }
  }
  return const <String>{};
}

/// Computes the exact fixed XP total from recognized quest award keys.
int calculateSystemQuestsXp(Set<String> questAwardKeys) {
  var total = 0;
  for (final entry in questAwardKeys) {
    final colon = entry.indexOf(':');
    if (colon <= 0 || colon == entry.length - 1) continue;
    final questId = entry.substring(colon + 1);
    total += XpRules.questXpById(questId);
  }
  return total;
}

/// Reads persisted [PetCompanion] state from `appPreferences` (`gamification.pet`).
PetCompanion loadPetFromPreferences(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == GamificationPrefKeys.pet && pref.value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(pref.value);
        if (decoded is Map<String, dynamic>) {
          return PetCompanion.fromJson(decoded);
        }
        if (decoded is Map) {
          return PetCompanion.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {
        // Fallback to default pet if corrupted.
      }
    }
  }
  return const PetCompanion();
}

/// Computes the complete, single-source-of-truth [XpPetSnapshot] from real
/// persisted app data across all Rahyar modules.
XpPetSnapshot calculateUnifiedXpPetSnapshot({
  required List<Task> tasks,
  required List<StudySession> sessions,
  required List<Note> notes,
  required List<AppPreference> prefs,
  int completedPlannerBlocks = 0,
  Iterable<DateTime> plannerActiveDates = const <DateTime>[],
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final todayIso = isoDateKey(today);
  final weekStart = today.subtract(const Duration(days: 6));
  final currentWeekKey = isoWeekKey(today);

  final completedTasks = tasks.where((t) => t.completed).length;
  final totalStudyMinutes = sessions.fold<int>(
    0,
    (sum, s) => sum + (s.durationMinutes < 0 ? 0 : s.durationMinutes),
  );

  final habitsData = parseHabitsGamification(prefs);
  final personalQuestCount = countCompletedPersonalQuests(prefs);
  final projectsData = parseProjectsGamification(prefs);
  final loginDays = loadLoginDays(prefs);
  final alarmEntries = loadAlarmSolvedEntries(prefs);
  final leaderboardRanks = loadLeaderboardTop10Rewards(prefs);

  // Union persisted quest awards with live completions for today / current week
  // so XP reflects instantly even before background persistence settles.
  final questAwardKeys = <String>{...loadQuestAwards(prefs)};

  final completedToday = tasks.where((t) {
    final c = t.completedAt;
    return t.completed &&
        c != null &&
        c.year == today.year &&
        c.month == today.month &&
        c.day == today.day;
  }).length;
  final studyMinutesToday = sessions
      .where(
        (s) =>
            s.startedAt.year == today.year &&
            s.startedAt.month == today.month &&
            s.startedAt.day == today.day,
      )
      .fold<int>(0, (sum, s) => sum + s.durationMinutes);
  final habitsDoneToday = _countHabitsDoneOnDate(prefs, todayIso);
  final habitTarget = _habitCount(prefs) >= 3 ? 3 : 1;

  if (completedToday >= 3) questAwardKeys.add('$todayIso:daily_tasks');
  if (studyMinutesToday >= 45) questAwardKeys.add('$todayIso:daily_study');
  if (habitsDoneToday >= habitTarget) {
    questAwardKeys.add('$todayIso:daily_habits');
  }

  final completedWeek = tasks.where((t) {
    final c = t.completedAt;
    if (!t.completed || c == null) return false;
    final day = DateTime(c.year, c.month, c.day);
    return !day.isBefore(weekStart) && !day.isAfter(today);
  }).length;
  final studyMinutesWeek = sessions
      .where((s) {
        final day = DateTime(
          s.startedAt.year,
          s.startedAt.month,
          s.startedAt.day,
        );
        return !day.isBefore(weekStart) && !day.isAfter(today);
      })
      .fold<int>(0, (sum, s) => sum + s.durationMinutes);
  final notesWeek = notes.where((n) {
    final day = DateTime(n.updatedAt.year, n.updatedAt.month, n.updatedAt.day);
    return !day.isBefore(weekStart) && !day.isAfter(today);
  }).length;

  if (completedWeek >= 12) questAwardKeys.add('$currentWeekKey:weekly_tasks');
  if (studyMinutesWeek >= 300) {
    questAwardKeys.add('$currentWeekKey:weekly_study');
  }
  if (notesWeek >= 2) questAwardKeys.add('$currentWeekKey:weekly_notes');

  final activeNotesCount = notes
      .where((n) => n.title.trim().isNotEmpty || n.body.trim().isNotEmpty)
      .length
      .clamp(0, XpRules.maxNotesCount);

  final activeDates = <DateTime>[
    for (final s in sessions) s.startedAt,
    for (final t in tasks)
      if (t.completed && t.completedAt != null) t.completedAt!,
    for (final iso in habitsData.days)
      if (parseIsoDateKey(iso) != null) parseIsoDateKey(iso)!,
    for (final iso in loginDays)
      if (parseIsoDateKey(iso) != null) parseIsoDateKey(iso)!,
    for (final entry in alarmEntries)
      if (parseIsoDateKey(entry.split(':').first) != null)
        parseIsoDateKey(entry.split(':').first)!,
    ...plannerActiveDates,
  ];
  final streakStats = computeActivityStreakStats(
    activeDates,
    nowOverride: now,
  );

  final breakdown = XpBreakdown(
    loginXp: loginDays.length * XpRules.dailyLogin,
    streakDailyXp: streakStats.streakDailyBonusXp,
    streakMilestoneXp: streakStats.streakMilestoneXp,
    tasksXp: completedTasks * XpRules.taskCompleted,
    studyMinutesXp: totalStudyMinutes * XpRules.studyMinute,
    fullHoursXp: (totalStudyMinutes ~/ 60) * XpRules.fullHourBonus,
    habitsXp: habitsData.checkIns * XpRules.habitCheckIn,
    habitStreaksXp: habitsData.weekStreakBonuses * XpRules.habitWeekStreakBonus,
    systemQuestsXp: calculateSystemQuestsXp(questAwardKeys),
    personalQuestsXp: personalQuestCount * XpRules.personalQuestCompleted,
    projectMilestonesXp:
        projectsData.milestonesCount * XpRules.projectMilestone,
    projectCompletionsXp:
        projectsData.completedProjectsCount * XpRules.projectCompletedBonus,
    plannerBlocksXp:
        (completedPlannerBlocks < 0 ? 0 : completedPlannerBlocks) *
        XpRules.plannerBlockCompleted,
    notesXp: activeNotesCount * XpRules.noteActive,
    alarmsXp: alarmEntries.length * XpRules.alarmChallengeSolved,
    leaderboardXp: calculateLeaderboardBonusXp(leaderboardRanks),
  );

  return buildSnapshotFromBreakdown(
    breakdown,
    streakStats: streakStats,
    currentPet: loadPetFromPreferences(prefs),
  );
}

int _habitCount(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key != 'tools.habits') continue;
    try {
      final decoded = jsonDecode(pref.value);
      return decoded is List ? decoded.length : 0;
    } catch (_) {
      return 0;
    }
  }
  return 0;
}

int _countHabitsDoneOnDate(List<AppPreference> prefs, String isoDate) {
  for (final pref in prefs) {
    if (pref.key != 'tools.habits') continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! List) return 0;
      var count = 0;
      for (final row in decoded) {
        if (row is Map && row['days'] is List) {
          final days = (row['days'] as List).map((e) => '$e').toSet();
          if (days.contains(isoDate)) count += 1;
        }
      }
      return count;
    } catch (_) {
      return 0;
    }
  }
  return 0;
}

Future<String?> _readPrefValue(AppDatabase db, String key) async {
  final row = await (db.select(
    db.appPreferences,
  )..where((p) => p.key.equals(key))).getSingleOrNull();
  return row?.value;
}

Future<void> _writePrefValue(AppDatabase db, String key, String value) async {
  await db.into(db.appPreferences).insertOnConflictUpdate(
    AppPreferencesCompanion(key: Value(key), value: Value(value)),
  );
}

/// Records a single daily login XP check-in for today (idempotent per local day).
Future<bool> recordDailyLogin(AppDatabase db, {DateTime? now}) async {
  final key = isoDateKey(now ?? DateTime.now());
  final existingRaw = await _readPrefValue(db, GamificationPrefKeys.loginDays);
  final days = <String>{};
  if (existingRaw != null && existingRaw.isNotEmpty) {
    try {
      final decoded = jsonDecode(existingRaw);
      if (decoded is List) {
        for (final item in decoded) {
          final parsed = parseIsoDateKey('$item');
          if (parsed != null) days.add(isoDateKey(parsed));
        }
      }
    } catch (_) {}
  }
  if (!days.add(key)) return false;
  final sorted = days.toList()..sort();
  await _writePrefValue(db, GamificationPrefKeys.loginDays, jsonEncode(sorted));
  return true;
}

/// Records a real (non-test) smart alarm challenge solved today (idempotent per
/// alarm per day, capped at [XpRules.maxAlarmsPerDay] per day).
Future<bool> recordAlarmChallengeSolved(
  AppDatabase db,
  String alarmId, {
  DateTime? now,
}) async {
  final cleanId = alarmId.trim();
  if (cleanId.isEmpty) return false;
  final dateStr = isoDateKey(now ?? DateTime.now());
  final entryKey = '$dateStr:$cleanId';
  final existingRaw = await _readPrefValue(
    db,
    GamificationPrefKeys.alarmSolved,
  );
  final entries = <String>[];
  final existingSet = <String>{};
  var countToday = 0;
  if (existingRaw != null && existingRaw.isNotEmpty) {
    try {
      final decoded = jsonDecode(existingRaw);
      if (decoded is List) {
        for (final item in decoded) {
          final str = '$item'.trim();
          if (str.isEmpty || !existingSet.add(str)) continue;
          entries.add(str);
          if (str.startsWith('$dateStr:')) countToday += 1;
        }
      }
    } catch (_) {}
  }
  if (existingSet.contains(entryKey) || countToday >= XpRules.maxAlarmsPerDay) {
    return false;
  }
  entries.add(entryKey);
  await _writePrefValue(
    db,
    GamificationPrefKeys.alarmSolved,
    jsonEncode(entries),
  );
  return true;
}

/// Records the user's best Top-10 rank for [boardId] in the current ISO week.
///
/// Works for every leaderboard type (`pomodoro`, `general:*`, `specialized:*`).
/// Improving rank inside the same week upgrades the bonus without double-counting.
Future<bool> recordLeaderboardTop10Reward(
  AppDatabase db, {
  required String boardId,
  required int rank,
  DateTime? now,
}) async {
  final cleanBoard = boardId.trim();
  if (cleanBoard.isEmpty || rank < 1 || rank > 10) return false;
  final rewardKey = '${isoWeekKey(now ?? DateTime.now())}:$cleanBoard';
  final existingRaw = await _readPrefValue(
    db,
    GamificationPrefKeys.leaderboardRewards,
  );
  final map = <String, int>{};
  if (existingRaw != null && existingRaw.isNotEmpty) {
    try {
      final decoded = jsonDecode(existingRaw);
      if (decoded is Map) {
        for (final e in decoded.entries) {
          final r = (e.value as num?)?.toInt() ?? 0;
          if (r >= 1 && r <= 10) map['${e.key}'] = r;
        }
      }
    } catch (_) {}
  }
  final previous = map[rewardKey];
  if (previous != null && previous <= rank) return false;
  map[rewardKey] = rank;
  await _writePrefValue(
    db,
    GamificationPrefKeys.leaderboardRewards,
    jsonEncode(map),
  );
  return true;
}

/// Persists newly completed daily/weekly system quest keys idempotently so
/// earned quest XP is preserved after midnight / week rollover.
Future<bool> recordCompletedSystemQuests(
  AppDatabase db, {
  Iterable<String> dailyCompletedIds = const <String>[],
  Iterable<String> weeklyCompletedIds = const <String>[],
  DateTime? now,
}) async {
  final stamp = now ?? DateTime.now();
  final todayIso = isoDateKey(stamp);
  final weekKey = isoWeekKey(stamp);
  final existingRaw = await _readPrefValue(
    db,
    GamificationPrefKeys.questAwards,
  );
  final keys = <String>{};
  if (existingRaw != null && existingRaw.isNotEmpty) {
    try {
      final decoded = jsonDecode(existingRaw);
      if (decoded is List) {
        for (final item in decoded) {
          final str = '$item'.trim();
          if (str.contains(':')) keys.add(str);
        }
      }
    } catch (_) {}
  }
  var changed = false;
  for (final id in dailyCompletedIds) {
    if (XpRules.dailyQuestIds.contains(id) && keys.add('$todayIso:$id')) {
      changed = true;
    }
  }
  for (final id in weeklyCompletedIds) {
    if (XpRules.weeklyQuestIds.contains(id) && keys.add('$weekKey:$id')) {
      changed = true;
    }
  }
  if (!changed) return false;
  final sorted = keys.toList()..sort();
  await _writePrefValue(
    db,
    GamificationPrefKeys.questAwards,
    jsonEncode(sorted),
  );
  return true;
}
