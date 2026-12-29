// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:rahyar/core/notifications/planner_notification_service.dart';
import 'package:rahyar/core/notifications/planner_reminder_coordinator.dart';
import 'package:rahyar/core/notifications/reminder_schedule_calculator.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/data/konkoor_db/konkoor_db.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/appearance/appearance_page.dart';
import 'package:rahyar/features/appearance/planner_notification_settings_card.dart';
import 'package:rahyar/features/planner/weekly_map_page.dart';
import 'package:rahyar/main.dart';
import 'package:timezone/timezone.dart' as tz;

class _RootZoneKonkoorRepository extends KonkoorPlannerRepository {
  _RootZoneKonkoorRepository(super.database);

  Future<T> _io<T>(Future<T> Function() action) => Zone.root.run(action);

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

class _UiFakeBackend implements PlannerNotificationBackend {
  _UiFakeBackend({
    this.notificationsEnabled = true,
    this.exactAllowed = true,
  });

  @override
  bool isSupported = true;
  bool? notificationsEnabled;
  bool? exactAllowed;
  void Function(String? payload)? _onTap;
  final Map<int, PendingNotificationItem> pending =
      <int, PendingNotificationItem>{};

  void simulateTap(String? payload) => _onTap?.call(payload);

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    _onTap = onNotificationTap;
  }

  @override
  Future<String?> getLaunchPayload() async => null;

  @override
  Future<String?> getLocalTimezoneIdentifier() async => 'Asia/Tehran';

  @override
  Future<void> ensureChannels() async {}

  @override
  Future<bool?> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool?> canScheduleExactNotifications() async => exactAllowed;

  @override
  Future<List<PendingNotificationItem>> pendingNotifications() async =>
      pending.values.toList();

