// ignore_for_file: deprecated_member_use
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/core/utils/profanity_filter.dart';
import 'package:rahyar/data/catalog/iran_curriculum.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/local/note_meta.dart';
import 'package:rahyar/data/online/leaderboard_repository.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/analytics/study_analytics_page.dart';
import 'package:rahyar/features/appearance/appearance_page.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/more/presentation/cycle_health_section.dart';
import 'package:shamsi_date/shamsi_date.dart';

void main() {
  group('Profanity filter (anti-obfuscation)', () {
    test('masks Persian, Finglish, English, spaced, repeated and fancy-font profanity', () {
      expect(maskProfanity('کیر'), contains('*'));
      expect(maskProfanity('ک و ن'), contains('*'));
      expect(maskProfanity('کـووون'), contains('*'));
      expect(maskProfanity('f u c k'), contains('*'));
      expect(maskProfanity('fuuuuck'), contains('*'));
      expect(maskProfanity('𝐟𝐮𝐜𝐤'), contains('*')); // mathematical bold unicode
      expect(maskProfanity('ｆｕｃｋ'), contains('*')); // fullwidth unicode
      expect(maskProfanity('k.o.n.i'), contains('*'));
      expect(maskProfanity('s h i t'), contains('*'));
    });

    test('preserves normal academic Persian & English names/majors', () {
      expect(maskProfanity('امیرعلی رضایی'), 'امیرعلی رضایی');
      expect(maskProfanity('مهندسی کامپیوتر'), 'مهندسی کامپیوتر');
      expect(maskProfanity('پزشکی و کنکور'), 'پزشکی و کنکور');
      expect(maskProfanity('کلاس ریاضی'), 'کلاس ریاضی');
    });
  });

  group('UserProfile mandatory fields, elementary no-track, university custom major & 30-day lock', () {
    test('elementary requires no track/major while high school and university require it', () {
      const elem = UserProfile(
        name: 'سارا',
        age: 10,
        grade: 'elementary',
        gender: 'female',
        avatar: 'cat',
      );
      expect(elem.complete, isTrue);

      const hsMissing = UserProfile(
        name: 'رضا',
        age: 17,
        grade: '12',
        gender: 'male',
        avatar: 'fox',
      );
      expect(hsMissing.complete, isFalse);

      final hsComplete = UserProfile(
        name: 'رضا',
        age: 17,
        grade: '12',
        gender: 'male',
        avatar: 'fox',
        subject: 'علوم تجربی',
      );
      expect(hsComplete.complete, isTrue);

      const uniMissing = UserProfile(
        name: 'مریم',
        age: 20,
        grade: 'student',
        gender: 'female',
        avatar: 'owl',
      );
      expect(uniMissing.complete, isFalse);

      const uniComplete = UserProfile(
        name: 'مریم',
        age: 20,
        grade: 'student',
        gender: 'female',
        avatar: 'owl',
        subject: 'مهندسی کامپیوتر',
      );
      expect(uniComplete.complete, isTrue);
    });

    test('30-day lock blocks edits to locked fields until 30 days pass', () {
      final now = DateTime(2026, 5, 10);
      final recent = UserProfile(
        name: 'علی',
        age: 17,
        grade: '12',
        gender: 'male',
        avatar: 'fox',
        subject: 'ریاضی و فیزیک',
        lockedFieldsUpdatedAt: now.subtract(const Duration(days: 10)),
      );
      expect(recent.canEditLockedFields(now), isFalse);
      expect(recent.remainingLockDays(now), 20);

      final expired = UserProfile(
        name: 'علی',
        age: 17,
        grade: '12',
        gender: 'male',
        avatar: 'fox',
        subject: 'ریاضی و فیزیک',
        lockedFieldsUpdatedAt: now.subtract(const Duration(days: 31)),
      );
      expect(expired.canEditLockedFields(now), isTrue);
      expect(expired.remainingLockDays(now), 0);
    });
  });

  group('Cycle Health Tracker gender gate & Jalali >= 1405 rule', () {
    test('rejects dates before 1405 and future dates; accepts 1405+', () {
      final now = Jalali(1405, 9, 20).toDateTime();
      final oldDate = Jalali(1404, 12, 29).toDateTime();
      final validDate = Jalali(1405, 1, 1).toDateTime();
      final futureDate = Jalali(1405, 10, 5).toDateTime();

      expect(validateCycleStartDate(oldDate, now: now), isNotNull);
      expect(validateCycleStartDate(futureDate, now: now), isNotNull);
      expect(validateCycleStartDate(validDate, now: now), isNull);
    });

    test('is female-only', () {
      expect(isCycleTrackerAllowed('female'), isTrue);
      expect(isCycleTrackerAllowed('male'), isFalse);
      expect(isCycleTrackerAllowed(''), isFalse);
    });
  });

  group('Whole-hour Top-10 leaderboards & track isolation', () {
    test('general boards are shared across tracks while specialized boards are separated', () {
      final tajrobiBoards = leaderboardBoardsForProfile(
        grade: '12',
        track: StudyTrack.tajrobi,
      );
      final riyaziBoards = leaderboardBoardsForProfile(
        grade: '12',
        track: StudyTrack.riyazi,
      );

      // Pomodoro exists in both.
      expect(tajrobiBoards.any((b) => b.id == 'pomodoro'), isTrue);
      expect(riyaziBoards.any((b) => b.id == 'pomodoro'), isTrue);

      // General subject IDs match across tracks.
      final tajrobiGen = tajrobiBoards
          .where((b) => !b.isPomodoro && b.isGeneral)
          .map((b) => b.id)
          .toSet();
      final riyaziGen = riyaziBoards
          .where((b) => !b.isPomodoro && b.isGeneral)
          .map((b) => b.id)
          .toSet();
      expect(tajrobiGen.intersection(riyaziGen), isNotEmpty);

      // Specialized Physics boards are strictly different per track!
      final tPhys = tajrobiBoards.firstWhere((b) => b.title.contains('فیزیک'));
      final rPhys = riyaziBoards.firstWhere((b) => b.title.contains('فیزیک'));
      expect(tPhys.id, isNot(rPhys.id));
    });

    test('stores only whole hours, caps at Top 10, and tracks cheat reset reason', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final repo = HybridLeaderboardRepository(db: db, backend: null);

      for (var i = 1; i <= 14; i++) {
        await repo.publishWholeHours(
          boardId: 'pomodoro',
          user: CloudUser(
            id: 'u$i',
            email: 'u$i@example.com',
            name: 'کاربر $i',
          ),
          totalMinutes: i * 60 + 45, // +45 min must NOT appear as fraction
        );
      }

      final top10 = await repo.fetchTop10('pomodoro');
      expect(top10, hasLength(10));
      expect(top10.first.hours, 14);
      expect(top10.last.hours, 5);

      await repo.resetUserScore(
        boardId: 'pomodoro',
        userId: 'u14',
        reason: 'ثبت ساعت غیرواقعی',
      );
      final resetNotice = await repo.fetchResetNotice('pomodoro', 'u14');
      expect(resetNotice?.wasReset, isTrue);
      expect(resetNotice?.resetReason, 'ثبت ساعت غیرواقعی');
      final afterReset = await repo.fetchTop10('pomodoro');
      expect(afterReset.any((e) => e.userId == 'u14'), isFalse);
    });
  });

  group('UI widgets: Settings Profile-first, NoteMeta & StudyAnalyticsWidget', () {
    testWidgets('SettingsPage renders Profile card BEFORE Settings controls', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: SettingsPage(),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 200));

      final profileRect = tester.getRect(find.byKey(const Key('settings-profile-first')));
      final brightnessRect = tester.getRect(find.byKey(const Key('settings-brightness')));
      expect(profileRect.top, lessThan(brightnessRect.top));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
    });

    testWidgets('MoreGrid hides Cycle Health for male profiles and shows for female profiles', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => db.savePreference('profile.gender', 'male'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: Directionality(
                textDirection: TextDirection.rtl,
                child: MoreGrid(onSelect: (_) {}),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('چرخه سلامت'), findsNothing);

      await tester.runAsync(() => db.savePreference('profile.gender', 'female'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('چرخه سلامت'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
    });

    testWidgets('StudyAnalyticsWidget renders smooth chart and switches periods', (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final now = DateTime.now();
      final sessions = [
        StudySession(id: 's1', subject: 'زیست‌شناسی (۳)', durationMinutes: 90, startedAt: now),
        StudySession(
          id: 's2',
          subject: 'شیمی (۳)',
          durationMinutes: 60,
          startedAt: now.subtract(const Duration(days: 1)),
        ),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: StudyAnalyticsWidget(sessions: sessions, tasks: const []),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('مطالعهٔ ۷ روز اخیر'), findsOneWidget);
      await tester.tap(find.text('ماهانه'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('مطالعهٔ ۴ هفتهٔ اخیر'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
    });

    test('NoteMeta JSON round-trips color, tag, checklist and images', () {
      const meta = NoteMeta(
        colorId: 'lavender',
        tag: 'formula',
        fontScale: 1.2,
        checklist: [NoteChecklistItem(id: '1', text: 'مرور', done: true)],
        imagePaths: ['/tmp/a.jpg'],
      );
      final decoded = NoteMeta.fromJson(meta.toJson());
      expect(decoded.colorId, 'lavender');
      expect(decoded.tag, 'formula');
      expect(decoded.checklist.first.done, isTrue);
      expect(decoded.imagePaths, ['/tmp/a.jpg']);
    });
  });
}
