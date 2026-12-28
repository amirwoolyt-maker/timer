import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
// ignore: implementation_imports
import 'package:hive_ce/src/binary/binary_reader_impl.dart';
// ignore: implementation_imports
import 'package:hive_ce/src/binary/binary_writer_impl.dart';
// ignore: implementation_imports
import 'package:hive_ce/src/registry/type_registry_impl.dart';
import 'package:rahyar/data/konkoor_db/konkoor_db.dart';
import 'package:rahyar/features/planner/weekly_map_page.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('konkoor_hive_test_');
  });

  tearDown(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('StudyBlock', () {
    test('validates ranges, formats times, and parses ASCII/Persian/Arabic digits', () {
      final block = StudyBlock(
        id: 'b1',
        subjectTitle: 'فیزیک',
        startMinutes: 8 * 60 + 30,
        endMinutes: 10 * 60 + 15,
        customTags: ['  تست ', '', 'تست', 'مرور'],
      );

      expect(block.startTime, '08:30');
      expect(block.endTime, '10:15');
      expect(block.durationMinutes, 105);
      expect(block.hasValidRange, isTrue);
      expect(block.customTags, ['تست', 'مرور']);

      expect(() => block.customTags.add('جدید'), throwsUnsupportedError);

      final endOfDay = StudyBlock(
        id: 'b2',
        subjectTitle: 'جمع‌بندی',
        startMinutes: 22 * 60,
        endMinutes: 1440,
      );
      expect(endOfDay.hasValidRange, isTrue);
      expect(endOfDay.endTime, '24:00');
      expect(endOfDay.durationMinutes, 120);

      final invalidReversed = StudyBlock(
        id: 'b3',
        subjectTitle: 'نامعتبر',
        startMinutes: 600,
        endMinutes: 600,
      );
      expect(invalidReversed.hasValidRange, isFalse);
      expect(invalidReversed.durationMinutes, 0);

      final invalidOutOfBounds = StudyBlock(
        id: 'b4',
        subjectTitle: 'نامعتبر',
        startMinutes: -5,
        endMinutes: 1500,
      );
      expect(invalidOutOfBounds.hasValidRange, isFalse);
      expect(invalidOutOfBounds.durationMinutes, 0);

      expect(StudyBlock.formatMinutesHHmm(-10), '00:00');
      expect(StudyBlock.formatMinutesHHmm(1440), '24:00');
      expect(StudyBlock.formatMinutesHHmm(1600), '24:00');

      expect(StudyBlock.parseHHmmToMinutes('08:30'), 510);
      expect(StudyBlock.parseHHmmToMinutes('8:5'), 485);
      expect(StudyBlock.parseHHmmToMinutes('۰۸:۳۰'), 510);
      expect(StudyBlock.parseHHmmToMinutes('٠٩:٤٥'), 585);
      expect(StudyBlock.parseHHmmToMinutes('24:00'), 1440);
      expect(
        StudyBlock.parseHHmmToMinutes('24:00', allowEndOfDay: false),
        isNull,
      );
      expect(StudyBlock.parseHHmmToMinutes('24:01'), isNull);
      expect(StudyBlock.parseHHmmToMinutes('25:00'), isNull);
      expect(StudyBlock.parseHHmmToMinutes('10:60'), isNull);
      expect(StudyBlock.parseHHmmToMinutes('-1:00'), isNull);
      expect(StudyBlock.parseHHmmToMinutes('invalid'), isNull);
    });

    test('detects overlaps accurately and treats adjacent/invalid blocks as non-overlapping', () {
      final a = StudyBlock(
        id: 'a',
        subjectTitle: 'ریاضی',
        startMinutes: 480,
        endMinutes: 600,
      );
      final adjacent = StudyBlock(
        id: 'b',
        subjectTitle: 'شیمی',
        startMinutes: 600,
        endMinutes: 720,
      );
      final overlapping = StudyBlock(
        id: 'c',
        subjectTitle: 'زیست',
        startMinutes: 540,
        endMinutes: 660,
      );
      final invalid = StudyBlock(
        id: 'd',
        subjectTitle: 'خراب',
        startMinutes: 700,
        endMinutes: 500,
      );

      expect(a.overlapsWith(adjacent), isFalse);
      expect(adjacent.overlapsWith(a), isFalse);
      expect(a.overlapsWith(overlapping), isTrue);
      expect(overlapping.overlapsWith(a), isTrue);
      expect(a.overlapsWith(invalid), isFalse);
    });

    test('converts cleanly between WeeklySlot and StudyBlock', () {
      const timedSlot = WeeklySlot(
        id: 'ws-1',
        dayIndex: 2,
        slotType: 'timed',
        startTime: '۰۸:۰۰',
        endTime: '۱۰:۳۰',
        title: 'حسابان',
        subtitle: 'فصل مشتق',
        icon: 'math',
        color: '#10B981',
        repeatWeekly: false,
      );

      final block = StudyBlock.fromWeeklySlot(
        timedSlot,
        isCompleted: true,
        customTags: ['تست زمان‌دار'],
      );
      expect(block.id, 'ws-1');
      expect(block.columnId, kColumnTimeSlotId);
      expect(block.startMinutes, 480);
      expect(block.endMinutes, 630);
      expect(block.subjectTitle, 'حسابان');
      expect(block.note, 'فصل مشتق');
      expect(block.iconKey, 'math');
      expect(block.colorHex, '#10B981');
      expect(block.isCompleted, isTrue);
      expect(block.customTags, ['تست زمان‌دار']);

      final back = block.toWeeklySlot(dayIndex: 2, repeatWeekly: false);
      expect(back.id, 'ws-1');
      expect(back.dayIndex, 2);
      expect(back.slotType, 'timed');
      expect(back.startTime, '08:00');
      expect(back.endTime, '10:30');
      expect(back.title, 'حسابان');
      expect(back.subtitle, 'فصل مشتق');
      expect(back.icon, 'math');
      expect(back.color, '#10B981');
      expect(back.repeatWeekly, isFalse);

      const routineSlot = WeeklySlot(
        id: 'ws-2',
        dayIndex: 0,
        slotType: 'routine',
        startTime: '00:00',
        endTime: '23:59',
        title: 'لغات زبان',
      );
      final routineBlock = StudyBlock.fromWeeklySlot(routineSlot);
      expect(routineBlock.columnId, kColumnRoutineId);
      expect(routineBlock.toWeeklySlot(dayIndex: 0).slotType, 'routine');
      expect(routineBlock.toWeeklySlot(dayIndex: 0).endTime, '23:59');

      const examSlot = WeeklySlot(
        id: 'ws-3',
        dayIndex: 6,
        slotType: 'fullDay',
        startTime: 'bad',
        endTime: 'bad',
        title: 'آزمون جامع',
      );
      final examBlock = StudyBlock.fromWeeklySlot(examSlot);
      expect(examBlock.columnId, kColumnExamId);
      expect(examBlock.startMinutes, 0);
      expect(examBlock.endMinutes, 1440);
      expect(examBlock.toWeeklySlot(dayIndex: 6).endTime, '23:59');
      expect(examBlock.toWeeklySlot(dayIndex: 99).dayIndex, 6);
      expect(examBlock.toWeeklySlot(dayIndex: -2).dayIndex, 0);
    });

    test('supports value equality and JSON round-trip with microseconds', () {
      final ts = DateTime(2026, 12, 28, 9, 15, 22, 123, 456);
      final block = StudyBlock(
        id: 'eq-1',
        subjectTitle: 'زیست‌شناسی',
        startMinutes: 480,
        endMinutes: 570,
        isCompleted: true,
        customTags: ['نکته', 'شکل‌ها'],
        columnId: kColumnHomeworkId,
        iconKey: 'science',
        colorHex: '#EC4899',
        note: 'فصل ۱',
        updatedAt: ts,
      );

      final decoded = StudyBlock.fromJson(block.toJson());
      expect(decoded, equals(block));
      expect(decoded.hashCode, equals(block.hashCode));
    });
  });

  group('DailySchedule', () {
    test('normalizes dates, sorts columns and blocks, computes metrics and overlaps', () {
      final schedule = DailySchedule(
        date: DateTime(2026, 12, 28, 17, 45, 30),
        dynamicColumns: const [
          ScheduleColumn(
            id: 'c2',
            title: 'ستون دوم',
            type: ScheduleColumnType.custom,
            order: 2,
          ),
          ScheduleColumn(
            id: kColumnTimeSlotId,
            title: 'بازه ساعتی',
            type: ScheduleColumnType.timeSlot,
            order: 0,
          ),
          ScheduleColumn(
            id: kColumnRoutineId,
            title: 'روال',
            type: ScheduleColumnType.routine,
            order: 1,
          ),
        ],
        blocks: [
          StudyBlock(
            id: 'b2',
            subjectTitle: 'شیمی',
            startMinutes: 600,
            endMinutes: 720,
            isCompleted: true,
          ),
          StudyBlock(
            id: 'b1',
            subjectTitle: 'ریاضی',
            startMinutes: 480,
            endMinutes: 600,
            isCompleted: false,
          ),
          StudyBlock(
            id: 'r1',
            subjectTitle: 'لغت',
            startMinutes: 0,
            endMinutes: 1440,
            columnId: kColumnRoutineId,
            isCompleted: true,
          ),
        ],
      );

      expect(schedule.id, '2026-12-28');
      expect(schedule.date, DateTime(2026, 12, 28));
      expect(schedule.dateIso, '2026-12-28');
      expect(schedule.sortedColumns.map((c) => c.id).toList(), [
        kColumnTimeSlotId,
        kColumnRoutineId,
        'c2',
      ]);
      expect(schedule.sortedBlocks.map((b) => b.id).toList(), [
        'r1',
        'b1',
        'b2',
      ]);
      expect(schedule.blocksForColumn(kColumnTimeSlotId).map((b) => b.id), [
        'b1',
        'b2',
      ]);
      expect(schedule.totalPlannedMinutes, 120 + 120 + 1440);
      expect(schedule.totalCompletedMinutes, 120 + 1440);
      expect(
        schedule.completionRate,
        closeTo((120 + 1440) / (120 + 120 + 1440), 1e-9),
      );
      // Full-day routine in a separate column must not conflict with time_slot.
      expect(schedule.hasOverlap, isFalse);

      final overlapping = schedule.copyWith(
        blocks: [
          ...schedule.blocks,
          StudyBlock(
            id: 'b3',
            subjectTitle: 'فیزیک',
            startMinutes: 550,
            endMinutes: 620,
            columnId: kColumnTimeSlotId,
          ),
        ],
      );
      expect(overlapping.hasOverlap, isTrue);

      final empty = DailySchedule(date: DateTime(2026, 12, 29));
      expect(empty.dynamicColumns, DailySchedule.defaultKonkoorColumns);
      expect(empty.completionRate, 0.0);
      expect(empty.hasOverlap, isFalse);

      expect(DailySchedule.parseDateIso('2026-02-29'), isNull);
      expect(DailySchedule.parseDateIso('2026-13-01'), isNull);
      expect(DailySchedule.parseDateIso('2026-12-28'), DateTime(2026, 12, 28));

      final emptyColumnsJson = DailySchedule(
        date: DateTime(2026, 12, 30),
        dynamicColumns: const [],
      ).toJson();
      expect(DailySchedule.fromJson(emptyColumnsJson).dynamicColumns, isEmpty);
    });
  });

  group('NotificationSettings', () {
    test('handles all 7 toggles, overnight quiet hours, and JSON round-trip', () {
      const defaults = NotificationSettings();
      expect(defaults.isInQuietHours(DateTime(2026, 12, 28, 2, 0)), isFalse);

      final overnight = defaults.copyWith(
        quietHoursEnabled: true,
        quietStartMinutes: 23 * 60,
        quietEndMinutes: 7 * 60,
        updatedAt: DateTime.utc(2026, 12, 28, 12, 0, 0, 0, 500),
      );
      expect(overnight.isInQuietHours(DateTime(2026, 12, 28, 22, 59)), isFalse);
      expect(overnight.isInQuietHours(DateTime(2026, 12, 28, 23, 0)), isTrue);
      expect(overnight.isInQuietHours(DateTime(2026, 12, 29, 0, 0)), isTrue);
      expect(overnight.isInQuietHours(DateTime(2026, 12, 29, 3, 30)), isTrue);
      expect(overnight.isInQuietHours(DateTime(2026, 12, 29, 6, 59)), isTrue);
      expect(overnight.isInQuietHours(DateTime(2026, 12, 29, 7, 0)), isFalse);

      final sameDay = overnight.copyWith(
        quietStartMinutes: 13 * 60,
        quietEndMinutes: 15 * 60,
      );
      expect(sameDay.isInQuietHours(DateTime(2026, 12, 28, 12, 59)), isFalse);
      expect(sameDay.isInQuietHours(DateTime(2026, 12, 28, 13, 0)), isTrue);
      expect(sameDay.isInQuietHours(DateTime(2026, 12, 28, 14, 59)), isTrue);
      expect(sameDay.isInQuietHours(DateTime(2026, 12, 28, 15, 0)), isFalse);

      final zeroSpan = overnight.copyWith(
        quietStartMinutes: 12 * 60,
        quietEndMinutes: 12 * 60,
      );
      expect(zeroSpan.isInQuietHours(DateTime(2026, 12, 28, 12, 0)), isFalse);

      var toggled = defaults;
      for (final toggle in NotificationToggle.values) {
        final next = !toggled.valueOf(toggle);
        toggled = toggled.withToggle(toggle, next);
        expect(toggled.valueOf(toggle), next);
      }

      final roundTrip = NotificationSettings.fromJson(overnight.toJson());
      expect(roundTrip, equals(overnight));
      expect(roundTrip.hashCode, equals(overnight.hashCode));
    });
  });

  group('Hive CE disk persistence & repository', () {
    test('persists schedules, dynamic columns, blocks, and settings across close/reopen', () async {
      final db1 = await KonkoorDatabase.openAtPath(tempDir.path);
      // Verify idempotent adapter registration.
      KonkoorDatabase.registerAdapters();
      KonkoorDatabase.registerAdapters();

      final fixedNow = DateTime(2026, 12, 28, 10, 30, 0, 123, 456);
      final repo1 = KonkoorPlannerRepository(db1, clock: () => fixedNow);

      const dateIso = '2026-12-28';
      await repo1.upsertColumn(
        dateIso,
        const ScheduleColumn(
          id: 'review',
          title: 'مرور شبانه',
          type: ScheduleColumnType.custom,
          order: 4,
          colorHex: '#F59E0B',
        ),
      );
      await repo1.upsertBlock(
        dateIso,
        StudyBlock(
          id: 'blk-1',
          subjectTitle: 'فیزیک دوازدهم',
          startMinutes: 480,
          endMinutes: 600,
          customTags: ['تست', 'نکته'],
          columnId: kColumnTimeSlotId,
          note: 'دینامیک',
        ),
      );
      await repo1.toggleBlockCompletion(dateIso, 'blk-1');
      await repo1.saveNotificationSettings(
        const NotificationSettings(
          shortBreakMinutes: 15,
          longBreakMinutes: 30,
          sessionsBeforeLongBreak: 3,
          quietHoursEnabled: true,
          quietStartMinutes: 22 * 60 + 30,
          quietEndMinutes: 6 * 60 + 30,
        ),
      );
      await repo1.toggleNotificationFlag(NotificationToggle.dndFocusMode);
      await repo1.toggleNotificationFlag(NotificationToggle.sound, false);

      final expectedSchedule = repo1.getSchedule(dateIso)!;
      final expectedSettings = repo1.getNotificationSettings();
      await db1.close();
      expect(db1.isOpen, isFalse);

      // Reopen from disk in a fresh database instance.
      final db2 = await KonkoorDatabase.openAtPath(tempDir.path);
      final repo2 = KonkoorPlannerRepository(db2, clock: () => fixedNow);

      expect(repo2.getSchedule(dateIso), equals(expectedSchedule));
      expect(repo2.getNotificationSettings(), equals(expectedSettings));
      expect(repo2.getNotificationSettings().dndFocusModeEnabled, isTrue);
      expect(repo2.getNotificationSettings().soundEnabled, isFalse);
      expect(repo2.getSchedule(dateIso)!.blocks.single.isCompleted, isTrue);
      expect(
        repo2.getSchedule(dateIso)!.dynamicColumns.any((c) => c.id == 'review'),
        isTrue,
      );

      // Delete & removeColumn behavior.
      await repo2.upsertBlock(
        dateIso,
        StudyBlock(
          id: 'blk-review',
          subjectTitle: 'مرور',
          startMinutes: 1200,
          endMinutes: 1260,
          columnId: 'review',
        ),
      );
      await repo2.removeColumn(dateIso, 'review', removeBlocks: false);
      expect(
        repo2.getSchedule(dateIso)!.blocks.any((b) => b.id == 'blk-review'),
        isTrue,
      );
      await repo2.removeColumn(dateIso, 'review', removeBlocks: true);
      expect(
        repo2.getSchedule(dateIso)!.blocks.any((b) => b.id == 'blk-review'),
        isFalse,
      );
      expect(await repo2.deleteBlock(dateIso, 'missing'), isNotNull);
      await repo2.deleteBlock(dateIso, 'blk-1');
      expect(repo2.getSchedule(dateIso)!.blocks, isEmpty);
      expect(
        await repo2.toggleBlockCompletion('2099-01-01', 'none'),
        isNull,
      );
      await expectLater(
        () => repo2.upsertBlock(
          'not-a-date',
          StudyBlock(
            id: 'x',
            subjectTitle: 'x',
            startMinutes: 0,
            endMinutes: 60,
          ),
        ),
        throwsArgumentError,
      );
      await repo2.deleteSchedule(dateIso);
      expect(repo2.getSchedule(dateIso), isNull);

      await db2.close();
    });

    test('emits reactive streams for watchSchedule, watchWeek, and watchNotificationSettings', () async {
      final db = await KonkoorDatabase.openAtPath(tempDir.path);
      final repo = KonkoorPlannerRepository(db);

      final scheduleEvents = <DailySchedule?>[];
      final sub1 = repo.watchSchedule('2026-12-28').listen(scheduleEvents.add);

      final weekEvents = <List<DailySchedule>>[];
      final sub2 = repo
          .watchWeek(DateTime(2026, 12, 26))
          .listen(weekEvents.add);

      final settingsEvents = <NotificationSettings>[];
      final sub3 = repo.watchNotificationSettings().listen(settingsEvents.add);

      await Future<void>.delayed(Duration.zero);
      await repo.upsertBlock(
        '2026-12-28',
        StudyBlock(
          id: 'w1',
          subjectTitle: 'ریاضی',
          startMinutes: 480,
          endMinutes: 540,
        ),
      );
      // Outside the watched 7-day range (2026-12-26..2027-01-01) -> no week event.
      await repo.upsertSchedule(DailySchedule(date: DateTime(2027, 1, 5)));
      await repo.upsertSchedule(DailySchedule(date: DateTime(2027, 1, 1)));
      await repo.toggleNotificationFlag(NotificationToggle.breakReminders);
      await db.clearAll();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(scheduleEvents.first, isNull);
      expect(scheduleEvents.any((s) => s?.blocks.length == 1), isTrue);
      expect(scheduleEvents.last, isNull);

      expect(weekEvents.first, isEmpty);
      expect(
        weekEvents.any(
          (list) => list.map((s) => s.id).toList().join(',') == '2026-12-28',
        ),
        isTrue,
      );
      expect(
        weekEvents.any(
          (list) =>
              list.map((s) => s.id).toList().join(',') ==
              '2026-12-28,2027-01-01',
        ),
        isTrue,
      );
      expect(weekEvents.any((list) => list.any((s) => s.id == '2027-01-05')), isFalse);
      expect(weekEvents.last, isEmpty);

      expect(settingsEvents.first.breakRemindersEnabled, isTrue);
      expect(
        settingsEvents.any((s) => s.breakRemindersEnabled == false),
        isTrue,
      );
      expect(settingsEvents.last.breakRemindersEnabled, isTrue);

      await sub1.cancel().timeout(const Duration(seconds: 2));
      await sub2.cancel().timeout(const Duration(seconds: 2));
      await sub3.cancel().timeout(const Duration(seconds: 2));
      expect(await repo.watchSchedule('').toList(), [null]);
      await db.close();
      expect(await repo.watchSchedule('2026-12-28').toList(), isEmpty);
      expect(await repo.watchWeek(DateTime(2026, 12, 26)).toList(), isEmpty);
      expect(await repo.watchNotificationSettings().toList(), isEmpty);
    });

    test('supports exportJson/importJson round-trip and clearAll persistence', () async {
      final db = await KonkoorDatabase.openAtPath(tempDir.path);
      final fixedTime = DateTime(2026, 12, 28, 14, 0, 0, 500, 250);
      final repo = KonkoorPlannerRepository(db, clock: () => fixedTime);

      final s1 = await repo.upsertSchedule(
        DailySchedule(
          date: DateTime(2026, 12, 28),
          isHoliday: true,
          exceptionReason: 'تعطیل رسمی',
          repeatWeekly: true,
          blocks: [
            StudyBlock(
              id: 'e1',
              subjectTitle: 'ادبیات',
              startMinutes: 540,
              endMinutes: 660,
              customTags: ['قرابت', 'آرایه'],
            ),
          ],
        ),
      );
      final settings = await repo.saveNotificationSettings(
        const NotificationSettings(
          reminderMinutesBefore: 20,
          dailySummaryHour: 22,
          dailySummaryMinute: 15,
          vibrationEnabled: false,
        ),
      );

      final exported = repo.exportJson();
      final encoded = jsonEncode(exported);

      await db.clearAll();
      expect(repo.getAllSchedules(), isEmpty);
      expect(repo.getNotificationSettings(), const NotificationSettings());

      await repo.upsertSchedule(DailySchedule(date: DateTime(2026, 1, 1)));
      await repo.importJson(
        Map<String, dynamic>.from(jsonDecode(encoded) as Map),
        replaceExisting: true,
      );

      expect(repo.getAllSchedules(), [s1]);
      expect(repo.getNotificationSettings(), settings);

      await db.clearAll();
      await db.close();

      // Reopen to confirm clearAll flushed to disk.
      final reopened = await KonkoorDatabase.openAtPath(tempDir.path);
      final repo2 = KonkoorPlannerRepository(reopened);
      expect(repo2.getAllSchedules(), isEmpty);
      expect(repo2.getNotificationSettings(), const NotificationSettings());
      await reopened.close();
    });

    test('Riverpod providers expose live streams from overridden KonkoorDatabase', () async {
      final db = await KonkoorDatabase.openAtPath(tempDir.path);
      final container = ProviderContainer(
        overrides: [konkoorDatabaseProvider.overrideWith((ref) async => db)],
      );
      addTearDown(container.dispose);

      final repo = await container.read(konkoorRepositoryProvider.future);
      final scheduleSub = container.listen(
        dailyScheduleProvider('2026-12-28'),
        (_, _) {},
      );
      final weekSub = container.listen(
        weeklySchedulesProvider(DateTime(2026, 12, 26)),
        (_, _) {},
      );
      final settingsSub = container.listen(
        notificationSettingsProvider,
        (_, _) {},
      );

      await repo.upsertBlock(
        '2026-12-28',
        StudyBlock(
          id: 'rp1',
          subjectTitle: 'عربی',
          startMinutes: 480,
          endMinutes: 540,
        ),
      );
      await repo.toggleNotificationFlag(NotificationToggle.dailySummary, false);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(
        container.read(dailyScheduleProvider('2026-12-28')).value?.blocks.single.id,
        'rp1',
      );
      expect(
        container
            .read(weeklySchedulesProvider(DateTime(2026, 12, 26)))
            .value
            ?.map((s) => s.id),
        ['2026-12-28'],
      );
      expect(
        container.read(notificationSettingsProvider).value?.dailySummaryEnabled,
        isFalse,
      );

      scheduleSub.close();
      weekSub.close();
      settingsSub.close();
    });
  });

  group('Defensive adapter schema evolution & corrupt payloads', () {
    test('handles empty, missing, unknown, null, wrong-typed, and truncated binary payloads', () {
      final registry = TypeRegistryImpl();
      registry
        ..registerAdapter(ScheduleColumnAdapter())
        ..registerAdapter(StudyBlockAdapter())
        ..registerAdapter(DailyScheduleAdapter())
        ..registerAdapter(NotificationSettingsAdapter());

      // 1. Empty payload defaults safely.
      final emptyReader = BinaryReaderImpl(
        BinaryWriterImpl(registry).toBytes(),
        registry,
      );
      expect(StudyBlockAdapter().read(emptyReader).id, '');
      expect(
        DailyScheduleAdapter()
            .read(
              BinaryReaderImpl(BinaryWriterImpl(registry).toBytes(), registry),
            )
            .dynamicColumns,
        DailySchedule.defaultKonkoorColumns,
      );
      expect(
        NotificationSettingsAdapter().read(
          BinaryReaderImpl(BinaryWriterImpl(registry).toBytes(), registry),
        ),
        const NotificationSettings(),
      );

      // 2. Partial legacy payload + unknown future field ID 99.
      final blockWriter = BinaryWriterImpl(registry)
        ..writeByte(3)
        ..writeByte(1)
        ..write('legacy-1')
        ..writeByte(99)
        ..write('future-value')
        ..writeByte(2)
        ..write('ادبیات قدیمی');
      final legacyBlock = StudyBlockAdapter().read(
        BinaryReaderImpl(blockWriter.toBytes(), registry),
      );
      expect(legacyBlock.id, 'legacy-1');
      expect(legacyBlock.subjectTitle, 'ادبیات قدیمی');
      expect(legacyBlock.columnId, kColumnTimeSlotId);
      expect(legacyBlock.customTags, isEmpty);

      // 3. Wrong-typed / null fields and out-of-range ints.
      final settingsWriter = BinaryWriterImpl(registry)
        ..writeByte(6)
        ..writeByte(1)
        ..write('not-a-bool')
        ..writeByte(7)
        ..write(9999)
        ..writeByte(11)
        ..write(-5)
        ..writeByte(14)
        ..write(2000)
        ..writeByte(15)
        ..write(5000)
        ..writeByte(16)
        ..write(null);
      final clamped = NotificationSettingsAdapter().read(
        BinaryReaderImpl(settingsWriter.toBytes(), registry),
      );
      expect(clamped.studyBlockRemindersEnabled, isTrue);
      expect(clamped.reminderMinutesBefore, 180);
      expect(clamped.dailySummaryHour, 0);
      expect(clamped.quietStartMinutes, 1439);
      expect(clamped.quietEndMinutes, 1440);
      expect(clamped.updatedAt, isNull);

      // 4. Truncated trailing payload keeps valid earlier fields.
      final truncatedWriter = BinaryWriterImpl(registry)
        ..writeByte(4)
        ..writeByte(1)
        ..write('keep-me')
        ..writeByte(2)
        ..write('هندسه')
        ..writeByte(3); // missing value bytes
      final recovered = StudyBlockAdapter().read(
        BinaryReaderImpl(truncatedWriter.toBytes(), registry),
      );
      expect(recovered.id, 'keep-me');
      expect(recovered.subjectTitle, 'هندسه');
      expect(recovered.startMinutes, 0);
      expect(recovered.endMinutes, 60);

      // 5. Unknown enum value in ScheduleColumn falls back to custom.
      final colWriter = BinaryWriterImpl(registry)
        ..writeByte(3)
        ..writeByte(1)
        ..write('col-x')
        ..writeByte(3)
        ..write('brand_new_future_type')
        ..writeByte(6)
        ..write(null);
      final col = ScheduleColumnAdapter().read(
        BinaryReaderImpl(colWriter.toBytes(), registry),
      );
      expect(col.id, 'col-x');
      expect(col.type, ScheduleColumnType.custom);
      expect(col.isVisible, isTrue);

      // 6. Corrupt DailySchedule blocks/columns fall back gracefully.
      final dsWriter = BinaryWriterImpl(registry)
        ..writeByte(4)
        ..writeByte(1)
        ..write('2026-12-28')
        ..writeByte(3)
        ..write('not-a-list')
        ..writeByte(4)
        ..write(<dynamic>['bad-item', null])
        ..writeByte(5)
        ..write('not-a-bool');
      final corruptDs = DailyScheduleAdapter().read(
        BinaryReaderImpl(dsWriter.toBytes(), registry),
      );
      expect(corruptDs.id, '2026-12-28');
      expect(corruptDs.date, DateTime(2026, 12, 28));
      expect(corruptDs.dynamicColumns, DailySchedule.defaultKonkoorColumns);
      expect(corruptDs.blocks, isEmpty);
      expect(corruptDs.isHoliday, isFalse);
    });

    test('isolates unknown future fields and corrupt fields in length-prefixed nested objects', () {
      final registry = TypeRegistryImpl()
        ..registerAdapter(ScheduleColumnAdapter())
        ..registerAdapter(StudyBlockAdapter())
        ..registerAdapter(DailyScheduleAdapter())
        ..registerAdapter(NotificationSettingsAdapter());

      Uint8List encodeField(int key, Uint8List value) {
        final b = BytesBuilder(copy: false)
          ..addByte(key)
          ..add((ByteData(4)..setUint32(0, value.length, Endian.little)).buffer.asUint8List())
          ..add(value);
        return b.takeBytes();
      }

      Uint8List encodeStr(String s) {
        final raw = utf8.encode(s);
        final b = BytesBuilder(copy: false)
          ..addByte(3)
          ..add((ByteData(4)..setUint32(0, raw.length, Endian.little)).buffer.asUint8List())
          ..add(raw);
        return b.takeBytes();
      }

      Uint8List encodeObj(List<Uint8List> fields) {
        final b = BytesBuilder(copy: false)
          ..addByte(0xFF)
          ..addByte(fields.length);
        for (final f in fields) {
          b.add(f);
        }
        return b.takeBytes();
      }

      Uint8List encodeObjList(List<Uint8List> objs) {
        final b = BytesBuilder(copy: false)
          ..addByte(5)
          ..add((ByteData(4)..setUint32(0, objs.length, Endian.little)).buffer.asUint8List());
        for (final obj in objs) {
          b
            ..add((ByteData(4)..setUint32(0, obj.length, Endian.little)).buffer.asUint8List())
            ..add(obj);
        }
        return b.takeBytes();
      }

      // First StudyBlock has unknown field 99 with arbitrary future bytes
      // (including byte 200) and a corrupt startMinutes field (truncated number).
      final b1 = encodeObj(<Uint8List>[
        encodeField(1, encodeStr('b1')),
        encodeField(99, Uint8List.fromList(<int>[200, 1, 2, 3, 255])),
        encodeField(3, Uint8List.fromList(<int>[2, 1])), // truncated float64
        encodeField(2, encodeStr('Math')),
      ]);
      final b2 = encodeObj(<Uint8List>[
        encodeField(1, encodeStr('b2')),
        encodeField(2, encodeStr('Physics')),
      ]);
      final dsBytes = encodeObj(<Uint8List>[
        encodeField(1, encodeStr('2026-12-28')),
        encodeField(2, encodeStr('2026-12-28')),
        encodeField(4, encodeObjList(<Uint8List>[b1, b2])),
        encodeField(3, encodeObjList(<Uint8List>[Uint8List.fromList(<int>[0x00])])),
      ]);

      final decoded = DailyScheduleAdapter().read(
        BinaryReaderImpl(dsBytes, registry),
      );
      expect(decoded.blocks.length, 2);
      expect(decoded.blocks[0].id, 'b1');
      expect(decoded.blocks[0].subjectTitle, 'Math');
      expect(decoded.blocks[0].startMinutes, 0);
      expect(decoded.blocks[1].id, 'b2');
      expect(decoded.blocks[1].subjectTitle, 'Physics');
      // Non-empty corrupt dynamicColumns list falls back to defaults.
      expect(decoded.dynamicColumns, DailySchedule.defaultKonkoorColumns);

      // Confirm written StudyBlock uses the length-prefixed sentinel header.
      final out = BinaryWriterImpl(registry);
      StudyBlockAdapter().write(
        out,
        StudyBlock(
          id: 'hdr',
          subjectTitle: 'Biology',
          startMinutes: 60,
          endMinutes: 120,
        ),
      );
      expect(out.toBytes().first, 0xFF);
    });

    test('rejects invalid calendar dates, non-finite numbers, huge epochs, and non-string tags', () {
      // Invalid dates must not roll over via DateTime.tryParse.
      expect(DailySchedule.tryParseDate('2026-02-29'), isNull);
      expect(DailySchedule.tryParseDate('2026-13-01'), isNull);
      expect(DailySchedule.tryParseDate('2026-02-29T10:00:00'), isNull);
      expect(
        DailySchedule.tryParseDate('2026-12-28T23:30:00Z'),
        DateTime(2026, 12, 28),
      );
      expect(
        DailySchedule.fromJson({'id': '2026-02-29', 'date': '2026-02-29'}).dateIso,
        '1970-01-01',
      );
      expect(
        DailySchedule.fromJson({'id': '2026-13-01', 'date': '2026-13-01'}).dateIso,
        '1970-01-01',
      );

      // Non-finite numbers and out-of-range epoch timestamps never crash.
      final block = StudyBlock.fromJson({
        'id': 'safe',
        'startMinutes': double.nan,
        'endMinutes': double.infinity,
        'updatedAt': 99999999999999999,
        'customTags': [
          {'a': 1},
          [2],
          null,
          'valid-tag',
        ],
      });
      expect(block.startMinutes, 0);
      expect(block.endMinutes, 60);
      expect(block.updatedAt, isNull);
      expect(block.customTags, ['valid-tag']);

      final column = ScheduleColumn.fromJson({
        'id': 'c1',
        'order': double.infinity,
      });
      expect(column.order, 0);

      final schedule = DailySchedule.fromJson({
        'id': '2026-12-28',
        'date': 99999999999999999,
        'updatedAt': double.nan,
        'dynamicColumns': ['bad', null],
      });
      expect(schedule.dateIso, '2026-12-28');
      expect(schedule.updatedAt, isNull);
      expect(schedule.dynamicColumns, DailySchedule.defaultKonkoorColumns);

      final settings = NotificationSettings.fromJson({
        'reminderMinutesBefore': double.nan,
        'shortBreakMinutes': double.infinity,
        'updatedAt': 99999999999999999,
      });
      expect(settings.reminderMinutesBefore, 10);
      expect(settings.shortBreakMinutes, 10);
      expect(settings.updatedAt, isNull);

      final registry = TypeRegistryImpl()
        ..registerAdapter(StudyBlockAdapter())
        ..registerAdapter(NotificationSettingsAdapter())
        ..registerAdapter(DailyScheduleAdapter());
      final nanBlock = BinaryWriterImpl(registry)
        ..writeByte(3)
        ..writeByte(1)
        ..write('nan-b')
        ..writeByte(3)
        ..write(double.nan)
        ..writeByte(11)
        ..write(99999999999999999);
      final readNanBlock = StudyBlockAdapter().read(
        BinaryReaderImpl(nanBlock.toBytes(), registry),
      );
      expect(readNanBlock.startMinutes, 0);
      expect(readNanBlock.updatedAt, isNull);

      final badDateDs = BinaryWriterImpl(registry)
        ..writeByte(2)
        ..writeByte(1)
        ..write('2026-02-29')
        ..writeByte(2)
        ..write('2026-02-29');
      expect(
        DailyScheduleAdapter()
            .read(BinaryReaderImpl(badDateDs.toBytes(), registry))
            .dateIso,
        '1970-01-01',
      );
    });

    test('guards path mismatch, partial open leaks, invalidation race, import safety, and disk recovery', () async {
      final secondDir = await Directory.systemTemp.createTemp(
        'konkoor_hive_second_',
      );
      try {
        // 1. Opening a different path while already open throws without wiping.
        final dbA = await KonkoorDatabase.openAtPath(tempDir.path);
        final repoA = KonkoorPlannerRepository(dbA);
        await repoA.upsertSchedule(DailySchedule(date: DateTime(2026, 12, 28)));
        await expectLater(
          () => KonkoorDatabase.openAtPath(secondDir.path),
          throwsStateError,
        );
        expect(repoA.getSchedule('2026-12-28'), isNotNull);

        // 2. Single clock read and empty-ID guards.
        var tick = 0;
        final clockedRepo = KonkoorPlannerRepository(
          dbA,
          clock: () => DateTime(2026, 12, 28, 10, 0, 0, tick++),
        );
        final saved = await clockedRepo.upsertBlock(
          '2026-12-28',
          StudyBlock(
            id: 'clk-1',
            subjectTitle: 'زیست',
            startMinutes: 60,
            endMinutes: 120,
          ),
        );
        expect(saved.blocks.single.updatedAt, saved.updatedAt);
        await expectLater(
          () => clockedRepo.upsertBlock(
            '2026-12-28',
            StudyBlock(
              id: '   ',
              subjectTitle: 'بد',
              startMinutes: 60,
              endMinutes: 120,
            ),
          ),
          throwsArgumentError,
        );
        await expectLater(
          () => clockedRepo.upsertColumn(
            '2026-12-28',
            const ScheduleColumn(
              id: ' ',
              title: 'بد',
              type: ScheduleColumnType.custom,
            ),
          ),
          throwsArgumentError,
        );

        // 3. Safe importJson behavior on corrupt/partial payloads.
        await repoA.saveNotificationSettings(
          const NotificationSettings(soundEnabled: false),
        );
        await repoA.importJson({
          'dailySchedules': [
            {'blocks': <dynamic>[]},
          ],
        }, replaceExisting: false);
        expect(repoA.getSchedule('1970-01-01'), isNull);
        await repoA.importJson({
          'dailySchedules': 'not-a-list',
        }, replaceExisting: true);
        expect(repoA.getSchedule('2026-12-28'), isNotNull);
        await repoA.importJson({
          'dailySchedules': <dynamic>[],
          'notificationSettings': null,
        }, replaceExisting: true);
        expect(repoA.getAllSchedules(), isEmpty);
        expect(repoA.getNotificationSettings().soundEnabled, isTrue);

        // 4. Pause/resume and close completion on watchSchedule.
        final events = <DailySchedule?>[];
        var streamDone = false;
        final sub = repoA
            .watchSchedule('2026-12-28')
            .listen(events.add, onDone: () => streamDone = true);
        await Future<void>.delayed(Duration.zero);
        sub.pause();
        await repoA.upsertSchedule(DailySchedule(date: DateTime(2026, 12, 28)));
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(events.length, 1);
        sub.resume();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(events.length, 2);
        await dbA.close();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(streamDone, isTrue);
        await sub.cancel().timeout(const Duration(seconds: 2));

        // 5. Trailing garbage in .hive file recovers valid frames on reopen.
        final hiveFile = File(
          '${tempDir.path}${Platform.pathSeparator}${KonkoorDatabase.dailySchedulesBoxName}.hive',
        );
        final originalBytes = await hiveFile.readAsBytes();
        await hiveFile.writeAsBytes([...originalBytes, 0xDE, 0xAD, 0xBE]);
        final recoveredDb = await KonkoorDatabase.openAtPath(tempDir.path);
        expect(
          KonkoorPlannerRepository(recoveredDb).getSchedule('2026-12-28'),
          isNotNull,
        );
        await recoveredDb.close();

        // 6. Partial open failure does not leak dailySchedulesBox open.
        final wrong = await Hive.openBox<String>(
          KonkoorDatabase.notificationSettingsBoxName,
          path: secondDir.path,
        );
        await expectLater(
          () => KonkoorDatabase.openAtPath(secondDir.path),
          throwsA(isA<HiveError>()),
        );
        expect(
          Hive.isBoxOpen(KonkoorDatabase.dailySchedulesBoxName),
          isFalse,
        );
        await wrong.close();

        // 7. Riverpod invalidation waits for previous close before reopening.
        final container = ProviderContainer(
          overrides: [
            konkoorDatabaseProvider.overrideWith((ref) async {
              final db = await KonkoorDatabase.openAtPath(secondDir.path);
              ref.onDispose(() {
                db.close();
              });
              return db;
            }),
          ],
        );
        final firstDb = await container.read(konkoorDatabaseProvider.future);
        await KonkoorPlannerRepository(
          firstDb,
        ).upsertSchedule(DailySchedule(date: DateTime(2026, 12, 28)));
        container.invalidate(konkoorDatabaseProvider);
        final secondDb = await container.read(konkoorDatabaseProvider.future);
        expect(firstDb.isOpen, isFalse);
        expect(secondDb.isOpen, isTrue);
        expect(
          KonkoorPlannerRepository(secondDb).getSchedule('2026-12-28'),
          isNotNull,
        );
        container.dispose();
        await secondDb.close();
      } finally {
        await Hive.close();
        if (secondDir.existsSync()) {
          await secondDir.delete(recursive: true);
        }
      }
    });
  });
}
