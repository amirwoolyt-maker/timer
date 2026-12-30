// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/core/theme/app_scenes.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/data/konkoor_db/konkoor_db.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/cloud_sync_service.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/planner/planner_assets.dart';
import 'package:rahyar/features/planner/weekly_map_page.dart';

Future<void> _pumpAsync(WidgetTester tester, [int cycles = 4]) async {
  for (var i = 0; i < cycles; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
  }
  await tester.pumpAndSettle();
}

/// Runs repository Future writes in `Zone.root` so `hive_ce`'s VM
/// `ReadWriteSync` lock completers are not trapped inside `testWidgets`'s
/// `FakeAsync` microtask queue.
class _RootZoneKonkoorRepository extends KonkoorPlannerRepository {
  _RootZoneKonkoorRepository(super.database);

  Future<T> _io<T>(Future<T> Function() action) => Zone.root.run(action);

  @override
  Future<DailySchedule> upsertSchedule(DailySchedule schedule) =>
      _io(() => super.upsertSchedule(schedule));

  @override
  Future<void> deleteSchedule(String dateIso) =>
      _io(() => super.deleteSchedule(dateIso));

  @override
  Future<DailySchedule> upsertBlock(String dateIso, StudyBlock block) =>
      _io(() => super.upsertBlock(dateIso, block));

  @override
  Future<DailySchedule?> toggleBlockCompletion(
    String dateIso,
    String blockId,
  ) => _io(() => super.toggleBlockCompletion(dateIso, blockId));

  @override
  Future<DailySchedule?> deleteBlock(String dateIso, String blockId) =>
      _io(() => super.deleteBlock(dateIso, blockId));

  @override
  Future<DailySchedule> upsertColumn(String dateIso, ScheduleColumn column) =>
      _io(() => super.upsertColumn(dateIso, column));

  @override
  Future<DailySchedule?> removeColumn(
    String dateIso,
    String columnId, {
    bool removeBlocks = false,
  }) => _io(
    () => super.removeColumn(dateIso, columnId, removeBlocks: removeBlocks),
  );

  @override
  Future<List<TimeSlotRange>> saveTimeIntervals(
    Iterable<TimeSlotRange> intervals,
  ) => _io(() => super.saveTimeIntervals(intervals));

  @override
  Future<List<TimeSlotRange>> addTimeInterval(TimeSlotRange interval) =>
      _io(() => super.addTimeInterval(interval));

  @override
  Future<List<TimeSlotRange>> removeTimeInterval(String intervalId) =>
      _io(() => super.removeTimeInterval(intervalId));

  @override
  Future<void> resetTimeIntervals() => _io(super.resetTimeIntervals);

  @override
  Future<List<ScheduleColumn>> saveDefaultColumns(
    Iterable<ScheduleColumn> columns,
  ) => _io(() => super.saveDefaultColumns(columns));

  @override
  Future<void> resetDefaultColumns() => _io(super.resetDefaultColumns);

  @override
  Future<void> setBlockException(
    String dateIso,
    String blockId, {
    String? reason,
  }) => _io(() => super.setBlockException(dateIso, blockId, reason: reason));

  @override
  Future<void> removeBlockExceptionsForBlock(String blockId) =>
      _io(() => super.removeBlockExceptionsForBlock(blockId));

  @override
  Future<void> markLegacyDriftMigrated() => _io(super.markLegacyDriftMigrated);

  @override
  Future<NotificationSettings> saveNotificationSettings(
    NotificationSettings settings,
  ) => _io(() => super.saveNotificationSettings(settings));

  @override
  Future<NotificationSettings> toggleNotificationFlag(
    NotificationToggle toggle, [
    bool? value,
  ]) => _io(() => super.toggleNotificationFlag(toggle, value));
}

Future<void> _scrollTop(WidgetTester tester) async {
  final scrollable = tester.state<ScrollableState>(
    find.byType(Scrollable).first,
  );
  scrollable.position.jumpTo(0);
  await tester.pumpAndSettle();
}