  @override
  Future<void> zonedSchedule({
    required PlannedReminder reminder,
    required tz.TZDateTime scheduledDate,
    required PlannerChannelVariant channel,
    required AndroidScheduleMode scheduleMode,
  }) async {
    pending[reminder.id] = PendingNotificationItem(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      payload: reminder.payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    pending.remove(id);
  }
}

Future<void> _pumpAsync(WidgetTester tester, [int cycles = 4]) async {
  for (var i = 0; i < cycles; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }
  await tester.pumpAndSettle();
}

Future<
  ({
    AppDatabase sqlDb,
    KonkoorDatabase hiveDb,
    _RootZoneKonkoorRepository repo,
  })
>
_openTestDbs(WidgetTester tester) async {
  Directory? tempDir;
  KonkoorDatabase? hiveDb;
  await tester.runAsync(() async {
    tempDir = await Directory.systemTemp.createTemp('rahyar_notif_ui_');
    hiveDb = await KonkoorDatabase.openAtPath(tempDir!.path, hive: Hive);
  });
  final sqlDb = AppDatabase(NativeDatabase.memory());
  final repo = _RootZoneKonkoorRepository(hiveDb!);

  addTearDown(() async {
    await tester.runAsync(() async {
      await sqlDb.close();
      if (hiveDb!.isOpen) {
        await hiveDb!.close();
      }
      await Hive.close();
      if (tempDir!.existsSync()) {
        await tempDir!.delete(recursive: true);
      }
    });
  });

  return (sqlDb: sqlDb, hiveDb: hiveDb!, repo: repo);
}

Widget _wrap(
  Widget child, {
  required AppDatabase sqlDb,
  required KonkoorDatabase hiveDb,
  required _RootZoneKonkoorRepository repo,
  required _UiFakeBackend backend,
  bool dark = true,
  bool english = false,
  double textScale = 1.0,
  bool includeHive = true,
  bool alwaysUse24HourFormat = false,
}) {
  return ProviderScope(
    overrides: [
      databaseProvider.overrideWithValue(sqlDb),
      languageProvider.overrideWith((ref) => english),
      darkModeProvider.overrideWith((ref) => dark),
      plannerNotificationBackendProvider.overrideWithValue(backend),
      plannerReminderDebounceProvider.overrideWithValue(
        const Duration(milliseconds: 20),
      ),
      if (includeHive) ...[
        konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
        konkoorRepositoryProvider.overrideWith((ref) async => repo),
      ] else ...[
        konkoorDatabaseProvider.overrideWith(
          (ref) async => throw StateError('Hive unavailable in test'),
        ),
        konkoorRepositoryProvider.overrideWith(
          (ref) async => throw StateError('Hive unavailable in test'),
        ),
      ],
    ],
    child: MaterialApp(
      theme: buildAppTheme(dark: dark),
      locale: Locale(english ? 'en' : 'fa'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
          alwaysUse24HourFormat: alwaysUse24HourFormat,
        ),
        child: Directionality(
          textDirection: english ? TextDirection.ltr : TextDirection.rtl,
          child: inner!,
        ),
      ),
      home: Scaffold(body: child),
    ),
  );
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'toggles, lead time 0 option, and break steppers persist to Hive CE',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dbs = await _openTestDbs(tester);
      final backend = _UiFakeBackend();
      await tester.pumpWidget(
        _wrap(
          const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: PlannerNotificationSettingsCard(),
          ),
          sqlDb: dbs.sqlDb,
          hiveDb: dbs.hiveDb,
          repo: dbs.repo,
          backend: backend,
        ),
      );
      await _pumpAsync(tester, 6);

      // Lead chip 0 ("دقیقاً زمان شروع") appears first and default model value is 10.
      final lead0Rect = tester.getRect(find.byKey(const Key('notif-lead-0')));
      final lead5Rect = tester.getRect(find.byKey(const Key('notif-lead-5')));
      expect(lead0Rect.right, greaterThan(lead5Rect.right)); // RTL: 0 is first
      expect(dbs.repo.getNotificationSettings().reminderMinutesBefore, 10);

      await tester.tap(find.byKey(const Key('notif-lead-0')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().reminderMinutesBefore, 0);

      await tester.tap(find.byKey(const Key('notif-toggle-breakReminders')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().breakRemindersEnabled, isFalse);

      await tester.tap(find.byKey(const Key('notif-toggle-studyBlockReminders')));
      await _pumpAsync(tester);
      expect(
        dbs.repo.getNotificationSettings().studyBlockRemindersEnabled,
        isFalse,
      );

      await tester.tap(find.byKey(const Key('notif-toggle-dailySummary')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().dailySummaryEnabled, isFalse);

      await tester.tap(find.byKey(const Key('notif-toggle-sound')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().soundEnabled, isFalse);

      await tester.tap(find.byKey(const Key('notif-toggle-vibration')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().vibrationEnabled, isFalse);

      await tester.ensureVisible(
        find.byKey(const Key('notif-toggle-dndFocusMode')),
      );
      await tester.tap(find.byKey(const Key('notif-toggle-dndFocusMode')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().dndFocusModeEnabled, isTrue);
      expect(find.byKey(const Key('notif-dnd-permission-btn')), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('notif-toggle-quietHours')),
      );
      await tester.tap(find.byKey(const Key('notif-toggle-quietHours')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().quietHoursEnabled, isTrue);
      expect(find.byKey(const Key('notif-quiet-start-btn')), findsOneWidget);
      expect(find.byKey(const Key('notif-quiet-end-btn')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('notif-short-break-inc')));
      await tester.tap(find.byKey(const Key('notif-short-break-inc')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().shortBreakMinutes, 11);

      await tester.tap(find.byKey(const Key('notif-long-break-inc')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().longBreakMinutes, 30);

      await tester.tap(find.byKey(const Key('notif-sessions-long-dec')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().sessionsBeforeLongBreak, 3);

      expect(tester.takeException(), isNull);
      await _unmount(tester);
    },
  );

  testWidgets(
    'shows permissionDenied badge, triggers permission flow, and degrades when Hive unavailable',
    (tester) async {
      const channel = MethodChannel('rahyar/platform');
      var requested = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'requestTimerPermissions') {
              requested++;
              return true;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final dbs = await _openTestDbs(tester);
      final backend = _UiFakeBackend(notificationsEnabled: false);
      await tester.pumpWidget(
        _wrap(
          const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: PlannerNotificationSettingsCard(),
          ),
          sqlDb: dbs.sqlDb,
          hiveDb: dbs.hiveDb,
          repo: dbs.repo,
          backend: backend,
        ),
      );
      await _pumpAsync(tester, 6);
      expect(find.text('نیاز به مجوز اعلان'), findsOneWidget);

      backend.notificationsEnabled = true;
      await tester.tap(find.byKey(const Key('notif-permission-btn')));
      await _pumpAsync(tester, 6);
      expect(requested, 1);
      expect(find.text('فعال · زمان‌بندی دقیق'), findsOneWidget);

      // Degrade gracefully when Hive fails to open.
      await _unmount(tester);
      await tester.pumpWidget(
        _wrap(
          const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: PlannerNotificationSettingsCard(),
          ),
          sqlDb: dbs.sqlDb,
          hiveDb: dbs.hiveDb,
          repo: dbs.repo,
          backend: backend,
          includeHive: false,
        ),
      );
      await _pumpAsync(tester);
      expect(find.byKey(const Key('notif-storage-unavailable')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    },
  );

  testWidgets(
    'SettingsPage places card below theme gallery and updates offline storage text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dbs = await _openTestDbs(tester);
      final backend = _UiFakeBackend();
      await tester.pumpWidget(
        _wrap(
          const SettingsPage(),
          sqlDb: dbs.sqlDb,
          hiveDb: dbs.hiveDb,
          repo: dbs.repo,
          backend: backend,
        ),
      );
      await _pumpAsync(tester, 6);

      final profileTop = tester
          .getRect(find.byKey(const Key('settings-profile-first')))
          .top;
      final brightnessTop = tester
          .getRect(find.byKey(const Key('settings-brightness')))
          .top;
      expect(profileTop, lessThan(brightnessTop));

      await tester.scrollUntilVisible(
        find.byKey(const Key('planner-notifications-card')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await _pumpAsync(tester);
      expect(
        find.byKey(const Key('planner-notifications-card')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.textContaining('Hive CE'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('SQLite'), findsOneWidget);
      expect(find.textContaining('Hive CE'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    },
  );

  testWidgets(
    'zero overflow on 320x740 at 1.4x-1.5x across RTL/LTR and Dark/Light',
    (tester) async {
      final dbs = await _openTestDbs(tester);
      final tomorrow = DateTime.now().add(const Duration(days: 1));
      await tester.runAsync(() async {
        await dbs.repo.upsertSchedule(
          DailySchedule(
            date: tomorrow,
            blocks: [
              StudyBlock(
                id: 'blk-overflow',
                subjectTitle: 'ریاضی',
                startMinutes: 9 * 60,
                endMinutes: 10 * 60,
              ),
            ],
          ),
        );
        await dbs.repo.saveNotificationSettings(
          const NotificationSettings(
            dndFocusModeEnabled: true,
            quietHoursEnabled: true,
            dailySummaryEnabled: true,
            quietStartMinutes: 12 * 60,
            quietEndMinutes: 12 * 60,
          ),
        );
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final backend = _UiFakeBackend(exactAllowed: false);
      final configs = <({bool dark, bool english, double scale})>[
        (dark: true, english: false, scale: 1.5),
        (dark: false, english: false, scale: 1.4),
        (dark: true, english: true, scale: 1.5),
        (dark: false, english: true, scale: 1.4),
      ];

      for (final c in configs) {
        await tester.pumpWidget(
          _wrap(
            const SingleChildScrollView(
              padding: EdgeInsets.all(12),
              child: PlannerNotificationSettingsCard(),
            ),
            sqlDb: dbs.sqlDb,
            hiveDb: dbs.hiveDb,
            repo: dbs.repo,
            backend: backend,
            dark: c.dark,
            english: c.english,
            textScale: c.scale,
          ),
        );
        await _pumpAsync(tester, 5);
        expect(find.byKey(const Key('notif-quiet-equal-warning')), findsOneWidget);
        expect(backend.pending, isNotEmpty);
        await tester.scrollUntilVisible(
          find.byKey(const Key('notif-quiet-end-btn')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason:
              'Overflow in dark=${c.dark}, english=${c.english}, scale=${c.scale}',
        );
        await _unmount(tester);
      }
    },
  );

  testWidgets(
    'time pickers update daily summary & quiet hours, show 24:00 for 1440, and warn on equal bounds',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(420, 1600);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dbs = await _openTestDbs(tester);
      await tester.runAsync(
        () => dbs.repo.saveNotificationSettings(
          const NotificationSettings(
            dailySummaryEnabled: true,
            dailySummaryHour: 21,
            dailySummaryMinute: 0,
            quietHoursEnabled: true,
            quietStartMinutes: 22 * 60,
            quietEndMinutes: 1440,
          ),
        ),
      );

      final backend = _UiFakeBackend();
      await tester.pumpWidget(
        _wrap(
          const SingleChildScrollView(
            padding: EdgeInsets.all(16),
            child: PlannerNotificationSettingsCard(),
          ),
          sqlDb: dbs.sqlDb,
          hiveDb: dbs.hiveDb,
          repo: dbs.repo,
          backend: backend,
          english: true,
          alwaysUse24HourFormat: true,
        ),
      );
      await _pumpAsync(tester, 5);
      expect(find.text('To 24:00'), findsOneWidget);
      expect(find.byKey(const Key('notif-quiet-equal-warning')), findsNothing);

      // Drive daily summary bubble time picker confirm flow.
      await tester.ensureVisible(
        find.byKey(const Key('notif-summary-time-btn')),
      );
      await tester.tap(find.byKey(const Key('notif-summary-time-btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('bubble-hour-capsule')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '20');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(find.byKey(const Key('bubble-minute-capsule')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '15');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(find.byKey(const Key('bubble-clock-confirm')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().dailySummaryHour, 20);
      expect(dbs.repo.getNotificationSettings().dailySummaryMinute, 15);

      // Drive quiet-end bubble time picker to match quiet-start (22:00) and verify warning.
      await tester.ensureVisible(find.byKey(const Key('notif-quiet-end-btn')));
      await tester.tap(find.byKey(const Key('notif-quiet-end-btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('bubble-hour-capsule')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '22');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(find.byKey(const Key('bubble-minute-capsule')));
      await tester.pump();
      await tester.enterText(find.byType(TextField), '00');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      await tester.tap(find.byKey(const Key('bubble-clock-confirm')));
      await _pumpAsync(tester);
      expect(dbs.repo.getNotificationSettings().quietEndMinutes, 22 * 60);
      expect(find.byKey(const Key('notif-quiet-equal-warning')), findsOneWidget);
      await _unmount(tester);
    },
  );

  testWidgets(
    'warm planner notification tap pops pushed SettingsPage and opens WeeklyMapPage',
    (tester) async {
      final dbs = await _openTestDbs(tester);
      await tester.runAsync(
        () => dbs.sqlDb.savePreference('profile.grade', 'konkur12'),
      );
      final backend = _UiFakeBackend();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(dbs.sqlDb),
            onlineBackendProvider.overrideWithValue(null),
            languageProvider.overrideWith((ref) => true),
            konkoorDatabaseProvider.overrideWith((ref) async => dbs.hiveDb),
            konkoorRepositoryProvider.overrideWith((ref) async => dbs.repo),
            plannerNotificationBackendProvider.overrideWithValue(backend),
            plannerReminderDebounceProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
          ],
          child: MaterialApp(
            locale: const Locale('en'),
            supportedLocales: const [Locale('fa'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, inner) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: inner!,
            ),
            home: const AppShell(),
          ),
        ),
      );
      await _pumpAsync(tester, 6);

      // Push SettingsPage on top of AppShell.
      Navigator.of(tester.element(find.byType(AppShell))).push(
        MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
      );
      await _pumpAsync(tester, 4);
      expect(find.byType(SettingsPage), findsOneWidget);

      backend.simulateTap(
        'rahyar://weeklyMap?date=2026-12-29&kind=studyBlockStart',
      );
      await _pumpAsync(tester, 4);
      expect(find.byType(SettingsPage), findsNothing);
      expect(find.byType(WeeklyMapPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _unmount(tester);
    },
  );
}
