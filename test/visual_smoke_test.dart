// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:rahyar/core/gamification/xp_pet_service.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/core/theme/app_scenes.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/core/utils/formatters.dart';
import 'package:rahyar/data/konkoor_db/konkoor_db.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/features/analytics/study_analytics_page.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/planner/weekly_map_page.dart';
import 'package:rahyar/main.dart';
import 'support/fake_online_backend.dart';

class _RootZoneKonkoorRepo extends KonkoorPlannerRepository {
  _RootZoneKonkoorRepo(super.database);
  Future<T> _io<T>(Future<T> Function() action) => Zone.root.run(action);

  @override
  Future<DailySchedule> upsertSchedule(DailySchedule schedule) =>
      _io(() => super.upsertSchedule(schedule));

  @override
  Future<NotificationSettings> saveNotificationSettings(
    NotificationSettings settings,
  ) => _io(() => super.saveNotificationSettings(settings));

  @override
  Future<void> markLegacyDriftMigrated() => _io(super.markLegacyDriftMigrated);
}

Future<void> snapshot(WidgetTester tester, GlobalKey key, String name) async {
  if (!const bool.fromEnvironment('WRITE_QA_IMAGES')) return;
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('build/qa/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  testWidgets(
    'star field and account layout fit a phone in dark and light themes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.runAsync(() async {
        final font = FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
        await font.load();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      });
      for (final dark in [true, false]) {
        final db = AppDatabase(NativeDatabase.memory());
        await tester.runAsync(() => db.savePreference('profile.grade', '10'));
        await tester.runAsync(
          () => db.savePreference('profile.gender:visual', 'unspecified'),
        );
        final key = GlobalKey();
        final backend = FakeOnlineBackend()
          ..user = const CloudUser(
            id: 'visual',
            email: 'test@example.com',
            name: 'همراه',
            profile: UserProfile(
              name: 'همراه',
              age: 18,
              grade: '12',
              gender: 'female',
              avatar: 'fox',
              subject: 'علوم تجربی',
            ),
          );
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: ProviderScope(
              overrides: [
                databaseProvider.overrideWithValue(db),
                onlineBackendProvider.overrideWithValue(backend),
                darkModeProvider.overrideWith((ref) => dark),
              ],
              child: const RahyarApp(),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(CosmicGlow), findsOneWidget);
        expect(tester.takeException(), isNull);
        await snapshot(tester, key, dark ? 'stars-dark' : 'stars-light');
        backend.user = null;
        ProviderScope.containerOf(
          tester.element(find.byType(AppShell)),
        ).invalidate(cloudUserProvider);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('به راهیار خوش آمدی'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await snapshot(tester, key, dark ? 'account-dark' : 'account-light');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.runAsync(db.close);
        await backend.events.close();
      }
    },
  );

  testWidgets(
    'CloudflareBackend password AuthGate uses onPrimary contrast on 1600x900 landscape',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1600, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase(NativeDatabase.memory());
      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        db,
        (method, uri, headers, body) async =>
            const CloudflareHttpResponse(401, '{"error":"unauth"}'),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(backend),
            darkModeProvider.overrideWith((ref) => true),
          ],
          child: const RahyarApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      final loginTab = find.byKey(const Key('auth-tab-login'));
      expect(loginTab, findsOneWidget);
      final loginText = tester.widget<Text>(
        find.descendant(of: loginTab, matching: find.byType(Text)),
      );
      final expectedOnPrimary = Theme.of(
        tester.element(loginTab),
      ).colorScheme.onPrimary;
      expect(loginText.style?.color, expectedOnPrimary);
      expect(loginText.style?.color, isNot(Colors.white));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
      backend.close();
    },
  );

  testWidgets(
    '1600x900 landscape shell eliminates overlaps, widens grid, and keeps Start above nav',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1600, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => db.savePreference('profile.grade', '12'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(null),
            darkModeProvider.overrideWith((ref) => true),
          ],
          child: const RahyarApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      // TasksPage: FAB does not overlap search bar and stays above nav.
      final navRect = tester.getRect(find.byType(AppNavigation));
      final addTaskRect = tester.getRect(find.byKey(const Key('add-task')));
      final searchRect = tester.getRect(find.byKey(const Key('task-search')));
      expect(addTaskRect.bottom, lessThanOrEqualTo(navRect.top));
      expect(addTaskRect.overlaps(searchRect), isFalse);

      // Focus / StudyTimerPage: primary Start button sits cleanly above bottom nav.
      await tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.byTooltip('تمرکز'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      final startRect = tester.getRect(find.byKey(const Key('timer-toggle')));
      final navRectFocus = tester.getRect(find.byType(AppNavigation));
      expect(startRect.bottom, lessThanOrEqualTo(navRectFocus.top));
      expect(find.byKey(const Key('timer-toggle')).hitTestable(), findsOneWidget);

      // MoreGrid: 4 columns on 1600px landscape with compact tiles.
      await tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.byTooltip('بیشتر'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      final dashCard = tester.getRect(find.text('داشبورد آمار').first);
      final calCard = tester.getRect(find.text('تقویم').first);
      final timerCard = tester.getRect(find.text('تایمر درس').first);
      final projCard = tester.getRect(find.text('پروژه‌ها').first);
      expect(dashCard.top, closeTo(calCard.top, 2));
      expect(dashCard.top, closeTo(timerCard.top, 2));
      expect(dashCard.top, closeTo(projCard.top, 2));

      // DashboardPage: uses BackButtonIcon and high-opacity hero card.
      await tester.tap(find.text('داشبورد آمار').first);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BackButtonIcon), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
    },
  );

  testWidgets(
    'WeeklyMapPage fixes chevron directions, button copy, pill contrast, and above-the-fold day row',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1600, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('rahyar_wm_visual_'),
      );
      final hiveDb = await tester.runAsync(() async {
        Hive.init(dir!.path);
        return KonkoorDatabase.openAtPath(dir.path);
      });
      final repo = _RootZoneKonkoorRepo(hiveDb!);
      final sqlDb = AppDatabase(NativeDatabase.memory());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(sqlDb),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
            konkoorRepositoryProvider.overrideWith((ref) async => repo),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true, scene: AppScene.cosmic),
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: WeeklyMapPage()),
            ),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      await tester.pumpAndSettle();

      // Hero button renamed to avoid duplicating 'بازه ساعتی'.
      expect(find.text('افزودن ساعت'), findsOneWidget);

      // Directional icons use base LTR Icons (Flutter mirrors once in RTL).
      final prevIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('planner-prev-btn')),
          matching: find.byType(Icon),
        ),
      );
      final nextIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('planner-next-btn')),
          matching: find.byType(Icon),
        ),
      );
      expect(prevIcon.icon, Icons.chevron_left_rounded);
      expect(nextIcon.icon, Icons.chevron_right_rounded);

      // Saturday day card peeks above 900px fold.
      final satRect = tester.getRect(
        find.byKey(const Key('toggle-day-exception-0')),
      );
      expect(satRect.top, lessThan(900));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await hiveDb.close();
        await sqlDb.close();
        if (dir!.existsSync()) dir.deleteSync(recursive: true);
      });
    },
  );

  testWidgets(
    'StudyAnalyticsWidget aligns X-axis labels LTR in RTL, uses primary accent, and scopes consistency',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime.now();
      final sessions = [
        StudySession(
          id: 's1',
          subject: 'ریاضی',
          durationMinutes: 60,
          startedAt: DateTime(now.year, now.month, now.day, 10),
        ),
      ];
      final tasks = [
        Task(
          id: 't-today',
          title: 'Today done',
          description: '',
          category: 'عمومی',
          priority: 'medium',
          completed: true,
          dueAt: DateTime(now.year, now.month, now.day, 12),
          completedAt: DateTime(now.year, now.month, now.day, 12),
          createdAt: now,
        ),
        Task(
          id: 't-week',
          title: 'Week open',
          description: '',
          category: 'عمومی',
          priority: 'medium',
          completed: false,
          dueAt: now.subtract(const Duration(days: 3)),
          createdAt: now.subtract(const Duration(days: 4)),
        ),
      ];

      final db = AppDatabase(NativeDatabase.memory());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(null),
            languageProvider.overrideWith((ref) => false),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true, scene: AppScene.cosmic),
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: StudyAnalyticsWidget(sessions: sessions, tasks: tasks),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // In RTL, chronological bucket 0 (oldest) stays to the LEFT of bucket 6 (today).
      final label0 = tester.getCenter(
        find.byKey(const ValueKey('chart-axis-label-0')),
      );
      final label6 = tester.getCenter(
        find.byKey(const ValueKey('chart-axis-label-6')),
      );
      expect(label0.dx, lessThan(label6.dx));

      // Selected label (bucket 6) uses theme primary instead of error red.
      final selectedText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('chart-axis-label-6')),
          matching: find.byType(Text),
        ),
      );
      final primary = Theme.of(
        tester.element(find.byType(StudyAnalyticsWidget)),
      ).colorScheme.primary;
      expect(selectedText.style?.color, primary);

      // Weekly consistency sees 1/2 = 50٪.
      expect(find.text('۵۰٪'), findsOneWidget);

      // Switching to Daily narrows consistency to today's 1/1 = 100٪.
      await tester.tap(find.text('روزانه'));
      await tester.pumpAndSettle();
      expect(find.text('۱۰۰٪'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
    },
  );

  testWidgets(
    'StudyTimerController reads Hive break durations and JalaliCalendarPage displays Hive blocks',
    (tester) async {
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('rahyar_hive_links_'),
      );
      final hiveDb = await tester.runAsync(() async {
        Hive.init(dir!.path);
        return KonkoorDatabase.openAtPath(dir.path);
      });
      final repo = _RootZoneKonkoorRepo(hiveDb!);
      final sqlDb = AppDatabase(NativeDatabase.memory());
      final today = DailySchedule.normalizeDate(DateTime.now());
      final todayIso = DailySchedule.formatDateIso(today);

      await tester.runAsync(() async {
        await repo.saveNotificationSettings(
          const NotificationSettings(
            shortBreakMinutes: 7,
            longBreakMinutes: 20,
            sessionsBeforeLongBreak: 2,
          ),
        );
        await repo.upsertSchedule(
          DailySchedule(
            id: todayIso,
            date: today,
            blocks: [
              StudyBlock(
                id: 'hive-cal-1',
                subjectTitle: 'شیمی آلی هایو',
                startMinutes: 9 * 60,
                endMinutes: 10 * 60,
                columnId: kColumnTimeSlotId,
                colorHex: '#2DD4BF',
                iconKey: 'science',
              ),
            ],
            isHoliday: true,
            exceptionReason: 'استثنای تست هایو',
          ),
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(sqlDb),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
            konkoorRepositoryProvider.overrideWith((ref) async => repo),
            languageProvider.overrideWith((ref) => false),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true),
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: JalaliCalendarPage()),
            ),
          ),
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      await tester.pumpAndSettle();

      // JalaliCalendarPage displays Hive CE block and exception + fixed prev/next icons.
      expect(find.textContaining('شیمی آلی هایو'), findsOneWidget);
      expect(find.textContaining('استثنای تست هایو'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_left), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);

      // StudyTimerController picks up Hive shortBreakMinutes = 7 on fresh restore.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(JalaliCalendarPage)),
      );
      container.read(studyTimerProvider);
      for (var i = 0; i < 4; i++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      expect(container.read(studyTimerProvider).breakMinutes, 7);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await hiveDb.close();
        await sqlDb.close();
        if (dir!.existsSync()) dir.deleteSync(recursive: true);
      });
    },
  );

  test('AppColors.onColor and Light heroGradient maintain WCAG contrast across scenes and swatches', () {
    double ratio(Color a, Color b) {
      final l1 = a.computeLuminance();
      final l2 = b.computeLuminance();
      final hi = l1 > l2 ? l1 : l2;
      final lo = l1 > l2 ? l2 : l1;
      return (hi + 0.05) / (lo + 0.05);
    }

    for (final bg in const [
      Color(0xFFF87171), // dark-mode AppColors.red
      Color(0xFFBE123C), // light-mode AppColors.red
      Color(0xFFF97316),
      Color(0xFFEC4899),
      Color(0xFF3B82F6),
      Color(0xFFEF4444),
      Color(0xFF8B5CF6),
      Color(0xFFF59E0B),
      Color(0xFF84CC16),
      Color(0xFF6366F1),
      Color(0xFFE11D48),
      Color(0xFF2DD4BF),
    ]) {
      final fg = AppColors.onColor(bg);
      expect(
        ratio(fg, bg),
        greaterThanOrEqualTo(4.4),
        reason: 'Low contrast for ${fg.toARGB32().toRadixString(16)} on ${bg.toARGB32().toRadixString(16)}',
      );
    }
    expect(AppColors.onColor(const Color(0xFFF87171)), const Color(0xFF121018));
    expect(AppColors.onColor(const Color(0xFFBE123C)), Colors.white);

    for (final scene in AppScene.values) {
      final lightGrad = scene.heroGradient(false);
      for (final stop in lightGrad) {
        final opaque = Color.fromARGB(
          255,
          (stop.r * 255).round(),
          (stop.g * 255).round(),
          (stop.b * 255).round(),
        );
        expect(
          ratio(Colors.white, opaque),
          greaterThanOrEqualTo(4.5),
          reason: 'Light heroGradient contrast failed for ${scene.name}',
        );
      }
    }
    expect(AppScene.ocean.description, contains('نور\u00A0خورشید'));
  });

  testWidgets(
    'CurvedStudyChart centers single bucket, aligns multi-bucket centers, and shouldRepaint tracks changes',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true, scene: AppScene.cosmic),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SizedBox(
                width: 348,
                height: 220,
                child: buildStudyChartForTest(
                  buckets: const [
                    (
                      axisLabel: 'تک',
                      captionLabel: 'تک روز',
                      minutes: 45,
                      peerAvgMinutes: 30,
                    ),
                  ],
                  selectedIndex: 0,
                  lineColor: const Color(0xFF2DD4BF),
                  peerColor: const Color(0xFF60A5FA),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Single bucket center matches leftPad (36) + chartW (348 - 48 = 300) / 2 = 186.
      final singleCenter = tester.getCenter(
        find.byKey(const ValueKey('chart-axis-label-0')),
      );
      expect(singleCenter.dx, closeTo(186.0, 0.5));

      // Repaint predicate returns false for identical state and true on mutations.
      final base = [
        (axisLabel: 'ش', minutes: 30, peerAvgMinutes: 20),
        (axisLabel: 'ی', minutes: 60, peerAvgMinutes: 25),
      ];
      expect(
        studyChartShouldRepaintForTest(oldBuckets: base, newBuckets: base),
        isFalse,
      );
      expect(
        studyChartShouldRepaintForTest(
          oldBuckets: base,
          newBuckets: base,
          newSelectedIndex: 1,
        ),
        isTrue,
      );
      expect(
        studyChartShouldRepaintForTest(
          oldBuckets: base,
          newBuckets: [
            (axisLabel: 'ش', minutes: 45, peerAvgMinutes: 20),
            (axisLabel: 'ی', minutes: 60, peerAvgMinutes: 25),
          ],
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'JalaliCalendarPage preserves recurring Hive blocks on exception toggle and localizes in English',
    (tester) async {
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('rahyar_cal_recur_'),
      );
      final hiveDb = await tester.runAsync(() async {
        Hive.init(dir!.path);
        return KonkoorDatabase.openAtPath(dir.path);
      });
      final repo = _RootZoneKonkoorRepo(hiveDb!);
      final sqlDb = AppDatabase(NativeDatabase.memory());
      try {
        final today = DailySchedule.normalizeDate(DateTime.now());
        final lastWeek = DateTime(today.year, today.month, today.day - 7);
        final lastWeekIso = DailySchedule.formatDateIso(lastWeek);
        final todayIso = DailySchedule.formatDateIso(today);

        await tester.runAsync(() async {
          await repo.upsertSchedule(
            DailySchedule(
              id: lastWeekIso,
              date: lastWeek,
              repeatWeekly: true,
              blocks: [
                StudyBlock(
                  id: 'recur-phys',
                  subjectTitle: 'فیزیک تکراری',
                  startMinutes: 8 * 60,
                  endMinutes: 9 * 60,
                  columnId: kColumnTimeSlotId,
                  colorHex: '#2DD4BF',
                  iconKey: 'physics',
                ),
              ],
            ),
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(sqlDb),
              konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
              konkoorRepositoryProvider.overrideWith((ref) async => repo),
              languageProvider.overrideWith((ref) => true),
            ],
            child: MaterialApp(
              theme: buildAppTheme(dark: true),
              locale: const Locale('en'),
              supportedLocales: const [Locale('fa'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const Scaffold(body: JalaliCalendarPage()),
            ),
          ),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();

        // English weekdays and inherited recurring block are visible.
        expect(find.text('Sa'), findsOneWidget);
        await tester.ensureVisible(find.text('فیزیک تکراری'));
        expect(find.text('فیزیک تکراری'), findsOneWidget);

        // Toggle + Exception on today (no persisted doc yet) -> block preserved and marked Exception.
        await tester.ensureVisible(find.text('+ Exception'));
        await tester.tap(find.text('+ Exception'));
        for (var i = 0; i < 4; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();

        final persisted = await tester.runAsync(
          () async => repo.getSchedule(todayIso),
        );
        expect(persisted, isNotNull);
        expect(persisted!.isHoliday, isTrue);
        expect(persisted.repeatWeekly, isFalse);
        expect(persisted.blocks, isNotEmpty);
        expect(find.textContaining('فیزیک تکراری (Exception)'), findsOneWidget);

        // Remove exception -> block stays visible without Exception label.
        await tester.ensureVisible(find.text('Remove exception'));
        await tester.tap(find.text('Remove exception'));
        for (var i = 0;
            i < 40 && find.text('فیزیک تکراری').evaluate().isEmpty;
            i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();
        expect(find.text('فیزیک تکراری'), findsOneWidget);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await hiveDb.close();
          await sqlDb.close();
          if (dir!.existsSync()) dir.deleteSync(recursive: true);
        });
      }
    },
  );

  testWidgets(
    'StudyTimerController honors >60m Hive breaks and rolls over cleanly on long-break cycle',
    (tester) async {
      final dir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('rahyar_timer_hive_'),
      );
      final hiveDb = await tester.runAsync(() async {
        Hive.init(dir!.path);
        return KonkoorDatabase.openAtPath(dir.path);
      });
      final repo = _RootZoneKonkoorRepo(hiveDb!);
      final sqlDb = AppDatabase(NativeDatabase.memory());
      ProviderContainer? container;
      ProviderContainer? rolloverContainer;
      try {
        await tester.runAsync(() async {
          await repo.saveNotificationSettings(
            const NotificationSettings(
              shortBreakMinutes: 75,
              longBreakMinutes: 240,
              sessionsBeforeLongBreak: 2,
            ),
          );
        });

        container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(sqlDb),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
            konkoorRepositoryProvider.overrideWith((ref) async => repo),
            languageProvider.overrideWith((ref) => true),
          ],
        );

        // Wait for Hive provider + initial restore.
        await tester.runAsync(
          () => container!.read(konkoorRepositoryProvider.future),
        );
        container.read(studyTimerProvider);
        for (var i = 0; i < 6; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        expect(container.read(studyTimerProvider).breakMinutes, 75);

        // Dynamic update on idle fresh timer syncs into breakMinutes without clamp at 60.
        await tester.runAsync(
          () => repo.saveNotificationSettings(
            const NotificationSettings(
              shortBreakMinutes: 90,
              longBreakMinutes: 240,
              sessionsBeforeLongBreak: 2,
            ),
          ),
        );
        for (var i = 0; i < 6; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        expect(container.read(studyTimerProvider).breakMinutes, 90);
        container.dispose();
        container = null;

        // Verify long-break rollover (cycle 1 -> cycle 2 with sessionsBeforeLongBreak = 2)
        // completes cleanly with full longBreakMinutes = 240 (not clamped to 180 or 60).
        rolloverContainer = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(sqlDb),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
            konkoorRepositoryProvider.overrideWith((ref) async => repo),
            languageProvider.overrideWith((ref) => true),
          ],
        );
        await tester.runAsync(() async {
          await sqlDb.savePreference(
            'activeStudyTimer',
            '{"mode":"pomodoro","elapsed":0,"since":"${DateTime.now().subtract(const Duration(minutes: 5)).toIso8601String()}","work":1,"break":90,"breakPhase":false,"subject":"Math","id":"rollover-s1","alertId":"","cycles":1,"focusMode":false}',
          );
          await rolloverContainer!.read(konkoorRepositoryProvider.future);
        });
        rolloverContainer.read(studyTimerProvider);
        for (var i = 0; i < 8; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
        }
        final rolled = rolloverContainer.read(studyTimerProvider);
        expect(rolled.breakPhase, isTrue);
        expect(rolled.cycles, 2);
        expect(rolled.breakMinutes, 240);
      } finally {
        container?.dispose();
        rolloverContainer?.dispose();
        await tester.runAsync(() async {
          await hiveDb.close();
          await sqlDb.close();
          if (dir!.existsSync()) dir.deleteSync(recursive: true);
        });
      }
    },
  );

  testWidgets(
    'DashboardPage fixes middle gap and StudyRoomsPage/PlaceRemindersPage localize in English',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => db.savePreference('profile.grade', '12'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(null),
            languageProvider.overrideWith((ref) => true),
          ],
          child: const RahyarApp(),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));

      // Portrait 390x844: TasksPage FAB does not overlap search bar and clears bottom nav.
      final navRect = tester.getRect(find.byType(AppNavigation));
      final addTaskRect = tester.getRect(find.byKey(const Key('add-task')));
      final searchRect = tester.getRect(find.byKey(const Key('task-search')));
      expect(addTaskRect.bottom, lessThanOrEqualTo(navRect.top));
      expect(addTaskRect.overlaps(searchRect), isFalse);

      // Portrait 390x844: StudyTimerPage primary Start button clears bottom nav.
      await tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.byTooltip('Focus'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      final startRect = tester.getRect(find.byKey(const Key('timer-toggle')));
      final navRectFocus = tester.getRect(find.byType(AppNavigation));
      expect(startRect.bottom, lessThanOrEqualTo(navRectFocus.top));

      // DashboardPage: Peak study hour sits immediately after StudyAnalyticsWidget (not 84px away).
      await tester.tap(
        find.descendant(
          of: find.byType(AppNavigation),
          matching: find.byTooltip('More'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text('Statistics dashboard').first);
      await tester.tap(find.text('Statistics dashboard').first);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      final chartRect = tester.getRect(find.byType(StudyAnalyticsWidget));
      final peakRect = tester.getRect(find.text('Peak study hour'));
      expect(peakRect.top - chartRect.bottom, lessThan(40));

      // StudyRoomsPage localizes English labels.
      await tester.tap(find.byType(BackButtonIcon));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text('Study rooms').first);
      await tester.tap(find.text('Study rooms').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('New room'), findsOneWidget);
      expect(find.text('Create your first room'), findsOneWidget);

      // PlaceRemindersPage localizes foreground-only note and CTA.
      await tester.tap(find.byType(BackButtonIcon));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.ensureVisible(find.text('Place reminders').first);
      await tester.tap(find.text('Place reminders').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Add current location'), findsOneWidget);
      expect(
        find.textContaining('background monitoring is not enabled'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
    },
  );

  testWidgets(
    'Emulator regression fixes: English Jalali caption, Rahyarak EN name, Quests contrast/LTR XP, compact landscape calendar, and rightmost chart label alignment',
    (tester) async {
      // 1. formatJalali(english: true) produces ASCII Latin date (no Persian digits/bidi scramble).
      final dec29 = DateTime(2026, 12, 29);
      expect(formatJalali(dec29, english: true), '8 Dey 1405');
      expect(formatJalali(dec29, english: false), '۸ دی ۱۴۰۵');

      // 2. PetCompanion default name localizes to English while preserving custom names.
      const defaultPet = PetCompanion();
      expect(defaultPet.displayName(english: true), 'Rahyarak');
      expect(defaultPet.displayName(english: false), 'راهیارک');
      const customPet = PetCompanion(name: 'ستاره');
      expect(customPet.displayName(english: true), 'ستاره');

      // 3. Rightmost chart axis label stays centered directly under its pointX (no 24px drift).
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(scene: AppScene.cosmic, dark: true),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                height: 200,
                child: buildStudyChartForTest(
                  buckets: const [
                    (axisLabel: 'We', captionLabel: 'We', minutes: 10, peerAvgMinutes: 20),
                    (axisLabel: 'Th', captionLabel: 'Th', minutes: 20, peerAvgMinutes: 20),
                    (axisLabel: 'Fr', captionLabel: 'Fr', minutes: 30, peerAvgMinutes: 20),
                    (axisLabel: 'Sa', captionLabel: 'Sa', minutes: 40, peerAvgMinutes: 20),
                    (axisLabel: 'Su', captionLabel: 'Su', minutes: 50, peerAvgMinutes: 20),
                    (axisLabel: 'Mo', captionLabel: 'Mo', minutes: 60, peerAvgMinutes: 20),
                    (axisLabel: 'Tu', captionLabel: 'Tu', minutes: 70, peerAvgMinutes: 20),
                  ],
                  selectedIndex: 6,
                  lineColor: const Color(0xFF60A5FA),
                  peerColor: const Color(0xFFF59E0B),
                  english: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final chartBox = tester.getRect(find.byType(SizedBox).first);
      final lastLabelCenter = tester.getCenter(
        find.byKey(const ValueKey('chart-axis-label-6')),
      );
      // chartRight = 12.0 => pointX = chartBox.left + 400 - 12 = chartBox.right - 12.
      expect(lastLabelCenter.dx, closeTo(chartBox.right - 12.0, 0.5));

      // 4. QuestsAndHabitsPage opaque button/hero + LTR XP badges & JalaliCalendarPage compact landscape rows.
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = AppDatabase(NativeDatabase.memory());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            languageProvider.overrideWith((ref) => false),
            appSceneProvider.overrideWith((ref) => AppScene.cosmic),
            darkModeProvider.overrideWith((ref) => true),
          ],
          child: MaterialApp(
            locale: const Locale('fa'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('fa'), Locale('en')],
            theme: buildAppTheme(scene: AppScene.cosmic, dark: true),
            home: const Scaffold(body: QuestsAndHabitsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final addQuestBtn = tester.widget<OutlinedButton>(
        find.byKey(const Key('add-custom-quest')),
      );
      final bg = addQuestBtn.style?.backgroundColor?.resolve(<WidgetState>{});
      expect(bg, isNotNull);
      expect(bg!.a, greaterThan(0.8));
      final xpDir = tester.widget<Directionality>(
        find.ancestor(
          of: find.text('+۴۵ XP'),
          matching: find.byType(Directionality),
        ).first,
      );
      expect(xpDir.textDirection, TextDirection.ltr);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('calendar-en-scope'),
          overrides: [
            databaseProvider.overrideWithValue(db),
            languageProvider.overrideWith((ref) => true),
            appSceneProvider.overrideWith((ref) => AppScene.anime),
            darkModeProvider.overrideWith((ref) => true),
          ],
          child: MaterialApp(
            theme: buildAppTheme(scene: AppScene.anime, dark: true),
            home: const Scaffold(body: JalaliCalendarPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final day1Rect = tester.getRect(find.text('1').first);
      final day8Rect = tester.getRect(find.text('8').first);
      // Compact 46px row height (was 216px square in 1600x900 landscape).
      expect((day8Rect.top - day1Rect.top).abs(), lessThan(60.0));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(db.close);
    },
  );
}
