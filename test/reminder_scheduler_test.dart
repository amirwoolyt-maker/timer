import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:rahyar/core/notifications/planner_notification_service.dart';
import 'package:rahyar/core/notifications/planner_reminder_coordinator.dart';
import 'package:rahyar/core/notifications/reminder_schedule_calculator.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/data/konkoor_db/konkoor_db.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/cloud_sync_service.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:timezone/timezone.dart' as tz;

class _ScheduledCall {
  _ScheduledCall({
    required this.reminder,
    required this.scheduledDate,
    required this.channel,
    required this.scheduleMode,
  });

  final PlannedReminder reminder;
  final tz.TZDateTime scheduledDate;
  final PlannerChannelVariant channel;
  final AndroidScheduleMode scheduleMode;
}

class _FakePlannerBackend implements PlannerNotificationBackend {
  _FakePlannerBackend({
    this.notificationsEnabled = true,
    this.exactAllowed = true,
    this.launchPayload,
  });

  @override
  bool isSupported = true;
  bool? notificationsEnabled;
  bool? exactAllowed;
  String? timezoneIdentifier = 'Asia/Tehran';
  bool throwOnTimezone = false;
  String? launchPayload;
  bool throwExactOnceOnSchedule = false;
  bool throwTransientOnceOnSchedule = false;
  Completer<void>? scheduleGate;
  Completer<void>? initGate;

  int initializeCalls = 0;
  int ensureChannelsCalls = 0;
  int launchPayloadLookups = 0;
  int timezoneLookups = 0;
  int pendingLookups = 0;
  final List<_ScheduledCall> scheduleCalls = <_ScheduledCall>[];
  final List<int> cancelCalls = <int>[];
  final Map<int, PendingNotificationItem> pending =
      <int, PendingNotificationItem>{};

  void Function(String? payload)? _onTap;

  void simulateTap(String? payload) => _onTap?.call(payload);

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    initializeCalls++;
    if (initGate != null) {
      await initGate!.future;
    }
    _onTap = onNotificationTap;
  }

  @override
  Future<String?> getLaunchPayload() async {
    launchPayloadLookups++;
    return launchPayload;
  }

  @override
  Future<String?> getLocalTimezoneIdentifier() async {
    timezoneLookups++;
    if (throwOnTimezone) throw Exception('tz unavailable');
    return timezoneIdentifier;
  }

  @override
  Future<void> ensureChannels() async {
    ensureChannelsCalls++;
  }

  @override
  Future<bool?> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool?> canScheduleExactNotifications() async => exactAllowed;

  @override
  Future<List<PendingNotificationItem>> pendingNotifications() async {
    pendingLookups++;
    return pending.values.toList();
  }

  @override
  Future<void> zonedSchedule({
    required PlannedReminder reminder,
    required tz.TZDateTime scheduledDate,
    required PlannerChannelVariant channel,
    required AndroidScheduleMode scheduleMode,
  }) async {
    if (scheduleGate != null) {
      await scheduleGate!.future;
    }
    if (throwExactOnceOnSchedule &&
        scheduleMode != AndroidScheduleMode.inexactAllowWhileIdle) {
      throwExactOnceOnSchedule = false;
      throw PlatformException(
        code: 'exact_alarms_not_permitted',
        message: 'Exact alarms revoked',
      );
    }
    if (throwTransientOnceOnSchedule) {
      throwTransientOnceOnSchedule = false;
      throw PlatformException(
        code: 'temporary_failure',
        message: 'Alarm service busy',
      );
    }
    scheduleCalls.add(
      _ScheduledCall(
        reminder: reminder,
        scheduledDate: scheduledDate,
        channel: channel,
        scheduleMode: scheduleMode,
      ),
    );
    pending[reminder.id] = PendingNotificationItem(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      payload: reminder.payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelCalls.add(id);
    pending.remove(id);
  }
}

