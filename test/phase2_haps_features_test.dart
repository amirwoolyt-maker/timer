// ignore_for_file: deprecated_member_use
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/gamification/xp_pet_service.dart';
import 'package:rahyar/data/catalog/iran_curriculum.dart';
import 'package:rahyar/data/catalog/iran_syllabus.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/study_tools/daily_coach_card.dart';
import 'package:rahyar/features/study_tools/report_card_sheet.dart';
import 'package:rahyar/features/study_tools/study_tools_store.dart';
import 'package:rahyar/features/study_tools/syllabus_page.dart';

void main() {
  test('computeRealityCheck warns when remaining goal exceeds time till midnight', () {
    final lateNight = DateTime(2026, 12, 29, 23, 0); // 60m left
    final check = computeRealityCheck(
      goalMinutes: 240,
      studiedTodayMinutes: 120,
      now: lateNight,
    );
    expect(check.remainingGoalMinutes, 120);
    expect(check.minutesUntilMidnight, 60);
    expect(check.isUnrealistic, isTrue);
    expect(check.isGoalMet, isFalse);

    final met = computeRealityCheck(
      goalMinutes: 240,
      studiedTodayMinutes: 260,
      now: lateNight,
    );
    expect(met.isGoalMet, isTrue);
    expect(met.isUnrealistic, isFalse);
  });

  test('DailyMit resets automatically when date changes', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final yesterday = DateTime(2026, 12, 28, 12);
    final today = DateTime(2026, 12, 29, 12);
    await saveDailyMit(
      db,
      DailyMit(title: 'تست زیست', dateKey: isoDateKey(yesterday)),
    );
    final rows = await db.select(db.appPreferences).get();
    expect(loadDailyMit(rows, today), isNull);
    expect(loadDailyMit(rows, yesterday)?.title, 'تست زیست');
  });

  test('Syllabus progress persistence and nextUncompletedSubtopic', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final subject = iranCurriculumCatalog.firstWhere((s) => s.id == 'taj-10-bio');
    final firstCh = syllabusChaptersFor(subject).first;
    final firstKey = syllabusSubtopicKey(
      subject.id,
      firstCh.id,
      firstCh.subtopics.first.id,
    );

    await toggleSyllabusSubtopic(db, subtopicKey: firstKey, completed: true);
    final rows = await db.select(db.appPreferences).get();
    final map = loadSyllabusProgress(rows);
    expect(map[firstKey]?.completed, isTrue);

    final completedSet = {
      for (final e in map.entries)
        if (e.value.completed) e.key,
    };
    final p = syllabusSubjectProgress(subject, completedSet);
    expect(p.done, 1);
    expect(p.total, greaterThan(1));

    final next = nextUncompletedSubtopic(
      grade: '10',
      track: StudyTrack.tajrobi,
      completedKeys: completedSet,
    );
    expect(next, isNotNull);
    expect(
      syllabusSubtopicKey(next!.subject.id, next.chapter.id, next.subtopic.id),
      isNot(firstKey),
    );
  });

  testWidgets('DailyReportCard renders cleanly at 320px 1.5x without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(12),
                child: DailyReportCard(
                  english: false,
                  userName: 'امیرحسین رضایی',
                  subtitle: 'دوازدهم · تجربی',
                  dateLabel: '۹ دی ۱۴۰۵',
                  dday: null,
                  todayMinutes: 145,
                  weekMinutes: 890,
                  weekTests: 320,
                  completedTasks: 14,
                  level: 2,
                  totalXp: 16250,
                  streakDays: 9,
                  topSubjects: [
                    MapEntry('زیست‌شناسی (۳)', 360),
                    MapEntry('فیزیک (۳)', 240),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('امیرحسین رضایی'), findsOneWidget);
  });

  testWidgets('DailyCoachCard renders cleanly at 360px 1.4x', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.4)),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(12),
                  child: DailyCoachCard(
                    sessions: [],
                    prefs: [],
                    english: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('daily-coach-card')), findsOneWidget);
  });

  testWidgets('SyllabusPage renders cleanly at 360px 1.4x', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWith((_) => Stream.value(const [])),
        ],
        child: const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(1.4)),
              child: SyllabusPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('مسیر کتاب‌ها و فصل‌ها'), findsOneWidget);
  });

  test('CompassFeedbackState persists snooze and like/dislike preferences', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final until = DateTime.now().add(const Duration(hours: 2));
    await saveCompassState(
      db,
      CompassFeedbackState(
        snoozedUntilMs: until.millisecondsSinceEpoch,
        likedSubjectIds: const ['taj-10-bio'],
        dislikedSubjectIds: const ['g10-farsi'],
      ),
    );
    final rows = await db.select(db.appPreferences).get();
    final loaded = loadCompassState(rows);
    expect(loaded.isSnoozed(), isTrue);
    expect(loaded.likedSubjectIds, contains('taj-10-bio'));
    expect(loaded.dislikedSubjectIds, contains('g10-farsi'));
  });
}
