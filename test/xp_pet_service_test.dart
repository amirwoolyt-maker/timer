// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/gamification/xp_pet_service.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';

void main() {
  group('Fixed 8-level XpPetService', () {
    test('enforces challenging 8-level curve requiring 10+ heavy days for Level 2 with neutral numeric labels', () {
      expect(kMaxXpLevel, 8);
      expect(kXpLevelCumulativeThresholds, hasLength(8));
      expect(kXpLevelCumulativeThresholds.first, 0);
      expect(kXpLevelCumulativeThresholds[1], 15000);
      expect(kXpLevelCumulativeThresholds.last, 900000);
      expect(formatXpNumber(15000, english: true), '15,000');
      expect(formatXpNumber(900000, english: false), '۹۰۰٬۰۰۰');

      final zero = calculateXpPetSnapshot(
        completedTasks: 0,
        totalStudyMinutes: 0,
      );
      expect(zero.totalXp, 0);
      expect(zero.level, 1);
      expect(zero.currentLevelXp, 0);
      expect(zero.nextLevelXp, 15000);
      expect(zero.levelProgress, 0.0);
      expect(zero.levelTitle(english: true), 'Level 1');
      expect(zero.levelTitle(english: false), 'سطح ۱');

      // 9 heavy days (~1,400 XP/day = 12,600 XP) must still be Level 1!
      final nineHeavyDays = buildSnapshotFromBreakdown(
        const XpBreakdown(tasksXp: 12600),
      );
      expect(nineHeavyDays.level, 1);
      expect(nineHeavyDays.levelPercent, 84);
      expect(nineHeavyDays.xpToNextLevel, 2400);

      // 15,000 XP -> Level 2 (step 2 -> 3 is 30,000 XP)
      final at15000 = calculateXpPetSnapshot(
        completedTasks: 750,
        totalStudyMinutes: 0,
      );
      expect(at15000.totalXp, 15000);
      expect(at15000.level, 2);
      expect(at15000.currentLevelXp, 0);
      expect(at15000.nextLevelXp, 30000);
      expect(at15000.levelTitle(english: true), 'Level 2');
      expect(at15000.levelTitle(english: false), 'سطح ۲');

      // 45,000 XP -> Level 3 (15,000 + 30,000)
      final at45000 = buildSnapshotFromBreakdown(
        const XpBreakdown(tasksXp: 45000),
      );
      expect(at45000.level, 3);
      expect(at45000.nextLevelXp, 55000);
      expect(at45000.levelTitle(english: false), 'سطح ۳');

      // 950,000 XP -> capped at Level 8 (Max)
      final maxed = buildSnapshotFromBreakdown(
        const XpBreakdown(tasksXp: 950000),
      );
      expect(maxed.level, 8);
      expect(maxed.isMaxLevel, isTrue);
      expect(maxed.levelProgress, 1.0);
      expect(maxed.levelPercent, 100);
      expect(maxed.xpToNextLevel, 0);
      expect(maxed.levelTitle(english: true), 'Level 8');
      expect(maxed.levelTitle(english: false), 'سطح ۸');

      // Verify zero invented rank titles across levels 1..8
      const forbidden = [
        'تازه‌کار',
        'جوینده',
        'پرتلاش',
        'هدفمند',
        'پیشرو',
        'حرفه‌ای',
        'قهرمان',
        'اسطوره',
        'Beginner',
        'Seeker',
        'Striver',
        'Pioneer',
        'Champion',
        'Legend',
      ];
      for (var lvl = 1; lvl <= kMaxXpLevel; lvl++) {
        final snap = buildSnapshotFromBreakdown(
          XpBreakdown(tasksXp: cumulativeXpForLevel(lvl)),
        );
        expect(snap.level, lvl);
        for (final word in forbidden) {
          expect(snap.levelTitle(english: false), isNot(contains(word)));
          expect(snap.levelTitle(english: true), isNot(contains(word)));
        }
      }
    });

    test('maintaining a streak yields significantly more XP than isolated days', () {
      final now = DateTime(2026, 12, 29);
      final consecutive7 = [
        for (var i = 0; i < 7; i++) now.subtract(Duration(days: i)),
      ];
      final isolated7 = [
        for (var i = 0; i < 7; i++) now.subtract(Duration(days: i * 2)),
      ];

      final streakStats = computeActivityStreakStats(
        consecutive7,
        nowOverride: now,
      );
      final isolatedStats = computeActivityStreakStats(
        isolated7,
        nowOverride: now,
      );

      expect(streakStats.currentStreak, 7);
      expect(streakStats.longestStreak, 7);
      // Days 2..6 = 5*10 = 50, day 7 = 20 -> 70 daily bonus
      expect(streakStats.streakDailyBonusXp, 70);
      // Milestones: 3d (75) + 7d (200) = 275
      expect(streakStats.streakMilestoneXp, 275);
      expect(streakStats.totalStreakXp, 345);
      expect(streakStats.nextMilestoneDays, 14);
      expect(streakStats.nextMilestoneXp, 450);

      expect(isolatedStats.currentStreak, 1);
      expect(isolatedStats.longestStreak, 1);
      expect(isolatedStats.totalStreakXp, 0);
      expect(streakStats.totalStreakXp, greaterThan(isolatedStats.totalStreakXp));
    });

    test('pet evolves cleanly inside 8-level cap and responds to commands', () {
      const initial = PetCompanion();
      expect(initial.stage, PetStage.egg);
      expect(PetStage.forLevel(1), PetStage.egg);
      expect(PetStage.forLevel(2), PetStage.egg);
      expect(PetStage.forLevel(3), PetStage.sprout);
      expect(PetStage.forLevel(4), PetStage.sprout);
      expect(PetStage.forLevel(5), PetStage.companion);
      expect(PetStage.forLevel(6), PetStage.companion);
      expect(PetStage.forLevel(7), PetStage.guardian);
      expect(PetStage.forLevel(8), PetStage.legend);

      final snapLv3 = buildSnapshotFromBreakdown(
        XpBreakdown(tasksXp: cumulativeXpForLevel(3)),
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

      final roundTrip = PetCompanion.fromJson(equipped.toJson());
      expect(roundTrip.equippedAccessory, 'star_scarf');
      expect(roundTrip.stage, PetStage.sprout);
    });

    test('ignores legacy manual quest XP and caps spam safely', () {
      final prefs = <AppPreference>[
        AppPreference(
          key: 'tools.customQuests',
          value: jsonEncode([
            // Legacy completed quest with inflated manual XP: 999
            {'id': 'legacy-1', 'title': 'Cheat', 'current': 1, 'target': 1, 'xp': 999, 'completed': true},
            // 4 completed on same day -> capped at 3
            {'id': 'd1', 'title': 'D1', 'current': 1, 'target': 1, 'completed': true, 'completedAt': '2026-12-29'},
            {'id': 'd2', 'title': 'D2', 'current': 1, 'target': 1, 'completed': true, 'completedAt': '2026-12-29'},
            {'id': 'd3', 'title': 'D3', 'current': 1, 'target': 1, 'completed': true, 'completedAt': '2026-12-29'},
            {'id': 'd4', 'title': 'D4', 'current': 1, 'target': 1, 'completed': true, 'completedAt': '2026-12-29'},
          ]),
        ),
      ];
      expect(countCompletedPersonalQuests(prefs), 4);
      final snap = calculateUnifiedXpPetSnapshot(
        tasks: const [],
        sessions: const [],
        notes: const [],
        prefs: prefs,
        nowOverride: DateTime(2026, 12, 29),
      );
      expect(snap.breakdown.personalQuestsXp, 4 * XpRules.personalQuestCompleted);
    });

    test('tracks login, alarms, planner blocks, notes cap, and Top-10 leaderboard rewards idempotently', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final day1 = DateTime(2026, 12, 28, 9);
      final day2 = DateTime(2026, 12, 29, 9);

      // Idempotent daily login
      expect(await recordDailyLogin(db, now: day1), isTrue);
      expect(await recordDailyLogin(db, now: day1), isFalse);
      expect(await recordDailyLogin(db, now: day2), isTrue);

      // Idempotent alarm challenge (capped at maxAlarmsPerDay=5)
      expect(await recordAlarmChallengeSolved(db, 'a1', now: day2), isTrue);
      expect(await recordAlarmChallengeSolved(db, 'a1', now: day2), isFalse);
      expect(await recordAlarmChallengeSolved(db, 'a2', now: day2), isTrue);

      // Leaderboard Top-10 rewards across multiple board types; rank upgrade replaces, doesn't stack
      expect(await recordLeaderboardTop10Reward(db, boardId: 'pomodoro', rank: 5, now: day2), isTrue);
      expect(await recordLeaderboardTop10Reward(db, boardId: 'pomodoro', rank: 8, now: day2), isFalse);
      expect(await recordLeaderboardTop10Reward(db, boardId: 'pomodoro', rank: 2, now: day2), isTrue);
      expect(await recordLeaderboardTop10Reward(db, boardId: 'general:ادبیات', rank: 1, now: day2), isTrue);
      expect(await recordLeaderboardTop10Reward(db, boardId: 'specialized:experimental:زیست‌شناسی', rank: 10, now: day2), isTrue);
      expect(await recordLeaderboardTop10Reward(db, boardId: 'pomodoro', rank: 11, now: day2), isFalse);

      // System quest award persistence
      expect(
        await recordCompletedSystemQuests(
          db,
          dailyCompletedIds: const ['daily_tasks'],
          weeklyCompletedIds: const ['weekly_notes', 'invalid_id'],
          now: day2,
        ),
        isTrue,
      );
      expect(
        await recordCompletedSystemQuests(
          db,
          dailyCompletedIds: const ['daily_tasks'],
          now: day2,
        ),
        isFalse,
      );

      final prefs = await db.select(db.appPreferences).get();
      final notes = List.generate(
        60,
        (i) => Note(
          id: 'n$i',
          title: 'Note $i',
          body: 'Content $i',
          pinned: false,
          updatedAt: day2,
          deletedAt: null,
        ),
      );
      final sessions = [
        StudySession(
          id: 's1',
          subject: 'ریاضی',
          durationMinutes: 120,
          startedAt: day2,
        ),
      ];

      final snap = calculateUnifiedXpPetSnapshot(
        tasks: const [],
        sessions: sessions,
        notes: notes,
        prefs: prefs,
        completedPlannerBlocks: 3,
        nowOverride: day2,
      );

      expect(snap.breakdown.loginXp, 2 * XpRules.dailyLogin);
      expect(snap.breakdown.alarmsXp, 2 * XpRules.alarmChallengeSolved);
      expect(snap.breakdown.plannerBlocksXp, 3 * XpRules.plannerBlockCompleted);
      expect(snap.breakdown.notesXp, XpRules.maxNotesCount * XpRules.noteActive);
      expect(snap.breakdown.studyMinutesXp, 120 * XpRules.studyMinute);
      expect(snap.breakdown.fullHoursXp, 2 * XpRules.fullHourBonus);
      expect(
        snap.breakdown.systemQuestsXp,
        XpRules.dailyTasksQuest +
            XpRules.dailyStudyQuest +
            XpRules.weeklyNotesQuest,
      );
      expect(
        snap.breakdown.leaderboardXp,
        XpRules.leaderboardBonusForRank(2) +
            XpRules.leaderboardBonusForRank(1) +
            XpRules.leaderboardBonusForRank(10),
      );
      expect(snap.breakdown.streakDailyXp, XpRules.streakDailyBonus(2));
      expect(snap.totalXp, snap.breakdown.total);
    });
  });

  testWidgets('DashboardPage and TasksPage share identical XP and show 8-level rules sheet without fake rank names', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    final now = DateTime.now();

    await tester.runAsync(() async {
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't1',
          title: 'تست اول',
          completed: const Value(true),
          completedAt: Value(now),
          createdAt: now,
        ),
      );
      await db.into(db.studySessions).insert(
        StudySessionsCompanion.insert(
          id: 's1',
          subject: const Value('فیزیک'),
          durationMinutes: 60,
          startedAt: now,
        ),
      );
      await db.savePreference(
        'tools.customQuests',
        jsonEncode([
          {'id': 'q1', 'title': 'مرور', 'current': 1, 'target': 1, 'xp': 999, 'completed': true},
        ]),
      );
      await recordDailyLogin(db, now: now);
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          languageProvider.overrideWith((ref) => false),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          locale: const Locale('fa'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('fa'), Locale('en')],
          home: const Scaffold(body: DashboardPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Expected: 15 login + 20 task + 120 study + 20 full hour + 40 fixed quest + 50 daily_study quest = 265 XP
    expect(find.text('۲۶۵'), findsWidgets);
    expect(find.text('سطح ۱'), findsWidgets);
    expect(find.textContaining('تازه‌کار'), findsNothing);
    expect(find.textContaining('جوینده'), findsNothing);
    expect(find.textContaining('قهرمان'), findsNothing);

    await tester.tap(find.byKey(const Key('dashboard-open-xp-rules')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('xp-rules-sheet')), findsOneWidget);
    for (var lvl = 1; lvl <= 8; lvl++) {
      expect(find.byKey(Key('xp-level-row-$lvl')), findsOneWidget);
    }
    expect(find.textContaining('تازه‌کار'), findsNothing);
    expect(find.textContaining('اسطوره'), findsNothing);
    expect(tester.takeException(), isNull);

    // Close sheet and confirm TasksPage matches exact same XP (265)
    Navigator.of(tester.element(find.byKey(const Key('xp-rules-sheet')))).pop();
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          languageProvider.overrideWith((ref) => false),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          locale: const Locale('fa'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('fa'), Locale('en')],
          home: const Scaffold(body: TasksPage()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('۲۶۵ امتیاز'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