Future<void> _waitUntil(bool Function() done, {int maxTries = 120}) async {
  for (var i = 0; i < maxTries && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  expect(done(), isTrue, reason: 'Timed out waiting for async condition.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ReminderScheduleCalculator', () {
    test('projects recurring weekly templates and matches shared helper', () {
      final pastSat = DateTime(2026, 12, 19); // Saturday
      final nextSat = DateTime(2026, 12, 26); // Saturday
      final futureSat = DateTime(2027, 1, 2); // Saturday
      final schedules = [
        DailySchedule(
          date: pastSat,
          repeatWeekly: true,
          blocks: [
            StudyBlock(
              id: 'b-math',
              subjectTitle: 'ریاضی',
              startMinutes: 8 * 60,
              endMinutes: 10 * 60,
            ),
          ],
        ),
        DailySchedule(
          date: futureSat,
          repeatWeekly: true,
          blocks: [
            StudyBlock(
              id: 'b-future',
              subjectTitle: 'شیمی',
              startMinutes: 8 * 60,
              endMinutes: 10 * 60,
            ),
          ],
        ),
      ];

      expect(
        findRecurringScheduleTemplate(
          schedules,
          nextSat,
          plannerJalaliDayIndex(nextSat),
        )?.id,
        '2026-12-19',
      );
      expect(
        findRecurringScheduleTemplate(
          [schedules.last],
          pastSat,
          plannerJalaliDayIndex(pastSat),
        )?.id,
        '2027-01-02',
      );

      final reminders = ReminderScheduleCalculator.calculate(
        allSchedules: schedules,
        blockExceptions: const {},
        settings: const NotificationSettings(
          reminderMinutesBefore: 0,
          breakRemindersEnabled: false,
          dailySummaryEnabled: false,
        ),
        now: DateTime(2026, 12, 26, 7, 0),
        horizonDays: 1,
      );
      expect(reminders, hasLength(1));
      expect(reminders.single.kind, PlannedReminderKind.studyBlockStart);
      expect(reminders.single.scheduledAt, DateTime(2026, 12, 26, 8, 0));
      expect(reminders.single.blockId, 'b-math');
      expect(reminders.single.dateIso, '2026-12-26');
    });

    test(
      'skips holidays, block exceptions, completed blocks, full-day 0..1439 and 0..1440, and past times',
      () {
        final today = DateTime(2026, 12, 29);
        final tomorrow = DateTime(2026, 12, 30);
        final schedules = [
          DailySchedule(
            date: today,
            blocks: [
              StudyBlock(
                id: 'past',
                subjectTitle: 'گذشته',
                startMinutes: 7 * 60,
                endMinutes: 8 * 60,
              ),
              StudyBlock(
                id: 'done',
                subjectTitle: 'انجام‌شده',
                startMinutes: 9 * 60,
                endMinutes: 10 * 60,
                isCompleted: true,
              ),
              StudyBlock(
                id: 'excepted',
                subjectTitle: 'مستثنی',
                startMinutes: 10 * 60,
                endMinutes: 11 * 60,
              ),
              StudyBlock(
                id: 'drift-full-day',
                subjectTitle: 'تمام‌روز ۲۳:۵۹',
                startMinutes: 0,
                endMinutes: 1439,
              ),
              StudyBlock(
                id: 'hive-full-day',
                subjectTitle: 'تمام‌روز ۲۴:۰۰',
                startMinutes: 0,
                endMinutes: 1440,
              ),
              StudyBlock(
                id: 'active',
                subjectTitle: 'زیست‌شناسی',
                startMinutes: 12 * 60,
                endMinutes: 13 * 60,
              ),
            ],
          ),
          DailySchedule(
            date: tomorrow,
            isHoliday: true,
            exceptionReason: 'تعطیل رسمی',
            blocks: [
              StudyBlock(
                id: 'holiday-block',
                subjectTitle: 'فیزیک',
                startMinutes: 9 * 60,
                endMinutes: 11 * 60,
              ),
            ],
          ),
        ];

        final reminders = ReminderScheduleCalculator.calculate(
          allSchedules: schedules,
          blockExceptions: {
            '2026-12-29': {'excepted': 'لغو امروز'},
          },
          settings: const NotificationSettings(
            reminderMinutesBefore: 10,
            breakRemindersEnabled: false,
            dailySummaryEnabled: false,
          ),
          now: DateTime(2026, 12, 29, 8, 0),
          horizonDays: 2,
        );

        expect(reminders.map((r) => r.blockId).toList(), ['active']);
        expect(reminders.single.scheduledAt, DateTime(2026, 12, 29, 11, 50));
      },
    );

    test('supports lead=0 and overnight/same-day quiet hours skipping', () {
      final today = DateTime(2026, 12, 29);
      final nextDay = DateTime(2026, 12, 30);
      final schedules = [
        DailySchedule(
          date: today,
          blocks: [
            StudyBlock(
              id: 'morning-quiet',
              subjectTitle: 'صبح خیلی زود',
              startMinutes: 6 * 60 + 30,
              endMinutes: 7 * 60 + 30,
            ),
            StudyBlock(
              id: 'day-ok',
              subjectTitle: 'ریاضی',
              startMinutes: 8 * 60,
              endMinutes: 9 * 60,
            ),
            StudyBlock(
              id: 'late-quiet',
              subjectTitle: 'شب دیر',
              startMinutes: 23 * 60 + 30,
              endMinutes: 23 * 60 + 55,
            ),
          ],
        ),
        DailySchedule(
          date: nextDay,
          blocks: [
            StudyBlock(
              id: 'midnight-cross',
              subjectTitle: 'شروع بامداد',
              startMinutes: 0 * 60 + 5,
              endMinutes: 0 * 60 + 50,
            ),
          ],
        ),
      ];

      final overnight = ReminderScheduleCalculator.calculate(
        allSchedules: schedules,
        blockExceptions: const {},
        settings: const NotificationSettings(
          reminderMinutesBefore: 10,
          breakRemindersEnabled: false,
          dailySummaryEnabled: false,
          quietHoursEnabled: true,
          quietStartMinutes: 23 * 60,
          quietEndMinutes: 7 * 60,
        ),
        now: DateTime(2026, 12, 29, 5, 0),
        horizonDays: 2,
      );
      expect(overnight.map((r) => r.blockId).toList(), ['day-ok']);

      final sameDay = ReminderScheduleCalculator.calculate(
        allSchedules: [
          DailySchedule(
            date: today,
            blocks: [
              StudyBlock(
                id: 'inside',
                subjectTitle: 'داخل سکوت',
                startMinutes: 13 * 60,
                endMinutes: 14 * 60,
              ),
              StudyBlock(
                id: 'boundary-end',
                subjectTitle: 'دقیقاً پایان سکوت',
                startMinutes: 15 * 60,
                endMinutes: 16 * 60,
              ),
            ],
          ),
        ],
        blockExceptions: const {},
        settings: const NotificationSettings(
          reminderMinutesBefore: 0,
          breakRemindersEnabled: false,
          dailySummaryEnabled: false,
          quietHoursEnabled: true,
          quietStartMinutes: 13 * 60,
          quietEndMinutes: 15 * 60,
        ),
        now: DateTime(2026, 12, 29, 10, 0),
        horizonDays: 1,
      );
      expect(sameDay.map((r) => r.blockId).toList(), ['boundary-end']);
      expect(sameDay.single.scheduledAt, DateTime(2026, 12, 29, 15, 0));
    });

    test(
      'breakRemindersEnabled controls rest blocks and auto-derived short/long breaks independently',
      () {
        final today = DateTime(2026, 12, 29);
        final schedule = DailySchedule(
          date: today,
          blocks: [
            StudyBlock(
              id: 's1',
              subjectTitle: 'درس ۱',
              startMinutes: 8 * 60,
              endMinutes: 9 * 60,
            ),
            StudyBlock(
              id: 'rest-explicit',
              subjectTitle: 'چای و استراحت',
              startMinutes: 9 * 60,
              endMinutes: 9 * 60 + 15,
              iconKey: 'rest',
            ),
            StudyBlock(
              id: 's2',
              subjectTitle: 'درس ۲',
              startMinutes: 10 * 60,
              endMinutes: 11 * 60,
            ),
            StudyBlock(
              id: 's3',
              subjectTitle: 'درس ۳',
              startMinutes: 12 * 60,
              endMinutes: 13 * 60,
            ),
            StudyBlock(
              id: 's4',
              subjectTitle: 'درس ۴',
              startMinutes: 14 * 60,
              endMinutes: 15 * 60,
            ),
          ],
        );

        final breaksOnly = ReminderScheduleCalculator.calculate(
          allSchedules: [schedule],
          blockExceptions: const {},
          settings: const NotificationSettings(
            studyBlockRemindersEnabled: false,
            breakRemindersEnabled: true,
            dailySummaryEnabled: false,
            reminderMinutesBefore: 0,
            shortBreakMinutes: 10,
            longBreakMinutes: 25,
            sessionsBeforeLongBreak: 4,
          ),
          now: DateTime(2026, 12, 29, 7, 0),
          horizonDays: 1,
          english: true,
        );

        // s1 ends right where rest-explicit begins, so auto-break for s1 is suppressed.
        expect(breaksOnly.map((r) => '${r.kind.name}:${r.blockId}').toList(), [
          'restBlockStart:rest-explicit',
          'breakAfterStudy:s2',
          'breakAfterStudy:s3',
          'breakAfterStudy:s4',
        ]);
        expect(breaksOnly[1].title, contains('short break (10 min)'));
        expect(breaksOnly[2].title, contains('short break (10 min)'));
        expect(breaksOnly[3].title, contains('long break (25 min)'));
      },
    );

    test('dailySummary respects time and summarizes today/tomorrow', () {
      final today = DateTime(2026, 12, 29);
      final tomorrow = DateTime(2026, 12, 30);
      final reminders = ReminderScheduleCalculator.calculate(
        allSchedules: [
          DailySchedule(
            date: today,
            blocks: [
              StudyBlock(
                id: 't1',
                subjectTitle: 'ادبیات',
                startMinutes: 9 * 60,
                endMinutes: 10 * 60,
                isCompleted: true,
              ),
              StudyBlock(
                id: 't2',
                subjectTitle: 'زبان',
                startMinutes: 11 * 60,
                endMinutes: 12 * 60,
              ),
            ],
          ),
          DailySchedule(
            date: tomorrow,
            blocks: [
              StudyBlock(
                id: 'n1',
                subjectTitle: 'شیمی',
                startMinutes: 8 * 60,
                endMinutes: 10 * 60,
              ),
            ],
          ),
        ],
        blockExceptions: const {},
        settings: const NotificationSettings(
          studyBlockRemindersEnabled: false,
          breakRemindersEnabled: false,
          dailySummaryEnabled: true,
          dailySummaryHour: 21,
          dailySummaryMinute: 30,
        ),
        now: DateTime(2026, 12, 29, 7, 0),
        horizonDays: 2,
        english: true,
      );

      expect(reminders, hasLength(2));
      expect(reminders.first.kind, PlannedReminderKind.dailySummary);
      expect(reminders.first.scheduledAt, DateTime(2026, 12, 29, 21, 30));
      expect(reminders.first.body, contains('1/2 done'));
      expect(reminders.first.body, contains('Tomorrow: 1 planned'));
    });

    test('skips dailySummary when planner has no blocks or holidays', () {
      final reminders = ReminderScheduleCalculator.calculate(
        allSchedules: const [],
        blockExceptions: const {},
        settings: const NotificationSettings(dailySummaryEnabled: true),
        now: DateTime(2026, 12, 29, 7, 0),
        horizonDays: 7,
      );
      expect(reminders, isEmpty);

      final emptyDayOnly = ReminderScheduleCalculator.calculate(
        allSchedules: [DailySchedule(date: DateTime(2026, 12, 29))],
        blockExceptions: const {},
        settings: const NotificationSettings(dailySummaryEnabled: true),
        now: DateTime(2026, 12, 29, 7, 0),
        horizonDays: 7,
      );
      expect(emptyDayOnly, isEmpty);
    });

    test('caps total items at 400 with unique IDs inside 700000..799999', () {
      final base = DateTime(2026, 12, 29);
      final schedules = List<DailySchedule>.generate(7, (day) {
        final date = DateTime(base.year, base.month, base.day + day);
        return DailySchedule(
          date: date,
          blocks: List<StudyBlock>.generate(
            40,
            (i) => StudyBlock(
              id: 'blk-$day-$i',
              subjectTitle: 'درس $i',
              startMinutes: 60 + i * 20,
              endMinutes: 75 + i * 20,
            ),
          ),
        );
      });

      final reminders = ReminderScheduleCalculator.calculate(
        allSchedules: schedules,
        blockExceptions: const {},
        settings: const NotificationSettings(
          studyBlockRemindersEnabled: true,
          breakRemindersEnabled: true,
          dailySummaryEnabled: true,
          reminderMinutesBefore: 0,
        ),
        now: DateTime(2026, 12, 29, 0, 0),
      );

      expect(reminders.length, 400);
      final ids = <int>{};
      for (final r in reminders) {
        expect(ReminderScheduleCalculator.isManagedId(r.id), isTrue);
        expect(r.id, greaterThanOrEqualTo(700000));
        expect(r.id, lessThanOrEqualTo(799999));
        expect(ids.add(r.id), isTrue, reason: 'Duplicate ID ${r.id}');
      }
      expect(PlannerNotificationPayload.tryParse(reminders.first.payload), isNotNull);
      expect(PlannerNotificationPayload.tryParse('rahyar://other?x=1'), isNull);
    });
  });

  group('PlannerNotificationService', () {
    test(
      'creates channel variants, diffs cleanly, and never touches native IDs',
      () async {
        final backend = _FakePlannerBackend();
        backend.pending[501] = const PendingNotificationItem(id: 501, title: 'Alarm');
        backend.pending[502] = const PendingNotificationItem(id: 502, title: 'Timer');
        backend.pending[503] = const PendingNotificationItem(id: 503, title: 'Done');
        backend.pending[123456] = const PendingNotificationItem(id: 123456, title: 'Task');
        backend.pending[700555] = const PendingNotificationItem(id: 700555, title: 'Stale');

        final now = DateTime(2026, 12, 29, 7, 0);
        final service = PlannerNotificationService(
          backend: backend,
          clock: () => now,
        );
        addTearDown(service.dispose);

        final r1 = PlannedReminder(
          id: 700010,
          kind: PlannedReminderKind.studyBlockStart,
          scheduledAt: DateTime(2026, 12, 29, 8, 0),
          title: 'شروع ریاضی',
          body: '۰۸:۰۰ تا ۱۰:۰۰',
          payload: 'rahyar://weeklyMap?date=2026-12-29&kind=studyBlockStart',
          dateIso: '2026-12-29',
          blockId: 'math',
        );

        final s1 = await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(
            soundEnabled: true,
            vibrationEnabled: false,
          ),
        );
        expect(s1.status, PlannerNotificationStatus.synced);
        expect(s1.scheduledCount, 1);
        expect(backend.ensureChannelsCalls, 1);
        expect(backend.scheduleCalls.single.channel.id, 'rahyar_planner_s1_v0');
        expect(
          backend.scheduleCalls.single.scheduleMode,
          AndroidScheduleMode.exactAllowWhileIdle,
        );
        expect(backend.cancelCalls, [700555]);
        expect(backend.pending.keys, containsAll([501, 502, 503, 123456, 700010]));

        // Reconciling identical state is a true diff no-op.
        final s2 = await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(
            soundEnabled: true,
            vibrationEnabled: false,
          ),
        );
        expect(s2.status, PlannerNotificationStatus.synced);
        expect(backend.scheduleCalls, hasLength(1));

        // Changing sound/vibration swaps channel variant and reschedules.
        await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(
            soundEnabled: false,
            vibrationEnabled: true,
          ),
        );
        expect(backend.scheduleCalls, hasLength(2));
        expect(backend.scheduleCalls.last.channel.id, 'rahyar_planner_s0_v1');

        // Account switch cancelAllManaged cancels only managed IDs.
        await service.cancelAllManaged();
        expect(backend.pending.keys.toSet(), {501, 502, 503, 123456});
      },
    );

    test(
      'reports permissionDenied and falls back to inexactAllowWhileIdle',
      () async {
        final backend = _FakePlannerBackend(
          notificationsEnabled: false,
          exactAllowed: false,
        );
        final now = DateTime(2026, 12, 29, 7, 0);
        final service = PlannerNotificationService(
          backend: backend,
          clock: () => now,
        );
        addTearDown(service.dispose);

        final r1 = PlannedReminder(
          id: 700011,
          kind: PlannedReminderKind.studyBlockStart,
          scheduledAt: DateTime(2026, 12, 29, 9, 0),
          title: 'شیمی',
          body: '۰۹:۰۰ تا ۱۰:۰۰',
          payload: 'rahyar://weeklyMap?date=2026-12-29&kind=studyBlockStart',
          dateIso: '2026-12-29',
        );

        final denied = await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(),
        );
        expect(denied.status, PlannerNotificationStatus.permissionDenied);
        expect(backend.scheduleCalls, isEmpty);

        // Existing managed IDs are cancelled when permission is revoked, leaving native IDs untouched.
        backend.pending[501] = const PendingNotificationItem(id: 501);
        backend.pending[700099] = const PendingNotificationItem(id: 700099);
        final deniedWithStale = await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(),
        );
        expect(deniedWithStale.status, PlannerNotificationStatus.permissionDenied);
        expect(deniedWithStale.scheduledCount, 0);
        expect(backend.pending.keys.toSet(), {501});
        expect(backend.cancelCalls, contains(700099));

        // Permission granted, exact alarms still denied -> inexact fallback.
        backend.notificationsEnabled = true;
        backend.exactAllowed = false;
        final inexact = await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(),
        );
        expect(inexact.status, PlannerNotificationStatus.syncedInexact);
        expect(inexact.scheduledCount, 1);
        expect(
          backend.scheduleCalls.single.scheduleMode,
          AndroidScheduleMode.inexactAllowWhileIdle,
        );

        // Exact reported true, platform throws exact_alarms_not_permitted once -> retries inexact.
        backend.exactAllowed = true;
        backend.throwExactOnceOnSchedule = true;
        final r2 = PlannedReminder(
          id: 700012,
          kind: PlannedReminderKind.studyBlockStart,
          scheduledAt: DateTime(2026, 12, 29, 10, 0),
          title: 'فیزیک',
          body: '۱۰:۰۰ تا ۱۱:۰۰',
          payload: 'rahyar://weeklyMap?date=2026-12-29&kind=studyBlockStart',
          dateIso: '2026-12-29',
        );
        final retried = await service.reconcile(
          desired: [r2],
          settings: const NotificationSettings(),
        );
        expect(retried.status, PlannerNotificationStatus.syncedInexact);
        expect(retried.exactAlarmsEnabled, isFalse);
        expect(
          backend.scheduleCalls.last.scheduleMode,
          AndroidScheduleMode.inexactAllowWhileIdle,
        );
      },
    );

    test(
      'handles launch payload, tap stream, timezone fallback, and account-switch race',
      () async {
        final backend = _FakePlannerBackend(
          launchPayload: 'rahyar://weeklyMap?date=2026-12-29&kind=dailySummary',
        )..throwOnTimezone = true;
        final now = DateTime(2026, 12, 29, 7, 0);
        final service = PlannerNotificationService(
          backend: backend,
          clock: () => now,
        );
        addTearDown(service.dispose);

        final taps = <String?>[];
        final sub = service.tappedPayloads.listen(taps.add);
        addTearDown(sub.cancel);

        expect(await service.ensureInitialized(), isTrue);
        expect(
          service.consumePendingLaunchPayload(),
          'rahyar://weeklyMap?date=2026-12-29&kind=dailySummary',
        );
        expect(service.consumePendingLaunchPayload(), isNull);

        backend.simulateTap('rahyar://other?x=1');
        backend.simulateTap('rahyar://weeklyMap?date=2026-12-29&kind=studyBlockStart');
        await Future<void>.delayed(Duration.zero);
        expect(taps, ['rahyar://weeklyMap?date=2026-12-29&kind=studyBlockStart']);

        // Generation guard cancels stale in-flight reconcile.
        final gate = Completer<void>();
        backend.scheduleGate = gate;
        final r1 = PlannedReminder(
          id: 700020,
          kind: PlannedReminderKind.studyBlockStart,
          scheduledAt: DateTime(2026, 12, 29, 8, 0),
          title: 'A',
          body: 'B',
          payload: 'rahyar://weeklyMap?date=2026-12-29',
          dateIso: '2026-12-29',
        );
        final r2 = PlannedReminder(
          id: 700021,
          kind: PlannedReminderKind.studyBlockStart,
          scheduledAt: DateTime(2026, 12, 29, 9, 0),
          title: 'C',
          body: 'D',
          payload: 'rahyar://weeklyMap?date=2026-12-29',
          dateIso: '2026-12-29',
        );
        final reconcileFuture = service.reconcile(
          desired: [r1, r2],
          settings: const NotificationSettings(),
        );
        await Future<void>.delayed(Duration.zero);
        final cancelFuture = service.cancelAllManaged();
        gate.complete();
        await Future.wait([reconcileFuture, cancelFuture]);
        expect(backend.scheduleCalls.map((c) => c.reminder.id), [700020]);
      },
    );

    test(
      'serializes concurrent ensureInitialized, reschedules on timezone change, and retries after transient PlatformException',
      () async {
        final initGate = Completer<void>();
        final backend = _FakePlannerBackend()..initGate = initGate;
        final now = DateTime(2026, 12, 29, 7, 0);
        final service = PlannerNotificationService(
          backend: backend,
          clock: () => now,
        );
        addTearDown(service.dispose);

        final f1 = service.ensureInitialized();
        final f2 = service.ensureInitialized(refreshTimezone: true);
        await Future<void>.delayed(Duration.zero);
        initGate.complete();
        expect(await Future.wait([f1, f2]), [true, true]);
        expect(backend.initializeCalls, 1);
        expect(backend.ensureChannelsCalls, 1);
        expect(backend.launchPayloadLookups, 1);

        final r1 = PlannedReminder(
          id: 700030,
          kind: PlannedReminderKind.studyBlockStart,
          scheduledAt: DateTime(2026, 12, 29, 10, 0),
          title: 'ریاضی',
          body: '۱۰:۰۰ تا ۱۱:۰۰',
          payload: 'rahyar://weeklyMap?date=2026-12-29',
          dateIso: '2026-12-29',
        );
        final first = await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(),
        );
        expect(first.scheduledCount, 1);
        expect(backend.scheduleCalls, hasLength(1));

        // Timezone change with identical wall-clock date must reschedule.
        backend.timezoneIdentifier = 'Europe/Berlin';
        final tzChanged = await service.reconcile(
          desired: [r1],
          settings: const NotificationSettings(),
          refreshTimezone: true,
        );
        expect(tzChanged.timezoneName, 'Europe/Berlin');
        expect(backend.scheduleCalls, hasLength(2));
        expect(backend.scheduleCalls.last.scheduledDate.location.name, 'Europe/Berlin');

        // Non-exact PlatformException clears cached signature so next reconcile retries.
        final r2 = PlannedReminder(
          id: 700031,
          kind: PlannedReminderKind.studyBlockStart,
          scheduledAt: DateTime(2026, 12, 29, 11, 0),
          title: 'فیزیک',
          body: '۱۱:۰۰ تا ۱۲:۰۰',
          payload: 'rahyar://weeklyMap?date=2026-12-29',
          dateIso: '2026-12-29',
        );
        backend.throwTransientOnceOnSchedule = true;
        final failedOnce = await service.reconcile(
          desired: [r1, r2],
          settings: const NotificationSettings(),
        );
        expect(failedOnce.scheduledCount, 1);
        final retried = await service.reconcile(
          desired: [r1, r2],
          settings: const NotificationSettings(),
        );
        expect(retried.scheduledCount, 2);
      },
    );
  });

  group('PlannerReminderCoordinator & Hive integration', () {
    late Directory tempDir;
    late KonkoorDatabase hiveDb;
    late _FakePlannerBackend backend;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('rahyar_notif_coord_');
      hiveDb = await KonkoorDatabase.openAtPath(tempDir.path, hive: Hive);
      backend = _FakePlannerBackend();
    });

    tearDown(() async {
      await hiveDb.close();
      await Hive.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('debounces clearAll() burst into a single reconcile', () async {
      final repo = KonkoorPlannerRepository(hiveDb);
      final now = DateTime.now();
      for (var i = 0; i < 6; i++) {
        await repo.upsertSchedule(
          DailySchedule(
            date: DateTime(now.year, now.month, now.day + i + 1),
            blocks: [
              StudyBlock(
                id: 'b-$i',
                subjectTitle: 'درس $i',
                startMinutes: 9 * 60,
                endMinutes: 10 * 60,
              ),
            ],
          ),
        );
      }
      await repo.saveNotificationSettings(
        const NotificationSettings(studyBlockRemindersEnabled: true),
      );

      final sqlDb = AppDatabase(NativeDatabase.memory());
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(sqlDb),
          konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
          plannerNotificationBackendProvider.overrideWithValue(backend),
          plannerReminderDebounceProvider.overrideWithValue(
            const Duration(milliseconds: 60),
          ),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await sqlDb.close();
      });

      container.read(plannerReminderCoordinatorProvider);
      await _waitUntil(() => backend.pendingLookups >= 1);
      final beforeLookups = backend.pendingLookups;

      await hiveDb.clearAll();
      await Future<void>.delayed(const Duration(milliseconds: 220));
      // clearAll emitted 6 + 1 + M events; debounce collapses them to 1 reconcile
      // and leaves zero phantom daily summaries.
      expect(backend.pendingLookups - beforeLookups, 1);
      expect(backend.pending, isEmpty);

      await container
          .read(plannerReminderCoordinatorProvider.notifier)
          .reconcileNow(refreshTimezone: true);
      expect(backend.timezoneLookups, greaterThanOrEqualTo(2));

      // Toggling language triggers a debounced reconcile with localized copy.
      final beforeLang = backend.pendingLookups;
      container.read(languageProvider.notifier).state = true;
      await _waitUntil(() => backend.pendingLookups > beforeLang);
    });

    test(
      'CloudSyncService account switch cancels only managed planner notifications',
      () async {
        backend.pending[501] = const PendingNotificationItem(id: 501);
        backend.pending[700100] = const PendingNotificationItem(id: 700100);
        final db = AppDatabase(NativeDatabase.memory());
        final onlineBackend = CloudflareBackend(
          const OnlineConfig(cloudflareApiUrl: 'https://example.invalid'),
          db,
        );
        addTearDown(onlineBackend.close);
        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(onlineBackend),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
            plannerNotificationBackendProvider.overrideWithValue(backend),
          ],
        );
        addTearDown(() async {
          container.dispose();
          await db.close();
        });

        await db.savePreference(CloudSyncService.lastAccountPrefKey, 'user-a');
        final syncService = container.read(cloudSyncServiceProvider)!;
        expect(syncService.onAccountSwitch, isNotNull);
        await syncService.onAccountSwitch!();
        expect(backend.pending.keys.toSet(), {501});
      },
    );

    test(
      'StudyTimerController gates breakPhase alerts and honors dndFocusModeEnabled',
      () async {
        const channel = MethodChannel('rahyar/platform');
        final calls = <MethodCall>[];
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              calls.add(call);
              return switch (call.method) {
                'scheduleStudyTimer' ||
                'requestTimerPermissions' ||
                'setFocusMode' ||
                'completeStudyTimer' => true,
                _ => null,
              };
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });

        final repo = KonkoorPlannerRepository(hiveDb);
        await repo.saveNotificationSettings(
          const NotificationSettings(
            breakRemindersEnabled: false,
            dndFocusModeEnabled: true,
          ),
        );

        final db = AppDatabase(NativeDatabase.memory());
        var dbClosed = false;
        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
          ],
        );
        addTearDown(() async {
          if (!dbClosed) {
            container.dispose();
            await db.close();
          }
        });

        // Wait for Hive provider to resolve before starting timer.
        await container.read(konkoorRepositoryProvider.future);
        container.read(studyTimerProvider);
        await _waitUntil(() => container.read(studyTimerProvider).ready);

        // Starting study phase enables DND when dndFocusModeEnabled is true.
        await container.read(studyTimerProvider.notifier).start();
        expect(container.read(studyTimerProvider).focusMode, isTrue);
        expect(
          calls.any(
            (c) => c.method == 'setFocusMode' && c.arguments['enabled'] == true,
          ),
          isTrue,
        );
        await container.read(studyTimerProvider.notifier).pause();
        expect(
          calls.any(
            (c) => c.method == 'setFocusMode' && c.arguments['enabled'] == false,
          ),
          isTrue,
        );

        // Restoring an expired break phase skips alert when breakRemindersEnabled == false.
        dbClosed = true;
        container.dispose();
        await db.close();
        calls.clear();
        final db2 = AppDatabase(NativeDatabase.memory());
        await db2.savePreference(
          'activeStudyTimer',
          '{"mode":"pomodoro","since":"${DateTime.now().subtract(const Duration(minutes: 10)).toIso8601String()}","elapsed":0,"work":25,"break":5,"breakPhase":true,"id":"break-muted"}',
        );
        final container2 = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db2),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
          ],
        );
        addTearDown(() async {
          container2.dispose();
          await db2.close();
        });
        await container2.read(konkoorRepositoryProvider.future);
        container2.read(studyTimerProvider);
        await _waitUntil(() => !container2.read(studyTimerProvider).breakPhase);
        expect(
          calls.where((c) => c.method == 'completeStudyTimer'),
          isEmpty,
        );
        expect(
          calls.where((c) => c.method == 'scheduleStudyTimer'),
          isEmpty,
        );

        // Live toggle off/on during an active break timer cancels & reschedules native alert.
        await repo.saveNotificationSettings(
          const NotificationSettings(
            breakRemindersEnabled: true,
            dndFocusModeEnabled: true,
          ),
        );
        calls.clear();
        final db3 = AppDatabase(NativeDatabase.memory());
        await db3.savePreference(
          'activeStudyTimer',
          '{"mode":"pomodoro","since":"${DateTime.now().toIso8601String()}","elapsed":0,"work":25,"break":5,"breakPhase":true,"id":"break-live"}',
        );
        final container3 = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db3),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
          ],
        );
        await container3.read(konkoorRepositoryProvider.future);
        container3.read(studyTimerProvider);
        await _waitUntil(
          () => calls.any((c) => c.method == 'scheduleStudyTimer'),
        );
        calls.clear();
        await repo.toggleNotificationFlag(
          NotificationToggle.breakReminders,
          false,
        );
        await _waitUntil(
          () => calls.any((c) => c.method == 'cancelStudyTimer'),
        );
        calls.clear();
        await repo.toggleNotificationFlag(
          NotificationToggle.breakReminders,
          true,
        );
        await _waitUntil(
          () => calls.any((c) => c.method == 'scheduleStudyTimer'),
        );

        // Starting a muted break phase skips requestTimerPermissions.
        await repo.toggleNotificationFlag(
          NotificationToggle.breakReminders,
          false,
        );
        await container3.read(studyTimerProvider.notifier).pause();
        calls.clear();
        await container3.read(studyTimerProvider.notifier).start();
        expect(
          calls.where((c) => c.method == 'requestTimerPermissions'),
          isEmpty,
        );
        expect(
          calls.where((c) => c.method == 'scheduleStudyTimer'),
          isEmpty,
        );

        // Completing a study phase restores DND and clears state.focusMode.
        container3.dispose();
        await db3.close();
        calls.clear();
        final db4 = AppDatabase(NativeDatabase.memory());
        await db4.savePreference(
          'activeStudyTimer',
          '{"mode":"pomodoro","since":"${DateTime.now().subtract(const Duration(minutes: 30)).toIso8601String()}","elapsed":0,"work":25,"break":5,"breakPhase":false,"focusMode":true,"id":"study-done"}',
        );
        final container4 = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db4),
            konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
          ],
        );
        addTearDown(() async {
          container4.dispose();
          await db4.close();
        });
        await container4.read(konkoorRepositoryProvider.future);
        container4.read(studyTimerProvider);
        await _waitUntil(() => container4.read(studyTimerProvider).breakPhase);
        expect(container4.read(studyTimerProvider).focusMode, isFalse);
        expect(
          calls.any(
            (c) => c.method == 'setFocusMode' && c.arguments['enabled'] == false,
          ),
          isTrue,
        );
      },
    );
  });
}
