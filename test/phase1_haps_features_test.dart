// ignore_for_file: deprecated_member_use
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
import 'package:rahyar/features/analytics/study_analytics_page.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/study_tools/dday_sheet.dart';
import 'package:rahyar/features/study_tools/study_tools_store.dart';

void main() {
  group('Phase 1 study tools store', () {
    test('DDayGoal calculates remaining days and round-trips JSON', () {
      final now = DateTime(2026, 12, 29, 14);
      final goal = DDayGoal(
        title: 'کنکور تجربی',
        targetDate: DateTime(2027, 5, 28),
      );
      expect(goal.daysRemaining(now), 150);
      final decoded = DDayGoal.fromJson(goal.toJson());
      expect(decoded, isNotNull);
      expect(decoded!.title, 'کنکور تجربی');
      expect(decoded.daysRemaining(now), 150);
    });

    test('TestLogEntry filters by date window and subject', () {
      final today = DateTime(2026, 12, 29);
      final logs = [
        TestLogEntry(
          id: '1',
          subject: 'فیزیک',
          count: 30,
          date: isoDateKey(today),
        ),
        TestLogEntry(
          id: '2',
          subject: 'ریاضی',
          count: 20,
          date: isoDateKey(today.subtract(const Duration(days: 2))),
        ),
        TestLogEntry(
          id: '3',
          subject: 'فیزیک',
          count: 15,
          date: isoDateKey(today.subtract(const Duration(days: 10))),
        ),
      ];

      expect(
        sumTestLogsInWindow(
          logs,
          start: today.subtract(const Duration(days: 6)),
          end: today,
        ),
        50,
      );
      expect(
        sumTestLogsInWindow(
          logs,
          start: today.subtract(const Duration(days: 6)),
          end: today,
          subject: 'فیزیک',
        ),
        30,
      );
    });

    test('TimerPrefs enforces safe bounds and round-trips JSON', () {
      const defaults = TimerPrefs();
      expect(defaults.autoFocusLock, isFalse);
      expect(defaults.sessionCapMinutes, kMaxStudySessionMinutes);

      final parsed = TimerPrefs.fromJson({
        'autoFocusLock': true,
        'sessionCapMinutes': 9999,
      });
      expect(parsed.autoFocusLock, isTrue);
      expect(parsed.sessionCapMinutes, 360);
    });
  });

  testWidgets('DDayBadge opens sheet and persists exam countdown at 360x800', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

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
          home: const Scaffold(body: Center(child: DDayBadge())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تنظیم روزشمار'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dday-badge')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dday-sheet')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('dday-title-field')), 'کنکور');
    await tester.enterText(find.byKey(const Key('dday-days-field')), '۱۲۰');
    await tester.tap(find.byKey(const Key('dday-save')));
    await tester.pumpAndSettle();

    final prefs = await tester.runAsync(() => db.select(db.appPreferences).get());
    final saved = loadDDay(prefs!);
    expect(saved, isNotNull);
    expect(saved!.title, 'کنکور');
    expect(saved.daysRemaining(), 120);
    expect(find.textContaining('۱۲۰ روز'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('StudyAnalyticsWidget shows real test count and supports bulk daily logging', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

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
          home: const Scaffold(
            body: SingleChildScrollView(
              child: StudyAnalyticsWidget(sessions: [], tasks: []),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تعداد تست'), findsOneWidget);
    await tester.tap(find.byKey(const Key('analytics-bulk-log')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('bulk-log-sheet')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('bulk-log-subject')), 'زیست‌شناسی');
    await tester.enterText(find.byKey(const Key('bulk-log-minutes')), '۹۰');
    await tester.enterText(find.byKey(const Key('bulk-log-tests')), '۴۰');
    await tester.ensureVisible(find.byKey(const Key('bulk-log-save')));
    await tester.tap(find.byKey(const Key('bulk-log-save')));
    await tester.pumpAndSettle();

    final prefs = await tester.runAsync(() => db.select(db.appPreferences).get());
    final logs = loadTestLogs(prefs!);
    expect(logs, hasLength(1));
    expect(logs.single.subject, 'زیست‌شناسی');
    expect(logs.single.count, 40);

    final sessions = await tester.runAsync(() => db.select(db.studySessions).get());
    expect(sessions, hasLength(1));
    expect(sessions!.single.durationMinutes, 90);
    expect(find.text('۴۰'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('FocusModePage displays auto-focus toggle, 3hr cap, and Family DNS card', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const Scaffold(body: FocusModePage()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byKey(const Key('timer-smart-guards-card')), findsOneWidget);
    expect(find.byKey(const Key('timer-auto-focus-toggle')), findsOneWidget);
    expect(find.byKey(const Key('family-dns-card')), findsOneWidget);
    expect(find.text(kFamilyDnsHost), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('timer-auto-focus-toggle')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const Key('timer-auto-focus-toggle')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    final prefs = await tester.runAsync(() => db.select(db.appPreferences).get());
    expect(loadTimerPrefs(prefs!).autoFocusLock, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
