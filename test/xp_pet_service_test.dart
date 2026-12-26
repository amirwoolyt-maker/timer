import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/gamification/xp_pet_service.dart';

void main() {
  group('XpPetService', () {
    test('calculates progressive XP levels without getting stuck at 90% or 99%', () {
      final zero = calculateXpPetSnapshot(
        completedTasks: 0,
        totalStudyMinutes: 0,
      );
      expect(zero.totalXp, 0);
      expect(zero.level, 1);
      expect(zero.currentLevelXp, 0);
      expect(zero.nextLevelXp, 200);
      expect(zero.levelProgress, 0.0);
      expect(zero.levelPercent, 0);

      // 50 tasks * 20 = 1000 XP -> Level 4 (200 + 300 + 400 = 900; 100 / 500 = 20%)
      final at1000 = calculateXpPetSnapshot(
        completedTasks: 50,
        totalStudyMinutes: 0,
      );
      expect(at1000.totalXp, 1000);
      expect(at1000.level, 4);
      expect(at1000.currentLevelXp, 100);
      expect(at1000.nextLevelXp, 500);
      expect(at1000.levelProgress, closeTo(0.2, 0.001));
      expect(at1000.levelPercent, 20);

      // 3000 XP (150 tasks * 20) -> Level 7 (200+300+400+500+600+700 = 2700; 300 / 800 = 37.5%)
      final at3000 = calculateXpPetSnapshot(
        completedTasks: 150,
        totalStudyMinutes: 0,
      );
      expect(at3000.totalXp, 3000);
      expect(at3000.level, 7);
      expect(at3000.currentLevelXp, 300);
      expect(at3000.nextLevelXp, 800);
      expect(at3000.levelPercent, 38);

      // Study minutes, habits, and quests contribute to total XP
      final combined = calculateXpPetSnapshot(
        completedTasks: 2,
        totalStudyMinutes: 30,
        completedHabits: 4,
        completedQuestsXp: 60,
      );
      expect(combined.totalXp, 40 + 60 + 40 + 60);
      expect(combined.level, 2);
      expect(combined.currentLevelXp, 0);
      expect(combined.nextLevelXp, 300);
    });

    test('pet evolves at level milestones and responds to commands', () {
      const initial = PetCompanion();
      expect(initial.stage, PetStage.egg);

      final snapLv3 = calculateXpPetSnapshot(
        completedTasks: 0,
        totalStudyMinutes: 250, // 500 XP -> Level 3
        currentPet: initial,
      );
      expect(snapLv3.level, 3);
      expect(snapLv3.leveledUpPet, isTrue);
      expect(snapLv3.pet.stage, PetStage.sprout);
      expect(snapLv3.pet.mood, 100);

      final fed = applyPetCommand(
        snapLv3.pet.copyWith(energy: 50, mood: 60),
        PetActionCommand.feed,
      );
      expect(fed.energy, 75);
      expect(fed.mood, 75);

      final equipped = applyPetCommand(
        fed,
        PetActionCommand.equip,
        accessoryId: 'star_scarf',
      );
      expect(equipped.equippedAccessory, 'star_scarf');

      final jsonRoundTrip = PetCompanion.fromJson(equipped.toJson());
      expect(jsonRoundTrip.equippedAccessory, 'star_scarf');
      expect(jsonRoundTrip.stage, PetStage.sprout);
      expect(PetStage.forLevel(6), PetStage.companion);
      expect(PetStage.forLevel(11), PetStage.guardian);
      expect(PetStage.forLevel(21), PetStage.legend);
    });
  });
}
