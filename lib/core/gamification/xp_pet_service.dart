import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../data/local/app_database.dart';

/// Progressive level curve cap.
const int kMaxXpLevel = 50;

/// Evolution stages for the user's study companion pet.
/// Designed as clean scaffolding so custom artwork/assets and rules can be
/// plugged in per [PetStage] later.
enum PetStage {
  egg,
  sprout,
  companion,
  guardian,
  legend;

  static PetStage forLevel(int level) {
    if (level >= 21) return PetStage.legend;
    if (level >= 11) return PetStage.guardian;
    if (level >= 6) return PetStage.companion;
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
  /// Feed the pet to restore energy and mood.
  feed,

  /// Reward the pet after completing a study session or task.
  studyBoost,

  /// Check level milestones and evolve [PetCompanion.stage] when leveling up.
  evolveOnLevelUp,

  /// Equip a cosmetic accessory on the pet.
  equip,

  /// Mark pet state for cloud D1 sync.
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

  /// Localized display name so the default Persian companion name renders in
  /// Latin script when English UI mode is active, while keeping custom names.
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

/// Unified XP, Level, and Pet snapshot shared across Tasks, Dashboard, and Sync.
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
  });

  final int totalXp;
  final int level;
  final int currentLevelXp;
  final int nextLevelXp;
  final double levelProgress;
  final int levelPercent;
  final PetCompanion pet;
  final bool leveledUpPet;

  String levelTitle({bool english = false}) {
    const faTitles = [
      'تازه‌کار',
      'جوینده',
      'پرتلاش',
      'هدفمند',
      'پیشرو',
      'حرفه‌ای',
      'قهرمان',
      'اسطوره',
    ];
    const enTitles = [
      'Beginner',
      'Seeker',
      'Striver',
      'Focused',
      'Pioneer',
      'Pro',
      'Champion',
      'Legend',
    ];
    final idx = ((level - 1) ~/ 2).clamp(0, faTitles.length - 1);
    return english ? enTitles[idx] : faTitles[idx];
  }
}

/// XP required to advance from [level] to [level + 1].
/// Level 1 -> 2 = 200 XP, Level 2 -> 3 = 300 XP, increasing by 100 XP/level.
int xpRequiredForNextLevel(int level) {
  final safeLevel = level.clamp(1, kMaxXpLevel);
  return 200 + (safeLevel - 1) * 100;
}

/// Calculates the unified [XpPetSnapshot] from user activity.
XpPetSnapshot calculateXpPetSnapshot({
  required int completedTasks,
  required int totalStudyMinutes,
  int completedHabits = 0,
  int completedQuestsXp = 0,
  PetCompanion? currentPet,
}) {
  final safeTasks = completedTasks < 0 ? 0 : completedTasks;
  final safeMinutes = totalStudyMinutes < 0 ? 0 : totalStudyMinutes;
  final safeHabits = completedHabits < 0 ? 0 : completedHabits;
  final safeQuestsXp = completedQuestsXp < 0 ? 0 : completedQuestsXp;

  final totalXp =
      safeTasks * 20 + safeMinutes * 2 + safeHabits * 10 + safeQuestsXp;

  var level = 1;
  var remainingXp = totalXp;
  var nextReq = xpRequiredForNextLevel(level);

  while (level < kMaxXpLevel && remainingXp >= nextReq) {
    remainingXp -= nextReq;
    level += 1;
    nextReq = xpRequiredForNextLevel(level);
  }

  final double progress;
  final int currentLevelXp;
  if (level >= kMaxXpLevel) {
    progress = 1.0;
    currentLevelXp = nextReq;
  } else {
    currentLevelXp = remainingXp;
    progress = (currentLevelXp / nextReq).clamp(0.0, 1.0);
  }
  final percent = (progress * 100).round().clamp(0, 100);

  final basePet = currentPet ?? const PetCompanion();
  final leveledUpPet = level > basePet.level ||
      PetStage.forLevel(level) != basePet.stage;
  final updatedPet = leveledUpPet
      ? applyPetCommand(basePet, PetActionCommand.evolveOnLevelUp, newLevel: level)
      : basePet;

  return XpPetSnapshot(
    totalXp: totalXp,
    level: level,
    currentLevelXp: currentLevelXp,
    nextLevelXp: nextReq,
    levelProgress: progress,
    levelPercent: percent,
    pet: updatedPet,
    leveledUpPet: leveledUpPet,
  );
}

/// Counts total completed habit check-ins stored in `tools.habits`.
int countCompletedHabits(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == 'tools.habits') {
      try {
        final decoded = jsonDecode(pref.value);
        if (decoded is! List) return 0;
        var total = 0;
        for (final row in decoded) {
          if (row is Map) {
            final days = row['days'];
            if (days is List) {
              total += days.length;
            }
          }
        }
        return total;
      } catch (_) {
        return 0;
      }
    }
  }
  return 0;
}

/// Counts XP earned from completed project milestones (`project.meta:*`).
/// Each completed milestone grants 50 XP to help level up both user and pet.
int countCompletedProjectMilestonesXp(List<AppPreference> prefs) {
  var completed = 0;
  for (final pref in prefs) {
    if (!pref.key.startsWith('project.meta:')) continue;
    try {
      final decoded = jsonDecode(pref.value);
      if (decoded is! Map) continue;
      final milestones = decoded['milestones'];
      if (milestones is! List) continue;
      for (final item in milestones) {
        if (item is Map && item['done'] == true) {
          completed += 1;
        }
      }
    } catch (_) {
      // Skip malformed project metadata.
    }
  }
  return completed * 50;
}

/// Reads persisted [PetCompanion] state from `appPreferences` (`gamification.pet`).
PetCompanion loadPetFromPreferences(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == 'gamification.pet' && pref.value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(pref.value);
        if (decoded is Map<String, dynamic>) {
          return PetCompanion.fromJson(decoded);
        }
        if (decoded is Map) {
          return PetCompanion.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {
        // Fallback to default pet if corrupted
      }
    }
  }
  return const PetCompanion();
}