Future<({AppDatabase driftDb, KonkoorDatabase hiveDb, Directory tempDir})>
_openTestDatabases(WidgetTester tester) async {
  final tempDir = await tester.runAsync(
    () => Directory.systemTemp.createTemp('rahyar_weekly_map_test_'),
  );
  final hiveDb = await tester.runAsync(
    () => KonkoorDatabase.openAtPath(tempDir!.path),
  );
  final driftDb = AppDatabase(NativeDatabase.memory());

  addTearDown(() async {
    await tester.runAsync(() async {
      await driftDb.close();
      if (hiveDb!.isOpen) {
        await hiveDb.close();
      }
      await Hive.close();
      if (tempDir!.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });
  });

  return (driftDb: driftDb, hiveDb: hiveDb!, tempDir: tempDir!);
}

Widget _buildApp({
  required AppDatabase driftDb,
  required KonkoorDatabase hiveDb,
  bool english = false,
  bool dark = true,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(driftDb),
      konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
      konkoorRepositoryProvider.overrideWith(
        (ref) async => _RootZoneKonkoorRepository(hiveDb),
      ),
      onlineBackendProvider.overrideWithValue(null),
      languageProvider.overrideWith((ref) => english),
      darkModeProvider.overrideWith((ref) => dark),
    ],
    child: MaterialApp(
      theme: buildAppTheme(dark: dark),
      locale: Locale(english ? 'en' : 'fa'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: Directionality(
          textDirection: english ? TextDirection.ltr : TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const Scaffold(body: WeeklyMapPage()),
    ),
  );
}

void _setViewport(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<List<Map<String, dynamic>>> _driftRecords(
  WidgetTester tester,
  AppDatabase db,
  String key,
) async {
  final row = await tester.runAsync(
    () => (db.select(
      db.appPreferences,
    )..where((item) => item.key.equals(key))).getSingleOrNull(),
  );
  if (row == null || row.value.trim().isEmpty) return const [];
  return (jsonDecode(row.value) as List)
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();
}

void main() {
  group('TimeSlotRange & planner assets helpers', () {
    test('TimeSlotRange parses ASCII, Persian, Arabic digits and rejects bad input', () {
      expect(TimeSlotRange.defaults.length, kDefaultTimeBlocks.length);
      expect(
        TimeSlotRange.tryParseStrings('06:30', '08:00'),
        const TimeSlotRange(startMinutes: 390, endMinutes: 480),
      );
      expect(
        TimeSlotRange.tryParseStrings('۰۶:۰۰', '۰۸:۳۰'),
        const TimeSlotRange(startMinutes: 360, endMinutes: 510),
      );
      expect(
        TimeSlotRange.tryParseStrings('٢٢:٠٠', '٢٤:٠٠'),
        const TimeSlotRange(startMinutes: 1320, endMinutes: 1440),
      );
      expect(TimeSlotRange.tryParseStrings('12:00', '12:00'), isNull);
      expect(TimeSlotRange.tryParseStrings('15:00', '10:00'), isNull);
      expect(TimeSlotRange.tryParseStrings('25:00', '26:00'), isNull);
      expect(TimeSlotRange.tryParseStrings('08:60', '10:00'), isNull);
      expect(TimeSlotRange.tryParseStrings('bad', '10:00'), isNull);
    });

    test('TimeSlotRange normalizeList deduplicates, drops invalid, and sorts', () {
      final result = TimeSlotRange.normalizeList(const [
        TimeSlotRange(startMinutes: 1200, endMinutes: 1320),
        TimeSlotRange(startMinutes: 360, endMinutes: 480),
        TimeSlotRange(startMinutes: 360, endMinutes: 480),
        TimeSlotRange(startMinutes: 600, endMinutes: 600),
        TimeSlotRange(startMinutes: -1, endMinutes: 100),
      ]);
      expect(result, const [
        TimeSlotRange(startMinutes: 360, endMinutes: 480),
        TimeSlotRange(startMinutes: 1200, endMinutes: 1320),
      ]);
    });

    test('TimeSlotRange containsBlock handles adjacency and overlaps', () {
      const range = TimeSlotRange(startMinutes: 480, endMinutes: 600);
      final exact = StudyBlock(
        id: 'b1',
        subjectTitle: 'Math',
        startMinutes: 480,
        endMinutes: 600,
      );
      final overlap = StudyBlock(
        id: 'b2',
        subjectTitle: 'Phys',
        startMinutes: 540,
        endMinutes: 660,
      );
      final adjacent = StudyBlock(
        id: 'b3',
        subjectTitle: 'Chem',
        startMinutes: 600,
        endMinutes: 720,
      );
      expect(range.containsBlock(exact), isTrue);
      expect(range.containsBlock(overlap), isTrue);
      expect(range.containsBlock(adjacent), isFalse);
    });

    test('planner assets map every default column to a distinct existing asset', () {
      final paths = DailySchedule.defaultKonkoorColumns
          .map((col) => sceneForColumn(col).assetPath(true))
          .toSet();
      expect(paths.length, 4);
      for (final path in paths) {
        expect(File(path).existsSync(), isTrue, reason: 'Missing asset: $path');
      }
      expect(
        displayColumnTitle(
          DailySchedule.defaultKonkoorColumns.first,
          english: true,
        ),
        'Time slots',
      );
      expect(
        displayColumnTitle(
          DailySchedule.defaultKonkoorColumns.first.copyWith(title: 'دلخواه'),
          english: true,
        ),
        'دلخواه',
      );
    });
  });

  group('KonkoorDatabase plannerMetaBox & repository meta APIs', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('rahyar_meta_test_');
    });

    tearDown(() async {
      await Hive.close();
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('persists intervals (including empty), default columns, block exceptions, export/import, and clearAll', () async {
      final db = await KonkoorDatabase.openAtPath(tempDir.path);
      final repo = KonkoorPlannerRepository(db);

      expect(repo.getCustomTimeIntervals(), isNull);
      expect(repo.getEffectiveTimeIntervals(), TimeSlotRange.defaults);

      final customIntervals = await repo.addTimeInterval(
        const TimeSlotRange(startMinutes: 360, endMinutes: 480),
      );
      expect(customIntervals.first.id, '06:00-08:00');
      await repo.removeTimeInterval('20:00-22:00');
      expect(
        repo.getEffectiveTimeIntervals().any((i) => i.id == '20:00-22:00'),
        isFalse,
      );

      final customCols = <ScheduleColumn>[
        ...DailySchedule.defaultKonkoorColumns,
        const ScheduleColumn(
          id: 'night_review',
          title: 'مرور شبانه',
          type: ScheduleColumnType.custom,
          order: 4,
          colorHex: '#EC4899',
        ),
      ];
      await repo.saveDefaultColumns(customCols);
      await repo.setBlockException('2026-12-28', 'b1', reason: 'کلاس لغو شد');
      await repo.markLegacyDriftMigrated();

      final exported = jsonDecode(jsonEncode(repo.exportJson()))
          as Map<String, dynamic>;
      expect(exported.containsKey('timeIntervals'), isTrue);
      expect(exported.containsKey('defaultColumns'), isTrue);
      expect(exported.containsKey('blockExceptions'), isTrue);

      await db.close();

      // Reopen and verify persistence.
      final reopened = await KonkoorDatabase.openAtPath(tempDir.path);
      final repo2 = KonkoorPlannerRepository(reopened);
      expect(repo2.isLegacyDriftMigrated, isTrue);
      expect(
        repo2.getEffectiveTimeIntervals().first.id,
        '06:00-08:00',
      );
      expect(
        repo2.getEffectiveDefaultColumns().any((c) => c.id == 'night_review'),
        isTrue,
      );
      expect(
        repo2.getBlockExceptions()['2026-12-28']?['b1'],
        'کلاس لغو شد',
      );

      // Explicit empty interval list stays empty (does not revert to defaults).
      await repo2.saveTimeIntervals(const []);
      expect(repo2.getCustomTimeIntervals(), isEmpty);
      expect(repo2.getEffectiveTimeIntervals(), isEmpty);

      // clearAll wipes meta box as well.
      await reopened.clearAll();
      expect(repo2.getCustomTimeIntervals(), isNull);
      expect(repo2.getDefaultColumns(), isNull);
      expect(repo2.getBlockExceptions(), isEmpty);
      expect(repo2.isLegacyDriftMigrated, isFalse);

      // Import restores meta cleanly.
      await repo2.importJson(exported, replaceExisting: true);
      expect(repo2.getEffectiveTimeIntervals().first.id, '06:00-08:00');
      expect(
        repo2.getEffectiveDefaultColumns().any((c) => c.id == 'night_review'),
        isTrue,
      );
      expect(
        repo2.getBlockExceptions()['2026-12-28']?['b1'],
        'کلاس لغو شد',
      );

      await repo2.removeBlockExceptionsForBlock('b1');
      expect(repo2.getBlockExceptions(), isEmpty);
      await reopened.close();
    });

    test('partial open failure on plannerMetaBox rolls back earlier boxes', () async {
      final wrong = await Hive.openBox<int>(
        KonkoorDatabase.plannerMetaBoxName,
        path: tempDir.path,
      );
      await expectLater(
        () => KonkoorDatabase.openAtPath(tempDir.path),
        throwsA(isA<HiveError>()),
      );
      expect(Hive.isBoxOpen(KonkoorDatabase.dailySchedulesBoxName), isFalse);
      expect(
        Hive.isBoxOpen(KonkoorDatabase.notificationSettingsBoxName),
        isFalse,
      );
      await wrong.close();
    });
  });

  group('WeeklyMapPage & KonkoorScheduleTable widget tests', () {
    testWidgets('renders Flow/AI artworks, switches Weekly/Daily views, and navigates days', (
      tester,
    ) async {
      _setViewport(tester, const Size(430, 932));
      final dbs = await _openTestDatabases(tester);
      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      // Hero + section Flow/AI .webp images are rendered (Image.asset uses ResizeImage when cacheWidth is set).
      final assetImages = tester
          .widgetList<Image>(find.byType(Image))
          .map((img) => img.image is ResizeImage
              ? (img.image as ResizeImage).imageProvider
              : img.image)
          .whereType<AssetImage>()
          .map((a) => a.assetName)
          .toList();
      expect(
        assetImages.any((p) => p.startsWith('assets/themes/') && p.endsWith('.webp')),
        isTrue,
      );
      expect(assetImages.toSet().length, greaterThanOrEqualTo(4));

      // All 7 days visible in Weekly view.
      for (final name in kWeeklyDayNamesFa) {
        expect(find.text(name), findsWidgets);
      }

      // Switch to Daily matrix view.
      await tester.tap(find.byKey(const Key('view-mode-daily')));
      await _pumpAsync(tester);
      expect(find.byKey(const Key('konkoor-matrix-scroll')), findsOneWidget);
      expect(find.byKey(const Key('daily-summary-card')), findsOneWidget);

      // Navigate next day -> Today button appears -> return to Today.
      await tester.tap(find.byKey(const Key('planner-next-btn')));
      await _pumpAsync(tester);
      expect(find.byKey(const Key('planner-today-btn')), findsOneWidget);
      await tester.tap(find.byKey(const Key('planner-today-btn')));
      await _pumpAsync(tester);

      // Tap Friday in the Jalali day strip.
      final friChip = find.byKey(const Key('day-strip-6'));
      await tester.ensureVisible(friChip);
      await tester.tap(friChip);
      await _pumpAsync(tester);
      expect(find.textContaining('جمعه'), findsWidgets);

      // Switch back to Weekly view, tap Tuesday header -> opens Daily view.
      await tester.ensureVisible(find.byKey(const Key('weekly-map-hero')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('view-mode-weekly')));
      await _pumpAsync(tester);
      final tueHeader = find.byKey(const Key('open-day-3'));
      await tester.ensureVisible(tueHeader);
      await tester.pumpAndSettle();
      await tester.tap(tueHeader);
      await _pumpAsync(tester);
      expect(find.byKey(const Key('konkoor-matrix-scroll')), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('adds, edits, reorders, hides/restores, and removes dynamic columns in Hive', (
      tester,
    ) async {
      _setViewport(tester, const Size(500, 1100));
      final dbs = await _openTestDatabases(tester);
      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      final repo = KonkoorPlannerRepository(dbs.hiveDb);

      // Add a dynamic column.
      await tester.tap(find.byKey(const Key('add-schedule-column')));
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('column-title-field')),
        'مرور شبانه',
      );
      await tester.tap(find.byKey(const Key('column-save-btn')));
      await _pumpAsync(tester);

      final addedCol = repo
          .getEffectiveDefaultColumns()
          .firstWhere((c) => c.title == 'مرور شبانه');
      expect(find.byKey(Key('legend-col-${addedCol.id}')), findsOneWidget);

      // Hide the column via popup menu.
      await tester.ensureVisible(find.byKey(Key('col-menu-${addedCol.id}')));
      await tester.tap(find.byKey(Key('col-menu-${addedCol.id}')));
      await _pumpAsync(tester);
      await tester.tap(find.text('مخفی کردن'));
      await _pumpAsync(tester);
      expect(find.byKey(Key('legend-col-${addedCol.id}')), findsNothing);
      expect(
        find.byKey(const Key('restore-hidden-columns-menu')),
        findsOneWidget,
      );

      // Restore the hidden column.
      await tester.tap(find.byKey(const Key('restore-hidden-columns-menu')));
      await _pumpAsync(tester);
      await tester.tap(find.text('مرور شبانه').last);
      await _pumpAsync(tester);
      expect(find.byKey(Key('legend-col-${addedCol.id}')), findsOneWidget);

      // Add a study block inside the custom column (today).
      final todayIdx = jalaliDayIndex(DateTime.now());
      final todayIso = DailySchedule.formatDateIso(DateTime.now());
      final cellAdd = find.byKey(Key('add-cell-$todayIdx-${addedCol.id}'));
      await tester.ensureVisible(cellAdd);
      await tester.tap(cellAdd);
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('weekly-slot-title')),
        'خلاصه زیست',
      );
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);
      expect(
        repo.getSchedule(todayIso)?.blocks.any(
          (b) => b.subjectTitle == 'خلاصه زیست' && b.columnId == addedCol.id,
        ),
        isTrue,
      );

      // Edit column title.
      await _scrollTop(tester);
      await tester.ensureVisible(find.byKey(Key('col-menu-${addedCol.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('col-menu-${addedCol.id}')));
      await _pumpAsync(tester);
      await tester.tap(find.text('ویرایش ستون'));
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('column-title-field')),
        'مرور جمع‌بندی',
      );
      await tester.tap(find.byKey(const Key('column-save-btn')));
      await _pumpAsync(tester);
      expect(
        repo
            .getEffectiveDefaultColumns()
            .firstWhere((c) => c.id == addedCol.id)
            .title,
        'مرور جمع‌بندی',
      );

      // Reorder column earlier.
      final beforeOrder = repo
          .getEffectiveDefaultColumns()
          .firstWhere((c) => c.id == addedCol.id)
          .order;
      await _scrollTop(tester);
      await tester.ensureVisible(find.byKey(Key('col-menu-${addedCol.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('col-menu-${addedCol.id}')));
      await _pumpAsync(tester);
      await tester.tap(find.text('انتقال به قبل'));
      await _pumpAsync(tester);
      final afterOrder = repo
          .getEffectiveDefaultColumns()
          .firstWhere((c) => c.id == addedCol.id)
          .order;
      expect(afterOrder, lessThan(beforeOrder));

      // Remove column with block -> confirm deleting both column and block.
      await _scrollTop(tester);
      await tester.ensureVisible(find.byKey(Key('col-menu-${addedCol.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('col-menu-${addedCol.id}')));
      await _pumpAsync(tester);
      await tester.tap(find.text('حذف ستون'));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('remove-column-confirm')));
      await _pumpAsync(tester);

      expect(
        repo.getEffectiveDefaultColumns().any((c) => c.id == addedCol.id),
        isFalse,
      );
      expect(
        repo.getSchedule(todayIso)?.blocks.any(
          (b) => b.subjectTitle == 'خلاصه زیست',
        ),
        isFalse,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('adds/validates/removes hourly intervals, guards full-day blocks, and resets defaults', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final todayIso = DailySchedule.formatDateIso(DateTime.now());

      // Seed one timed block (08:00-10:00) and one full-day exam block (00:00-24:00).
      await tester.runAsync(() async {
        await repo.upsertSchedule(
          DailySchedule(
            id: todayIso,
            date: DateTime.now(),
            blocks: [
              StudyBlock(
                id: 'timed-1',
                subjectTitle: 'فیزیک دهم',
                startMinutes: 8 * 60,
                endMinutes: 10 * 60,
                columnId: kColumnTimeSlotId,
              ),
              StudyBlock(
                id: 'exam-1',
                subjectTitle: 'آزمون جامع',
                startMinutes: 0,
                endMinutes: 1440,
                columnId: kColumnExamId,
              ),
            ],
          ),
        );
      });

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      // Add custom interval using Persian digits (۰۶:۰۰ - ۰۸:۰۰).
      await tester.tap(find.byKey(const Key('add-time-interval')));
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('interval-start-field')),
        '۰۶:۰۰',
      );
      await tester.enterText(
        find.byKey(const Key('interval-end-field')),
        '۰۸:۰۰',
      );
      await tester.tap(find.byKey(const Key('interval-save-btn')));
      await _pumpAsync(tester);
      expect(find.byKey(const Key('interval-chip-06:00-08:00')), findsOneWidget);
      expect(
        repo.getEffectiveTimeIntervals().any((r) => r.id == '06:00-08:00'),
        isTrue,
      );

      // Reject duplicate interval.
      await tester.tap(find.byKey(const Key('add-time-interval')));
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('interval-start-field')),
        '06:00',
      );
      await tester.enterText(
        find.byKey(const Key('interval-end-field')),
        '08:00',
      );
      await tester.tap(find.byKey(const Key('interval-save-btn')));
      await _pumpAsync(tester);
      expect(find.textContaining('از قبل'), findsOneWidget);
      await tester.tap(find.text('لغو'));
      await _pumpAsync(tester);

      // Removing 10:00-12:00 does NOT prompt for full-day exam block.
      final rm10 = find.byKey(const Key('remove-interval-10:00-12:00'));
      await tester.ensureVisible(rm10);
      await tester.tap(rm10);
      await _pumpAsync(tester);
      expect(find.byKey(const Key('remove-interval-confirm')), findsNothing);
      expect(
        repo.getSchedule(todayIso)?.blocks.any((b) => b.id == 'exam-1'),
        isTrue,
      );

      // Removing 08:00-10:00 warns because timed-1 lives inside it.
      final rm08 = find.byKey(const Key('remove-interval-08:00-10:00'));
      await tester.ensureVisible(rm08);
      await tester.tap(rm08);
      await _pumpAsync(tester);
      expect(find.byKey(const Key('remove-interval-confirm')), findsOneWidget);
      await tester.tap(find.byKey(const Key('remove-interval-confirm')));
      await _pumpAsync(tester);
      expect(
        repo.getEffectiveTimeIntervals().any((r) => r.id == '08:00-10:00'),
        isFalse,
      );
      expect(
        repo.getSchedule(todayIso)?.blocks.any((b) => b.id == 'timed-1'),
        isFalse,
      );

      // Reset defaults restores all 7 default rows.
      await _scrollTop(tester);
      await tester.ensureVisible(find.byKey(const Key('reset-intervals-btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('reset-intervals-btn')));
      await _pumpAsync(tester);
      expect(repo.getCustomTimeIntervals(), isNull);
      expect(repo.getEffectiveTimeIntervals().length, 7);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('persists study blocks, tags, completion, recurring next week, exceptions, and clears cleanly on clearAll', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final today = DailySchedule.normalizeDate(DateTime.now());
      final todayIso = DailySchedule.formatDateIso(today);

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      // Create recurring study block with tags.
      await tester.tap(find.byKey(const Key('add-weekly-slot')));
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('weekly-slot-title')),
        'شیمی آلی',
      );
      await tester.enterText(
        find.byKey(const Key('weekly-slot-tags')),
        'تست، مرور',
      );
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);

      final savedBlock = repo.getSchedule(todayIso)!.blocks.single;
      expect(savedBlock.subjectTitle, 'شیمی آلی');
      expect(savedBlock.customTags, ['تست', 'مرور']);
      expect(savedBlock.isCompleted, isFalse);

      // Mirrored to Drift weekly.slots.
      final driftSlots = await _driftRecords(tester, dbs.driftDb, 'weekly.slots');
      expect(driftSlots, hasLength(1));
      expect(driftSlots.single['title'], 'شیمی آلی');

      // Toggle completion inline in table.
      final completeBtn = find.byKey(
        Key('toggle-complete-$todayIso-${savedBlock.id}'),
      );
      await tester.ensureVisible(completeBtn);
      await tester.pumpAndSettle();
      await tester.tap(completeBtn);
      await _pumpAsync(tester);
      expect(
        repo.getSchedule(todayIso)!.blocks.single.isCompleted,
        isTrue,
      );

      // Next week inherits recurring block as uncompleted.
      await _scrollTop(tester);
      await tester.tap(find.byKey(const Key('planner-next-btn')));
      await _pumpAsync(tester);
      expect(find.text('شیمی آلی'), findsOneWidget);
      final nextWeekIso = DailySchedule.formatDateIso(
        DateTime(today.year, today.month, today.day + 7),
      );
      final nextCompleteBtn = find.byKey(
        Key('toggle-complete-$nextWeekIso-${savedBlock.id}'),
      );
      await tester.ensureVisible(nextCompleteBtn);
      await tester.pumpAndSettle();
      await tester.tap(nextCompleteBtn);
      await _pumpAsync(tester);
      expect(
        repo.getSchedule(nextWeekIso)!.blocks.single.isCompleted,
        isTrue,
      );

      // Return to current week and set a per-block exception.
      await _scrollTop(tester);
      await tester.tap(find.byKey(const Key('planner-today-btn')));
      await _pumpAsync(tester);
      final tile = find.byKey(Key('study-block-$todayIso-${savedBlock.id}'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await _pumpAsync(tester);
      await tester.ensureVisible(
        find.byKey(const Key('weekly-slot-exception-toggle')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('weekly-slot-exception-toggle')));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);
      expect(
        repo.getBlockExceptions()[todayIso]?.containsKey(savedBlock.id),
        isTrue,
      );
      final driftEx = await _driftRecords(
        tester,
        dbs.driftDb,
        'weekly.exceptions',
      );
      expect(driftEx, hasLength(1));

      // Clear Hive database (sign-out safety) -> UI reacts immediately.
      await tester.runAsync(() => dbs.hiveDb.clearAll());
      await _pumpAsync(tester);
      expect(find.text('شیمی آلی'), findsNothing);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('migrates legacy Drift slots/exceptions once when Hive is empty', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final today = DailySchedule.normalizeDate(DateTime.now());
      final todayIso = DailySchedule.formatDateIso(today);

      await tester.runAsync(() async {
        await dbs.driftDb.savePreference(
          'weekly.slots',
          jsonEncode([
            WeeklySlot(
              id: 'legacy-1',
              dayIndex: jalaliDayIndex(today),
              slotType: 'timed',
              startTime: '14:00',
              endTime: '16:00',
              title: 'ادبیات کنکور',
              repeatWeekly: true,
            ).toJson(),
          ]),
        );
        await dbs.driftDb.savePreference(
          'weekly.exceptions',
          jsonEncode([
            WeeklyException(
              id: 'ex-legacy',
              date: todayIso,
              reason: 'تعطیلی رسمی',
            ).toJson(),
          ]),
        );
      });

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester, 10);

      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      expect(repo.isLegacyDriftMigrated, isTrue);
      expect(
        repo.getSchedule(todayIso)?.blocks.any(
          (b) => b.id == 'legacy-1' && b.subjectTitle == 'ادبیات کنکور',
        ),
        isTrue,
      );
      expect(repo.getSchedule(todayIso)?.isHoliday, isTrue);
      expect(repo.getSchedule(todayIso)?.exceptionReason, 'تعطیلی رسمی');
      expect(find.text('ادبیات کنکور'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('shows unmatched timed blocks in Daily Matrix Other row', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final todayIso = DailySchedule.formatDateIso(DateTime.now());

      await tester.runAsync(() async {
        await repo.removeTimeInterval('08:00-10:00');
        await repo.upsertBlock(
          todayIso,
          StudyBlock(
            id: 'odd-time',
            subjectTitle: 'لغت زبان',
            startMinutes: 9 * 60 + 15,
            endMinutes: 9 * 60 + 45,
          ),
        );
      });

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('view-mode-daily')));
      await _pumpAsync(tester);

      expect(find.text('لغت زبان'), findsOneWidget);
      expect(find.text('سایر ساعت'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('fits 320px narrow screen at 1.4x text scale without overflow in RTL/LTR and dark/light', (
      tester,
    ) async {
      _setViewport(tester, const Size(320, 740));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final todayIso = DailySchedule.formatDateIso(DateTime.now());

      await tester.runAsync(() async {
        await repo.upsertBlock(
          todayIso,
          StudyBlock(
            id: 'narrow-1',
            subjectTitle: 'حسابان و هندسه تحلیلی پیشرفته',
            startMinutes: 8 * 60,
            endMinutes: 10 * 60,
            customTags: const ['فصل۳', 'تست'],
          ),
        );
      });

      for (final english in [false, true]) {
        for (final dark in [true, false]) {
          await tester.pumpWidget(
            _buildApp(
              driftDb: dbs.driftDb,
              hiveDb: dbs.hiveDb,
              english: english,
              dark: dark,
              textScale: 1.4,
            ),
          );
          await _pumpAsync(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Weekly overflow en=$english dark=$dark',
          );

          await tester.tap(find.byKey(const Key('view-mode-daily')));
          await _pumpAsync(tester);
          expect(
            tester.takeException(),
            isNull,
            reason: 'Daily overflow en=$english dark=$dark',
          );
        }
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    test('plannerMetaBox watchers re-emit defaults immediately on clearAll', () async {
      final tempDir = await Directory.systemTemp.createTemp('rahyar_meta_watch_');
      addTearDown(() async {
        await Hive.close();
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });
      final db = await KonkoorDatabase.openAtPath(tempDir.path);
      final repo = KonkoorPlannerRepository(db);

      final intervalEvents = <List<TimeSlotRange>>[];
      final columnEvents = <List<ScheduleColumn>>[];
      final exceptionEvents = <Map<String, Map<String, String>>>[];

      final sub1 = repo.watchTimeIntervals().listen(intervalEvents.add);
      final sub2 = repo.watchDefaultColumns().listen(columnEvents.add);
      final sub3 = repo.watchBlockExceptions().listen(exceptionEvents.add);
      addTearDown(() async {
        await sub1.cancel();
        await sub2.cancel();
        await sub3.cancel();
      });

      await repo.addTimeInterval(
        const TimeSlotRange(startMinutes: 6 * 60, endMinutes: 8 * 60),
      );
      await repo.saveDefaultColumns([DailySchedule.defaultKonkoorColumns.first]);
      await repo.setBlockException('2026-12-28', 'b1', reason: 'holiday');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(intervalEvents.last.any((r) => r.id == '06:00-08:00'), isTrue);
      expect(columnEvents.last, hasLength(1));
      expect(exceptionEvents.last['2026-12-28']?['b1'], 'holiday');

      await db.clearAll();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(intervalEvents.last, TimeSlotRange.defaults);
      expect(columnEvents.last, DailySchedule.defaultKonkoorColumns);
      expect(exceptionEvents.last, isEmpty);
      await db.close();
    });

    testWidgets('orphan blocks remain visible in Daily Matrix & Weekly view even with all columns removed, and editor preserves columnId', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final today = DailySchedule.normalizeDate(DateTime.now());
      final todayIso = DailySchedule.formatDateIso(today);

      await tester.runAsync(() async {
        await repo.upsertSchedule(
          DailySchedule(
            id: todayIso,
            date: today,
            dynamicColumns: const [
              ScheduleColumn(
                id: kColumnTimeSlotId,
                title: 'بازه ساعتی',
                type: ScheduleColumnType.timeSlot,
                order: 0,
              ),
              ScheduleColumn(
                id: 'custom_temp',
                title: 'ستون موقت',
                type: ScheduleColumnType.custom,
                order: 1,
                colorHex: '#EC4899',
              ),
            ],
            blocks: [
              StudyBlock(
                id: 'orphan-timed',
                subjectTitle: 'زیست orphan',
                startMinutes: 8 * 60,
                endMinutes: 10 * 60,
                columnId: 'custom_temp',
              ),
              StudyBlock(
                id: 'orphan-allday',
                subjectTitle: 'آزمون orphan',
                startMinutes: 0,
                endMinutes: 1440,
                columnId: 'custom_temp',
              ),
            ],
          ),
        );
      });

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      // Switch to Daily view and remove custom_temp while keeping blocks.
      await tester.tap(find.byKey(const Key('view-mode-daily')));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('col-menu-custom_temp')));
      await _pumpAsync(tester);
      await tester.tap(find.text('حذف ستون'));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('remove-column-keep-blocks')));
      await _pumpAsync(tester);

      // Both timed and all-day orphan blocks stay visible in Daily view.
      expect(find.text('زیست orphan'), findsOneWidget);
      expect(find.text('آزمون orphan'), findsOneWidget);

      // Opening orphan block and saving without changing column keeps columnId.
      final orphanTile = find.byKey(
        Key('study-block-$todayIso-orphan-timed'),
      );
      await tester.ensureVisible(orphanTile);
      await tester.pumpAndSettle();
      await tester.tap(orphanTile);
      await _pumpAsync(tester);
      expect(find.text('بدون ستون (فعلی)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);
      expect(
        repo
            .getSchedule(todayIso)!
            .blocks
            .firstWhere((b) => b.id == 'orphan-timed')
            .columnId,
        'custom_temp',
      );

      // Remove remaining empty column too -> orphan blocks STILL visible in Daily and Weekly!
      await _scrollTop(tester);
      await tester.ensureVisible(
        find.byKey(const Key('col-menu-$kColumnTimeSlotId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('col-menu-$kColumnTimeSlotId')));
      await _pumpAsync(tester);
      await tester.tap(find.text('حذف ستون'));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('remove-column-confirm')));
      await _pumpAsync(tester);
      expect(find.text('زیست orphan'), findsOneWidget);
      expect(find.text('آزمون orphan'), findsOneWidget);

      await _scrollTop(tester);
      await tester.tap(find.byKey(const Key('view-mode-weekly')));
      await _pumpAsync(tester);
      expect(find.text('زیست orphan'), findsOneWidget);
      expect(find.text('آزمون orphan'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('Weekly reorder preserves day-specific columns & hidden-column badge appears', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final today = DailySchedule.normalizeDate(DateTime.now());
      final todayIso = DailySchedule.formatDateIso(today);

      await tester.runAsync(() async {
        await repo.upsertSchedule(
          DailySchedule(
            id: todayIso,
            date: today,
            dynamicColumns: [
              ...DailySchedule.defaultKonkoorColumns,
              const ScheduleColumn(
                id: 'day_only',
                title: 'ستون امروز',
                type: ScheduleColumnType.custom,
                order: 4,
              ),
            ],
            blocks: [
              StudyBlock(
                id: 'day-b1',
                subjectTitle: 'برنامه اختصاصی',
                startMinutes: 8 * 60,
                endMinutes: 10 * 60,
                columnId: 'day_only',
              ),
              StudyBlock(
                id: 'hw-b1',
                subjectTitle: 'مشق ریاضی',
                startMinutes: 10 * 60,
                endMinutes: 12 * 60,
                columnId: kColumnHomeworkId,
              ),
            ],
          ),
        );
      });

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      // Reorder Homework earlier in Weekly view -> day_only must survive.
      await tester.ensureVisible(
        find.byKey(const Key('col-menu-$kColumnHomeworkId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('col-menu-$kColumnHomeworkId')));
      await _pumpAsync(tester);
      await tester.tap(find.text('انتقال به قبل'));
      await _pumpAsync(tester);

      final todayCols = repo.getSchedule(todayIso)!.sortedColumns;
      expect(todayCols.any((c) => c.id == 'day_only'), isTrue);
      expect(todayCols.first.id, kColumnHomeworkId);

      // Hide Homework -> hidden-column block badge appears.
      await tester.ensureVisible(
        find.byKey(const Key('col-menu-$kColumnHomeworkId')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('col-menu-$kColumnHomeworkId')));
      await _pumpAsync(tester);
      await tester.tap(find.text('مخفی کردن'));
      await _pumpAsync(tester);
      expect(find.textContaining('ستون‌های مخفی'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('cross-week repeatWeekly isolation & deleting inherited recurring block keeps Week 0 Drift slot', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final today = DailySchedule.normalizeDate(DateTime.now());
      final todayIso = DailySchedule.formatDateIso(today);
      final nextWeek = DateTime(today.year, today.month, today.day + 7);
      final nextWeekIso = DailySchedule.formatDateIso(nextWeek);

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      // Create recurring block b1 in Week 0.
      await tester.tap(find.byKey(const Key('add-weekly-slot')));
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('weekly-slot-title')),
        'فیزیک تکرارشونده',
      );
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);
      final b1 = repo.getSchedule(todayIso)!.blocks.single;

      // Jump to Week +1, delete inherited b1 -> Week 0 in Hive AND Drift survive!
      await _scrollTop(tester);
      await tester.tap(find.byKey(const Key('planner-next-btn')));
      await _pumpAsync(tester);
      final inheritedTile = find.byKey(Key('study-block-$nextWeekIso-${b1.id}'));
      await tester.ensureVisible(inheritedTile);
      await tester.pumpAndSettle();
      await tester.tap(inheritedTile);
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('weekly-slot-delete')));
      await _pumpAsync(tester);

      expect(repo.getSchedule(todayIso)!.blocks.any((b) => b.id == b1.id), isTrue);
      expect(repo.getSchedule(nextWeekIso)!.blocks, isEmpty);
      final driftSlotsAfterDelete = await _driftRecords(
        tester,
        dbs.driftDb,
        'weekly.slots',
      );
      expect(driftSlotsAfterDelete.any((s) => s['id'] == b1.id), isTrue);

      // Add a non-repeating block b2 on Week +1, then edit b2 -> Week +1 repeatWeekly stays false!
      final addDayBtn = find.byKey(Key('add-day-block-${jalaliDayIndex(today)}'));
      await tester.ensureVisible(addDayBtn);
      await tester.pumpAndSettle();
      await tester.tap(addDayBtn);
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('weekly-slot-title')),
        'تک‌باره هفته بعد',
      );
      await tester.ensureVisible(find.byKey(const Key('weekly-repeat-toggle')));
      await tester.tap(find.byKey(const Key('weekly-repeat-toggle')));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);
      final b2 = repo.getSchedule(nextWeekIso)!.blocks.single;
      expect(repo.getSchedule(nextWeekIso)!.repeatWeekly, isFalse);

      final b2Tile = find.byKey(Key('study-block-$nextWeekIso-${b2.id}'));
      await tester.ensureVisible(b2Tile);
      await tester.pumpAndSettle();
      await tester.tap(b2Tile);
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('weekly-slot-title')),
        'تک‌باره ویرایش‌شده',
      );
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);
      expect(repo.getSchedule(nextWeekIso)!.repeatWeekly, isFalse);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('day exception before any block does not resurrect after clearAll, and Daily interval removal scans all days with Keep blocks', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);
      final today = DailySchedule.normalizeDate(DateTime.now());
      final todayIdx = jalaliDayIndex(today);
      final todayIso = DailySchedule.formatDateIso(today);

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester);

      // Mark day exception as the very first action (no blocks created yet).
      final exBtn = find.byKey(Key('toggle-day-exception-$todayIdx'));
      await tester.ensureVisible(exBtn);
      await tester.pumpAndSettle();
      await tester.tap(exBtn);
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('exception-save-btn')));
      await _pumpAsync(tester);
      expect(repo.getSchedule(todayIso)!.isHoliday, isTrue);

      // Clear Hive -> reopen page -> exception MUST NOT resurrect from Drift.
      await tester.runAsync(() => dbs.hiveDb.clearAll());
      await _pumpAsync(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb),
      );
      await _pumpAsync(tester, 8);
      expect(repo.getSchedule(todayIso)?.isHoliday ?? false, isFalse);

      // Seed a timed block on a DIFFERENT day, open Daily view on today, remove 08:00-10:00 -> Keep blocks.
      final otherDay = DateTime(today.year, today.month, today.day + (todayIdx == 6 ? -1 : 1));
      final otherIso = DailySchedule.formatDateIso(otherDay);
      await tester.runAsync(() async {
        await repo.upsertBlock(
          otherIso,
          StudyBlock(
            id: 'other-day-block',
            subjectTitle: 'مرور زیست روز دیگر',
            startMinutes: 8 * 60,
            endMinutes: 10 * 60,
          ),
        );
      });
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('view-mode-daily')));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('matrix-remove-interval-08:00-10:00')));
      await _pumpAsync(tester);
      expect(find.byKey(const Key('remove-interval-keep-blocks')), findsOneWidget);
      await tester.tap(find.byKey(const Key('remove-interval-keep-blocks')));
      await _pumpAsync(tester);

      // Interval removed globally, block preserved!
      expect(
        repo.getEffectiveTimeIntervals().any((r) => r.id == '08:00-10:00'),
        isFalse,
      );
      expect(
        repo.getSchedule(otherIso)!.blocks.any((b) => b.id == 'other-day-block'),
        isTrue,
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('empty time validation rejects blank input & editing built-in column in English preserves Persian title', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repo = KonkoorPlannerRepository(dbs.hiveDb);

      await tester.pumpWidget(
        _buildApp(driftDb: dbs.driftDb, hiveDb: dbs.hiveDb, english: true),
      );
      await _pumpAsync(tester);

      // Empty start time must fail validation instead of silently saving 08:00.
      await tester.tap(find.byKey(const Key('add-weekly-slot')));
      await _pumpAsync(tester);
      await tester.enterText(
        find.byKey(const Key('weekly-slot-title')),
        'Math test',
      );
      await tester.enterText(find.byKey(const Key('weekly-slot-start')), '');
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);
      expect(find.text('Use HH:MM'), findsOneWidget);

      // Persian digits highlight the matching 08:00-10:00 preset chip.
      await tester.enterText(
        find.byKey(const Key('weekly-slot-start')),
        '۰۸:۰۰',
      );
      await tester.enterText(
        find.byKey(const Key('weekly-slot-end')),
        '۱۰:۰۰',
      );
      await tester.pumpAndSettle();
      final presetChip = tester.widget<ChoiceChip>(
        find.ancestor(
          of: find.text('08:00-10:00'),
          matching: find.byType(ChoiceChip),
        ),
      );
      expect(presetChip.selected, isTrue);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await _pumpAsync(tester);

      // Edit built-in 'Time slots' column in English without changing title -> stays 'بازه ساعتی'.
      await tester.tap(find.byKey(const Key('col-menu-$kColumnTimeSlotId')));
      await _pumpAsync(tester);
      await tester.tap(find.text('Edit column'));
      await _pumpAsync(tester);
      await tester.tap(find.byKey(const Key('column-save-btn')));
      await _pumpAsync(tester);
      expect(
        repo
            .getEffectiveDefaultColumns()
            .firstWhere((c) => c.id == kColumnTimeSlotId)
            .title,
        'بازه ساعتی',
      );

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    testWidgets('waiting on Hive startup writes directly into Hive instead of dropping into Drift-only fallback', (
      tester,
    ) async {
      _setViewport(tester, const Size(520, 1100));
      final dbs = await _openTestDatabases(tester);
      final repoCompleter = Completer<KonkoorPlannerRepository>();
      final repo = _RootZoneKonkoorRepository(dbs.hiveDb);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(dbs.driftDb),
            konkoorDatabaseProvider.overrideWith((ref) async => dbs.hiveDb),
            konkoorRepositoryProvider.overrideWith(
              (ref) => repoCompleter.future,
            ),
            onlineBackendProvider.overrideWithValue(null),
            languageProvider.overrideWith((ref) => false),
            darkModeProvider.overrideWith((ref) => true),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true),
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const Scaffold(body: WeeklyMapPage()),
          ),
        ),
      );
      await tester.pump();

      // Tap Add block while Hive is still opening.
      await tester.tap(find.byKey(const Key('add-weekly-slot')));
      await tester.pump();
      repoCompleter.complete(repo);
      await _pumpAsync(tester);

      expect(find.byKey(const Key('weekly-slot-title')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('weekly-slot-title')),
        'حسابان استارتاپ',
      );
      await tester.tap(find.byKey(const Key('weekly-slot-save')));
      await _pumpAsync(tester);

      final todayIso = DailySchedule.formatDateIso(DateTime.now());
      expect(
        repo
            .getSchedule(todayIso)
            ?.blocks
            .any((b) => b.subjectTitle == 'حسابان استارتاپ'),
        isTrue,
      );
      expect(find.text('حسابان استارتاپ'), findsOneWidget);

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });

    test('CloudSyncService account switch clears weekly.migratedToHive and runs onAccountSwitch', () async {
      final driftDb = AppDatabase(NativeDatabase.memory());
      addTearDown(driftDb.close);
      await driftDb.savePreference(
        CloudSyncService.lastAccountPrefKey,
        'account-a',
      );
      await driftDb.savePreference('weekly.migratedToHive', 'true');
      var clearedHive = false;
      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        driftDb,
        (method, uri, headers, body) async => CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'hasMore': false,
            'nextOffset': null,
            'serverTime': '2026-12-28T12:00:00.000Z',
            'items': const [],
          }),
        ),
      );
      addTearDown(backend.close);

      final syncService = CloudSyncService(
        db: driftDb,
        backend: backend,
        onAccountSwitch: () async {
          clearedHive = true;
        },
      );
      final result = await syncService.syncNow(
        const CloudUser(id: 'account-b', email: 'b@test.local', name: 'B'),
      );
      expect(result.accountSwitched, isTrue);
      expect(clearedHive, isTrue);
      final row = await (driftDb.select(
        driftDb.appPreferences,
      )..where((p) => p.key.equals('weekly.migratedToHive'))).getSingleOrNull();
      expect(row, isNull);
    });
  });
}
