// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:rahyar/core/gamification/xp_pet_service.dart';
import 'package:rahyar/core/state/app_state.dart';
import 'package:rahyar/core/theme/app_theme.dart';
import 'package:rahyar/core/widgets/animated_capsule.dart';
import 'package:rahyar/data/konkoor_db/konkoor_db.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/cloud_sync_service.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/more/presentation/cycle_health_section.dart';
import 'package:rahyar/features/online/account_page.dart';
import 'package:rahyar/features/online/profile_setup_page.dart';
import 'package:rahyar/features/planner/weekly_map_page.dart';

class _RootZoneKonkoorRepository extends KonkoorPlannerRepository {
  _RootZoneKonkoorRepository(super.database);
  Future<T> _io<T>(Future<T> Function() action) => Zone.root.run(action);

  @override
  Future<DailySchedule> upsertSchedule(DailySchedule schedule) =>
      _io(() => super.upsertSchedule(schedule));

  @override
  Future<void> setBlockException(
    String dateIso,
    String blockId, {
    String? reason,
  }) => _io(() => super.setBlockException(dateIso, blockId, reason: reason));

  @override
  Future<void> markLegacyDriftMigrated() => _io(super.markLegacyDriftMigrated);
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

void main() {
  group('Account-switch privacy & sign-out cache', () {
    test('clears all 17 unscoped keys and only previous account sync meta', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const unscoped17 = [
        'tools.cycles',
        'tools.trash',
        'tools.templates',
        'tools.rooms',
        'tools.chat',
        'tools.chatGroups',
        'tools.resources',
        'tools.resourceBookmarks',
        'tools.places',
        'tools.universities',
        'tools.postComments',
        'tools.postLikes',
        'profile.grade',
        'profile.name',
        'profile.subject',
        'profile.photoPath',
        'activeStudyTimer',
      ];
      for (final key in unscoped17) {
        await db.savePreference(key, 'secret-$key');
      }
      await db.savePreference('sync.entity_meta:account-a', '{"tasks:1":{}}');
      await db.savePreference('sync.entity_meta:account-c', '{"tasks:9":{}}');
      await db.savePreference('sync.tombstones:alarms', '{"al-a":"2026-12-26T00:00:00.000Z"}');
      await db.savePreference(CloudSyncService.lastAccountPrefKey, 'account-a');

      final postCalls = <String>[];
      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        db,
        (method, uri, headers, body) async {
          if (method == 'POST' && uri.path == '/sync') {
            postCalls.add(body ?? '');
            return CloudflareHttpResponse(200, jsonEncode({'ok': true, 'accepted': 0}));
          }
          if (method == 'GET' && uri.path == '/sync') {
            return CloudflareHttpResponse(
              200,
              jsonEncode({
                'ok': true,
                'hasMore': false,
                'nextOffset': null,
                'serverTime': '2026-12-28T10:00:00.000Z',
                'items': [],
              }),
            );
          }
          return const CloudflareHttpResponse(404, '{}');
        },
      );
      addTearDown(backend.close);

      final sync = CloudSyncService(db: db, backend: backend);
      final res = await sync.syncNow(
        const CloudUser(id: 'account-b', email: 'b@example.com', name: 'Bob'),
      );
      expect(res.accountSwitched, isTrue);
      expect(res.pushed, 0);
      expect(postCalls, isEmpty);

      final prefs = {
        for (final p in await db.select(db.appPreferences).get()) p.key: p.value,
      };
      for (final key in unscoped17) {
        expect(prefs[key], isNull, reason: 'Expected $key to be wiped');
      }
      expect(prefs['sync.tombstones:alarms'], isNull);
      expect(prefs['sync.entity_meta:account-a'], isNull);
      // Other account metadata MUST remain intact!
      expect(prefs['sync.entity_meta:account-c'], '{"tasks:9":{}}');
    });

    test('cloudUserProvider clears emptied fields while preserving local photoPath; signOut clears unscoped keys', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.savePreference('profile.photoPath:u1', '/local/avatar_u1.png');
      await db.savePreference('profile.subject:u1', 'علوم تجربی');
      await db.savePreference('profile.subject', 'علوم تجربی');
      await db.savePreference('profile.photoPath', '/local/avatar_u1.png');
      await db.savePreference('profile.grade', '12');
      await db.savePreference('profile.name', 'Sara');

      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        db,
        (method, uri, headers, body) async {
          if (method == 'GET' && uri.path == '/auth/me') {
            return CloudflareHttpResponse(
              200,
              jsonEncode({
                'ok': true,
                'user': {
                  'id': 'u1',
                  'email': 'u1@example.com',
                  'name': 'Sara',
                  'profile': {
                    'name': 'Sara',
                    'age': 10,
                    'grade': 'elementary',
                    'gender': 'female',
                    'avatar': 'fox',
                    'subject': '',
                  },
                },
              }),
            );
          }
          if (method == 'POST' && uri.path == '/auth/sign-out') {
            return CloudflareHttpResponse(200, jsonEncode({'ok': true}));
          }
          return const CloudflareHttpResponse(404, '{}');
        },
      );
      addTearDown(backend.close);
      await db.savePreference('account.cf_token', 'tok-123');

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          onlineBackendProvider.overrideWithValue(backend),
        ],
      );
      addTearDown(container.dispose);

      final user = await container.read(cloudUserProvider.future);
      expect(user?.profile.grade, 'elementary');

      var prefs = {
        for (final p in await db.select(db.appPreferences).get()) p.key: p.value,
      };
      expect(prefs['profile.subject:u1'], isNull);
      expect(prefs['profile.subject'], isNull);
      expect(prefs['profile.photoPath:u1'], '/local/avatar_u1.png');
      expect(prefs['profile.grade'], 'elementary');

      await backend.signOut();
      prefs = {
        for (final p in await db.select(db.appPreferences).get()) p.key: p.value,
      };
      expect(prefs['profile.grade'], isNull);
      expect(prefs['profile.name'], isNull);
      expect(prefs['profile.subject'], isNull);
      expect(prefs['profile.photoPath'], isNull);
    });
  });

  group('CloudSyncService Round 1 correctness', () {
    test('propagates explicit null dueAt/deadline, hash-gates notes/sessions, handles tombstones, pulls before push, and reschedules', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      final t0 = DateTime.utc(2026, 12, 26, 10, 0);
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't-clear',
          title: 'Has Due',
          dueAt: Value(DateTime.utc(2026, 12, 27, 12, 0)),
          createdAt: t0,
        ),
      );
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't-lww',
          title: 'Initial',
          createdAt: t0,
        ),
      );
      await db.into(db.projects).insert(
        ProjectsCompanion.insert(
          id: 'p-clear',
          name: 'Proj',
          deadline: Value(DateTime.utc(2026, 12, 30, 0, 0)),
        ),
      );
      await db.into(db.notes).insert(
        NotesCompanion.insert(
          id: 'n1',
          body: 'Note body',
          updatedAt: t0,
        ),
      );
      await db.into(db.studySessions).insert(
        StudySessionsCompanion.insert(
          id: 's1',
          durationMinutes: 45,
          startedAt: t0,
        ),
      );
      await db.into(db.alarms).insert(
        AlarmsCompanion.insert(id: 'al-local-del', label: 'Del Me', hour: 6, minute: 0),
      );
      await db.into(db.alarms).insert(
        AlarmsCompanion.insert(id: 'al-remote-del', label: 'Remote Del', hour: 7, minute: 0),
      );
      await db.into(db.books).insert(
        BooksCompanion.insert(id: 'bk-local-del', title: 'Old Book', grade: '12'),
      );

      final callLog = <String>[];
      final pushedBatches = <List<Map<String, dynamic>>>[];
      var remoteItems = <Map<String, dynamic>>[];

      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        db,
        (method, uri, headers, body) async {
          callLog.add('$method ${uri.path}');
          if (method == 'GET' && uri.path == '/sync') {
            return CloudflareHttpResponse(
              200,
              jsonEncode({
                'ok': true,
                'hasMore': false,
                'nextOffset': null,
                'serverTime': '2026-12-26T12:00:00.000Z',
                'items': remoteItems,
              }),
            );
          }
          if (method == 'POST' && uri.path == '/sync') {
            final items = ((jsonDecode(body!) as Map<String, dynamic>)['items'] as List)
                .cast<Map<String, dynamic>>();
            pushedBatches.add(items);
            return CloudflareHttpResponse(
              200,
              jsonEncode({'ok': true, 'accepted': items.length}),
            );
          }
          return const CloudflareHttpResponse(404, '{}');
        },
      );
      addTearDown(backend.close);

      final rescheduledTasks = <String>[];
      final rescheduledAlarms = <String>[];
      final canceledAlarms = <String>[];
      final sync = CloudSyncService(
        db: db,
        backend: backend,
        onTasksPulled: (tasks) async {
          rescheduledTasks.addAll(tasks.map((t) => t.id));
        },
        onAlarmsPulled: (alarms, deletedIds) async {
          rescheduledAlarms.addAll(alarms.map((a) => a.id));
          canceledAlarms.addAll(deletedIds);
        },
      );
      const user = CloudUser(id: 'u1', email: 'u1@example.com', name: 'Ali');

      // Sync 1: initial push includes note & study session; GET happens before POST!
      await sync.syncNow(user);
      final afterSync1 = DateTime.now().toUtc();
      final localDelAt = afterSync1.add(const Duration(seconds: 5));
      final staleResurrectAt = afterSync1.subtract(const Duration(seconds: 10));
      final remoteDelAt = afterSync1.add(const Duration(seconds: 10));
      final remoteNewAt = afterSync1.add(const Duration(seconds: 15));
      final projAddAt = afterSync1.add(const Duration(seconds: 20));
      final projClearAt = afterSync1.add(const Duration(seconds: 25));

      expect(callLog, ['GET /sync', 'POST /sync']);
      expect(
        pushedBatches.last.any((i) => i['entityType'] == 'notes' && i['entityId'] == 'n1'),
        isTrue,
      );
      expect(
        pushedBatches.last.any((i) => i['entityType'] == 'study_sessions' && i['entityId'] == 's1'),
        isTrue,
      );

      // Local edits: clear dueAt & deadline, edit t-lww offline, delete al-local-del & bk-local-del with tombstone
      await (db.update(db.tasks)..where((t) => t.id.equals('t-clear'))).write(
        const TasksCompanion(dueAt: Value(null)),
      );
      await (db.update(db.tasks)..where((t) => t.id.equals('t-lww'))).write(
        const TasksCompanion(title: Value('Stale Offline Edit')),
      );
      await (db.update(db.projects)..where((p) => p.id.equals('p-clear'))).write(
        const ProjectsCompanion(deadline: Value(null)),
      );
      await (db.delete(db.alarms)..where((a) => a.id.equals('al-local-del'))).go();
      await CloudSyncService.recordTombstone(
        db,
        'alarms',
        'al-local-del',
        deletedAt: localDelAt,
      );
      await (db.delete(db.books)..where((b) => b.id.equals('bk-local-del'))).go();
      await CloudSyncService.recordTombstone(
        db,
        'books',
        'bk-local-del',
        deletedAt: localDelAt,
      );

      // Remote has newer t-lww, stale al-local-del/bk-local-del, remote tombstone al-remote-del, and new enabled alarm
      remoteItems = [
        {
          'entityType': 'tasks',
          'entityId': 't-lww',
          'updatedAt': '2026-12-26T11:45:00.000Z',
          'payload': {'id': 't-lww', 'title': 'Newer Cloud Edit', 'dueAt': null, 'createdAt': t0.toIso8601String()},
        },
        {
          'entityType': 'alarms',
          'entityId': 'al-local-del',
          'updatedAt': staleResurrectAt.toIso8601String(),
          'payload': {'id': 'al-local-del', 'label': 'Stale Resurrection', 'hour': 6, 'minute': 0, 'enabled': true},
        },
        {
          'entityType': 'books',
          'entityId': 'bk-local-del',
          'updatedAt': staleResurrectAt.toIso8601String(),
          'payload': {'id': 'bk-local-del', 'title': 'Stale Book', 'grade': '12'},
        },
        {
          'entityType': 'alarms',
          'entityId': 'al-remote-del',
          'updatedAt': remoteDelAt.toIso8601String(),
          'deletedAt': remoteDelAt.toIso8601String(),
          'payload': {'id': 'al-remote-del'},
        },
        {
          'entityType': 'alarms',
          'entityId': 'al-new',
          'updatedAt': remoteNewAt.toIso8601String(),
          'payload': {'id': 'al-new', 'label': 'Wake', 'hour': 8, 'minute': 15, 'enabled': true},
        },
      ];

      await sync.syncNow(user);
      final push2 = pushedBatches.last;

      // Explicit null dueAt & deadline emitted on push
      final pushedTaskClear = push2.firstWhere((i) => i['entityId'] == 't-clear');
      expect((pushedTaskClear['payload'] as Map).containsKey('dueAt'), isTrue);
      expect(pushedTaskClear['payload']['dueAt'], isNull);
      final pushedProjClear = push2.firstWhere((i) => i['entityId'] == 'p-clear');
      expect((pushedProjClear['payload'] as Map).containsKey('deadline'), isTrue);
      expect(pushedProjClear['payload']['deadline'], isNull);

      // Unchanged notes & study sessions are NOT re-pushed
      expect(push2.any((i) => i['entityType'] == 'notes'), isFalse);
      expect(push2.any((i) => i['entityType'] == 'study_sessions'), isFalse);

      // Newer cloud edit wins and stale offline edit is NOT pushed over it
      expect(push2.any((i) => i['entityId'] == 't-lww'), isFalse);
      expect(
        (await (db.select(db.tasks)..where((t) => t.id.equals('t-lww'))).getSingle()).title,
        'Newer Cloud Edit',
      );

      // Tombstones prevent resurrection and push deletedAt; remote tombstone deletes local alarm
      final alarmIds = (await db.select(db.alarms).get()).map((a) => a.id).toSet();
      expect(alarmIds, {'al-new'});
      expect(await db.select(db.books).get(), isEmpty);
      expect(
        push2.firstWhere((i) => i['entityId'] == 'al-local-del')['deletedAt'],
        localDelAt.toIso8601String(),
      );
      expect(
        push2.firstWhere((i) => i['entityId'] == 'bk-local-del')['deletedAt'],
        localDelAt.toIso8601String(),
      );

      // Pulled tasks & alarms triggered rescheduling callbacks
      expect(rescheduledTasks, contains('t-lww'));
      expect(rescheduledAlarms, contains('al-new'));
      expect(canceledAlarms, contains('al-remote-del'));

      // Remote explicit null clears local deadline too
      remoteItems = [
        {
          'entityType': 'projects',
          'entityId': 'p-remote-null',
          'updatedAt': projAddAt.toIso8601String(),
          'payload': {'id': 'p-remote-null', 'name': 'PRN', 'deadline': '2026-12-30T00:00:00.000Z'},
        },
      ];
      await sync.syncNow(user);
      expect(
        (await (db.select(db.projects)..where((p) => p.id.equals('p-remote-null'))).getSingle()).deadline,
        isNotNull,
      );
      remoteItems = [
        {
          'entityType': 'projects',
          'entityId': 'p-remote-null',
          'updatedAt': projClearAt.toIso8601String(),
          'payload': {'id': 'p-remote-null', 'name': 'PRN', 'deadline': null},
        },
      ];
      await sync.syncNow(user);
      expect(
        (await (db.select(db.projects)..where((p) => p.id.equals('p-remote-null'))).getSingle()).deadline,
        isNull,
      );
    });
  });

  testWidgets('TasksPage uses non-overlapping filters, matches Dashboard XP, and preserves parentTaskId on edit', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 10, 0);
    final laterToday = DateTime(now.year, now.month, now.day, 23, 55);
    final overdueDue = now.subtract(const Duration(minutes: 5));

    await tester.runAsync(() async {
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't-overdue',
          title: 'Overdue Item',
          dueAt: Value(overdueDue),
          createdAt: now.subtract(const Duration(hours: 2)),
        ),
      );
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't-today',
          title: 'Today Item',
          dueAt: Value(laterToday),
          createdAt: now,
        ),
      );
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't-tomorrow',
          title: 'Tomorrow Item',
          dueAt: Value(tomorrow),
          createdAt: now,
        ),
      );
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't-undated',
          title: 'Undated Item',
          createdAt: now,
        ),
      );
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 't-done-today',
          title: 'Done Today',
          dueAt: Value(laterToday),
          completed: const Value(true),
          completedAt: Value(now),
          createdAt: now,
        ),
      );
      await db.savePreference(
        'taskConfig:t-today',
        jsonEncode({'repeat': 'daily', 'tags': '', 'parentTaskId': 'parent-xyz'}),
      );
      await db.savePreference(
        'tools.customQuests',
        jsonEncode([
          {'id': 'q1', 'title': 'Q1', 'current': 1, 'target': 1, 'xp': 50, 'completed': true},
        ]),
      );
      await db.savePreference(
        'project.meta:p1',
        jsonEncode({
          'status': 'in_progress',
          'milestones': [
            {'id': 'm1', 'title': 'M1', 'done': true},
          ],
        }),
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          languageProvider.overrideWith((ref) => true),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          home: const Scaffold(body: TasksPage()),
        ),
      ),
    );
    await _pumpAsync(tester);

    // Check disjoint filter counts on capsules
    String? badgeFor(String label) {
      final capsule = tester.widget<AnimatedCapsule>(
        find.byWidgetPredicate((w) => w is AnimatedCapsule && w.label == label).first,
      );
      return capsule.badgeText;
    }

    expect(badgeFor('All'), '5');
    expect(badgeFor('Overdue'), '1');
    expect(badgeFor('Today'), '1');
    expect(badgeFor('Upcoming'), '2');
    expect(badgeFor('Completed'), '1');

    // XP uses unified fixed rules (legacy manual xp: 50 is ignored -> 40 fixed).
    // 1 task * 20 + 1 personal quest * 40 + 1 milestone * 60 = 120 XP.
    final prefs = await tester.runAsync(() => db.select(db.appPreferences).get());
    final expectedXp = calculateXpPetSnapshot(
      completedTasks: 1,
      totalStudyMinutes: 0,
      completedHabits: 0,
      completedQuestsXp:
          countCompletedPersonalQuests(prefs!) * XpRules.personalQuestCompleted +
          countCompletedProjectMilestonesXp(prefs),
    ).totalXp;
    expect(expectedXp, 120);
    expect(find.text('$expectedXp XP'), findsOneWidget);

    // Edit repeating child task and verify parentTaskId is preserved
    await tester.tap(find.text('Today').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Task actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('save-task')));
    await _pumpAsync(tester);

    final updatedCfg = await tester.runAsync(
      () => (db.select(db.appPreferences)
            ..where((p) => p.key.equals('taskConfig:t-today')))
          .getSingle(),
    );
    expect(jsonDecode(updatedCfg!.value)['parentTaskId'], 'parent-xyz');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('EvidenceBasedCycleTracker checks duplicate calendar day and safely disposes notesCtrl', (tester) async {
    final now = DateTime.now();
    final existingDay = DateTime(now.year, now.month, now.day, 9, 30);
    final rows = <Map<String, dynamic>>[
      {'id': 'c1', 'start': existingDay.toIso8601String(), 'cycleLength': 28, 'periodLength': 5},
    ];
    var saveCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(dark: true),
        home: Scaffold(
          body: SingleChildScrollView(
            child: EvidenceBasedCycleTracker(
              gender: 'female',
              english: false,
              rows: rows,
              onSave: (_) async => saveCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Default picker date is today (same calendar day, different time of day: 00:00 vs 09:30)
    await tester.tap(find.byKey(const Key('cycle-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('انتخاب'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'تست');
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();

    expect(saveCount, 0);
    expect(find.text('برای این روز قبلاً چرخه ثبت شده.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ProfileSetupPage unlocks legacy unspecified gender and clears track via gradeHasNoTrack', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (method, uri, headers, body) async {
        if (method == 'PATCH' && uri.path == '/auth/profile') {
          final decoded = jsonDecode(body!) as Map<String, dynamic>;
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'user': {
                'id': 'u-legacy',
                'email': 'u@example.com',
                'name': decoded['name'],
                'profile': decoded,
              },
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );
    addTearDown(backend.close);

    final user = CloudUser(
      id: 'u-legacy',
      email: 'u@example.com',
      name: 'مریم',
      profile: UserProfile(
        name: 'مریم',
        age: 17,
        grade: '12',
        gender: 'unspecified',
        avatar: 'fox',
        subject: 'علوم تجربی',
        lockedFieldsUpdatedAt: DateTime.now(),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          onlineBackendProvider.overrideWithValue(backend),
          languageProvider.overrideWith((ref) => true),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          home: ProfileSetupPage(user: user, editing: true),
        ),
      ),
    );
    await _pumpAsync(tester);

    final genderField = tester.widget<DropdownButtonFormField<String>>(
      find.byKey(const Key('onboarding-gender')),
    );
    expect(genderField.onChanged, isNotNull);

    await tester.ensureVisible(find.byKey(const Key('onboarding-gender')));
    await tester.tap(find.byKey(const Key('onboarding-gender')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Female').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('profile-save')));
    await tester.tap(find.byKey(const Key('profile-save')));
    await _pumpAsync(tester);

    expect(find.textContaining('once every 30 days'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('ProfilePage and AccountPage pass local photoPath to ProfileAvatar', (tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final tempFile = await tester.runAsync(() async {
      final dir = await Directory.systemTemp.createTemp('rahyar_avatar_test_');
      final f = File('${dir.path}/pic.png');
      await f.writeAsBytes(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
        ),
      );
      return f;
    });

    await tester.runAsync(() async {
      await db.savePreference('profile.photoPath:u-photo', tempFile!.path);
    });
    final user = const CloudUser(
      id: 'u-photo',
      email: 'p@example.com',
      name: 'Ali',
      profile: UserProfile(name: 'Ali', age: 18, grade: '12', gender: 'male', avatar: 'fox', subject: 'ریاضی'),
    );
    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (_, _, _, _) async => const CloudflareHttpResponse(404, '{}'),
    );

    try {
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('account-scope'),
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(backend),
            cloudUserProvider.overrideWith((ref) async => user),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true),
            home: const Scaffold(body: AccountPage()),
          ),
        ),
      );
      await _pumpAsync(tester);
      final accountAvatar = tester.widget<ProfileAvatar>(find.byType(ProfileAvatar));
      expect(accountAvatar.photoPath, tempFile!.path);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('profile-scope'),
          overrides: [
            databaseProvider.overrideWithValue(db),
            onlineBackendProvider.overrideWithValue(backend),
            cloudUserProvider.overrideWith((ref) async => user),
          ],
          child: MaterialApp(
            theme: buildAppTheme(dark: true),
            home: const Scaffold(body: ProfilePage()),
          ),
        ),
      );
      await _pumpAsync(tester);
      final profileAvatar = tester.widget<ProfileAvatar>(find.byType(ProfileAvatar));
      expect(profileAvatar.photoPath, tempFile.path);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      PaintingBinding.instance.imageCache.clear();
      backend.close();
      await tester.runAsync(() async {
        await db.close();
        try {
          await tempFile!.parent.delete(recursive: true);
        } catch (_) {}
      });
    }
  });

  testWidgets('AlarmsPage._easyOnly reads signed-in grade and Quests parses Persian digits', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    await tester.runAsync(() async {
      await db.savePreference('profile.grade', 'elementary');
      await db.into(db.alarms).insert(
        AlarmsCompanion.insert(
          id: 'al-hard',
          label: 'Morning',
          hour: 6,
          minute: 30,
          challengeLevel: const Value('سخت'),
        ),
      );
    });
    const grade12User = CloudUser(
      id: 'u12',
      email: 'u12@example.com',
      name: 'Nima',
      profile: UserProfile(name: 'Nima', age: 18, grade: '12', gender: 'male', avatar: 'fox', subject: 'ریاضی'),
    );

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('alarms-scope'),
        overrides: [
          databaseProvider.overrideWithValue(db),
          cloudUserProvider.overrideWith((ref) async => grade12User),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          locale: const Locale('fa'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('fa'), Locale('en')],
          home: const Scaffold(body: AlarmsPage()),
        ),
      ),
    );
    await _pumpAsync(tester);
    expect(find.textContaining('هر روز · چالش سخت'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('quests-scope'),
        overrides: [databaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          locale: const Locale('fa'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('fa'), Locale('en')],
          home: const Scaffold(body: QuestsAndHabitsPage()),
        ),
      ),
    );
    await _pumpAsync(tester);
    await tester.ensureVisible(find.byKey(const Key('add-custom-quest')));
    await tester.tap(find.byKey(const Key('add-custom-quest')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('custom-quest-title')), 'مرور زیست');
    await tester.enterText(find.byKey(const Key('custom-quest-target')), '۵');
    expect(find.byKey(const Key('custom-quest-xp')), findsNothing);
    expect(find.byKey(const Key('custom-quest-fixed-xp')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('custom-quest-save')));
    await tester.tap(find.byKey(const Key('custom-quest-save')));
    await _pumpAsync(tester);

    final questPref = await tester.runAsync(
      () => (db.select(db.appPreferences)
            ..where((p) => p.key.equals('tools.customQuests')))
          .getSingle(),
    );
    final rows = (jsonDecode(questPref!.value) as List).cast<Map<String, dynamic>>();
    expect(rows.single['target'], 5);
    expect(rows.single.containsKey('xp'), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('ProjectsPage asks confirmation before deleting a milestone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));
    await tester.runAsync(() async {
      await db.into(db.projects).insert(
        ProjectsCompanion.insert(id: 'p1', name: 'Konkoor'),
      );
      await db.savePreference(
        'project.meta:p1',
        jsonEncode({
          'status': 'in_progress',
          'milestones': [
            {'id': 'm1', 'title': 'Finish Ch1', 'done': false},
          ],
        }),
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          languageProvider.overrideWith((ref) => true),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          home: const Scaffold(body: ProjectsPage()),
        ),
      ),
    );
    await _pumpAsync(tester);
    await tester.tap(find.text('Konkoor'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete milestone'));
    await tester.pumpAndSettle();
    expect(find.text('Delete this milestone?'), findsOneWidget);

    // Cancel keeps milestone
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(find.text('Finish Ch1'), findsOneWidget);

    // Confirm removes milestone
    await tester.tap(find.byTooltip('Delete milestone'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm').last);
    await _pumpAsync(tester);
    expect(find.text('Finish Ch1'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('WeeklyMapPage keeps day-level repeatWeekly when another Hive-only block exists', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('rahyar_round1_weekly_'),
    );
    final hiveDb = await tester.runAsync(() => KonkoorDatabase.openAtPath(tempDir!.path));
    final driftDb = AppDatabase(NativeDatabase.memory());
    addTearDown(() async {
      await tester.runAsync(() async {
        await driftDb.close();
        if (hiveDb!.isOpen) await hiveDb.close();
        await Hive.close();
        if (tempDir!.existsSync()) tempDir.deleteSync(recursive: true);
      });
    });

    final now = DateTime.now();
    final todayIso = '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final dayIdx = (now.weekday + 1) % 7; // Saturday = 0
    final repo = _RootZoneKonkoorRepository(hiveDb!);

    await tester.runAsync(() async {
      await repo.markLegacyDriftMigrated();
      await driftDb.savePreference(
        'weekly.slots',
        jsonEncode([
          {
            'id': 'legacy-1',
            'dayIndex': dayIdx,
            'slotType': 'timed',
            'startTime': '08:00',
            'endTime': '09:00',
            'title': 'Legacy Slot',
            'repeatWeekly': true,
          },
        ]),
      );
      await repo.upsertSchedule(
        DailySchedule(
          id: todayIso,
          date: DateTime(now.year, now.month, now.day),
          dynamicColumns: repo.getEffectiveDefaultColumns(),
          blocks: [
            StudyBlock(
              id: 'legacy-1',
              subjectTitle: 'Legacy Slot',
              startMinutes: 480,
              endMinutes: 540,
              columnId: kColumnTimeSlotId,
            ),
            StudyBlock(
              id: 'hive-only-2',
              subjectTitle: 'Hive Only Repeating',
              startMinutes: 600,
              endMinutes: 660,
              columnId: kColumnTimeSlotId,
            ),
          ],
          repeatWeekly: true,
        ),
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(driftDb),
          konkoorDatabaseProvider.overrideWith((ref) async => hiveDb),
          konkoorRepositoryProvider.overrideWith((ref) async => repo),
        ],
        child: MaterialApp(
          theme: buildAppTheme(dark: true),
          locale: const Locale('fa'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('fa'), Locale('en')],
          home: const Scaffold(body: WeeklyMapPage()),
        ),
      ),
    );
    await _pumpAsync(tester, 6);

    await tester.ensureVisible(find.text('Legacy Slot').first);
    await tester.tap(find.text('Legacy Slot').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('weekly-repeat-toggle')));
    await tester.tap(find.byKey(const Key('weekly-repeat-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('weekly-slot-save')));
    await _pumpAsync(tester, 6);

    expect(repo.getSchedule(todayIso)?.repeatWeekly, isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  group('Review regression fixes', () {
    test('account switch cancels previous account native task reminders and alarms', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final t0 = DateTime.utc(2026, 12, 26, 10, 0);
      await db.into(db.tasks).insert(
        TasksCompanion.insert(id: 'a-t1', title: 'Old Task', createdAt: t0),
      );
      await db.into(db.alarms).insert(
        AlarmsCompanion.insert(id: 'a-al1', label: 'Old Alarm', hour: 6, minute: 0),
      );
      await db.savePreference(CloudSyncService.lastAccountPrefKey, 'account-a');

      final channelCalls = <String>[];
      const channel = MethodChannel('rahyar/platform');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            channelCalls.add('${call.method}:${(call.arguments as Map?)?['id']}');
            return null;
          });
      final prevPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = prevPlatform;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        db,
        (method, uri, headers, body) async => CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'hasMore': false,
            'nextOffset': null,
            'serverTime': '2026-12-28T10:00:00.000Z',
            'items': [],
          }),
        ),
      );
      addTearDown(backend.close);

      await CloudSyncService(db: db, backend: backend).syncNow(
        const CloudUser(id: 'account-b', email: 'b@example.com', name: 'Bob'),
      );
      expect(channelCalls, containsAll(['cancelTask:a-t1', 'cancelAlarm:a-al1']));
    });

    test('cloudUserProvider clears stale unscoped profile.subject when subject is empty for non-elementary grade', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.savePreference('profile.subject', 'علوم تجربی');
      await db.savePreference('profile.subject:u7', 'علوم تجربی');
      await db.savePreference('account.cf_token', 'tok-u7');

      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        db,
        (method, uri, headers, body) async => CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'user': {
              'id': 'u7',
              'email': 'u7@example.com',
              'name': 'Mina',
              'profile': {
                'name': 'Mina',
                'age': 13,
                'grade': '7',
                'gender': 'female',
                'avatar': 'cat',
                'subject': '',
              },
            },
          }),
        ),
      );
      addTearDown(backend.close);

      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          onlineBackendProvider.overrideWithValue(backend),
        ],
      );
      addTearDown(container.dispose);

      final user = await container.read(cloudUserProvider.future);
      expect(user?.id, 'u7');
      expect(user?.profile.grade, '7');
      final prefs = {
        for (final p in await db.select(db.appPreferences).get()) p.key: p.value,
      };
      expect(prefs['profile.subject:u7'], isNull);
      expect(prefs['profile.subject'], isNull);
    });

    test('CloudSyncService anchors pagination cursor, enforces study_sessions LWW, handles skewed tombstones, same-ms note edits, and empty [] prefs', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final t0 = DateTime.utc(2026, 12, 26, 10, 0);
      await db.savePreference('tools.habits', '[]');
      await db.into(db.studySessions).insert(
        StudySessionsCompanion.insert(
          id: 's-lww',
          subject: const Value('Math'),
          durationMinutes: 60,
          startedAt: t0,
        ),
      );
      await db.into(db.notes).insert(
        NotesCompanion.insert(
          id: 'n-same-ms',
          body: 'v1',
          updatedAt: t0,
        ),
      );
      await db.into(db.alarms).insert(
        AlarmsCompanion.insert(id: 'al-skew', label: 'Skew', hour: 7, minute: 0),
      );
      final futureIso = DateTime.now().toUtc().add(const Duration(minutes: 2)).toIso8601String();
      await db.savePreference(
        'sync.entity_meta:u-rev',
        jsonEncode({
          'alarms:al-skew': {'hash': 'old', 'updatedAt': futureIso},
        }),
      );

      final pushedBatches = <List<Map<String, dynamic>>>[];
      var syncRound = 0;
      final backend = CloudflareBackend(
        const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
        db,
        (method, uri, headers, body) async {
          if (method == 'GET' && uri.path == '/sync') {
            if (syncRound == 1) {
              final offset = uri.queryParameters['offset'];
              if (offset == null) {
                return CloudflareHttpResponse(
                  200,
                  jsonEncode({
                    'ok': true,
                    'hasMore': true,
                    'nextOffset': 1,
                    'serverTime': '2026-12-26T12:00:00.000Z',
                    'items': [
                      {
                        'entityType': 'habits',
                        'entityId': 'tools.habits',
                        'updatedAt': '2026-12-25T10:00:00.000Z',
                        'payload': {'raw': '[{"id":"h1","title":"Cloud Habit"}]'},
                      },
                    ],
                  }),
                );
              }
              return CloudflareHttpResponse(
                200,
                jsonEncode({
                  'ok': true,
                  'hasMore': false,
                  'nextOffset': null,
                  'serverTime': '2026-12-26T12:05:00.000Z',
                  'items': [
                    {
                      'entityType': 'study_sessions',
                      'entityId': 's-lww',
                      'updatedAt': t0.subtract(const Duration(hours: 1)).toIso8601String(),
                      'payload': {
                        'id': 's-lww',
                        'subject': 'Stale',
                        'durationMinutes': 15,
                        'startedAt': t0.toIso8601String(),
                      },
                    },
                  ],
                }),
              );
            }
            return CloudflareHttpResponse(
              200,
              jsonEncode({
                'ok': true,
                'hasMore': false,
                'nextOffset': null,
                'serverTime': '2026-12-26T12:10:00.000Z',
                'items': [],
              }),
            );
          }
          if (method == 'POST' && uri.path == '/sync') {
            final items = ((jsonDecode(body!) as Map<String, dynamic>)['items'] as List)
                .cast<Map<String, dynamic>>();
            pushedBatches.add(items);
            return CloudflareHttpResponse(
              200,
              jsonEncode({'ok': true, 'accepted': items.length}),
            );
          }
          return const CloudflareHttpResponse(404, '{}');
        },
      );
      addTearDown(backend.close);

      final sync = CloudSyncService(db: db, backend: backend);
      const user = CloudUser(id: 'u-rev', email: 'r@example.com', name: 'R');

      syncRound = 1;
      final res1 = await sync.syncNow(user);
      // Anchored to page 1's serverTime, not page 2's later serverTime.
      expect(res1.serverTime, '2026-12-26T12:00:00.000Z');
      // Empty '[]' placeholder must not block pulling cloud habits.
      final habitsPref = await (db.select(db.appPreferences)
            ..where((p) => p.key.equals('tools.habits')))
          .getSingle();
      expect(habitsPref.value, contains('Cloud Habit'));
      // Stale remote study_session must not overwrite newer local row.
      final session = await (db.select(db.studySessions)
            ..where((s) => s.id.equals('s-lww')))
          .getSingle();
      expect(session.durationMinutes, 60);

      // Edit note body with the exact same updatedAt timestamp and delete al-skew in the past.
      final firstNoteTs = pushedBatches.last
          .firstWhere((i) => i['entityId'] == 'n-same-ms')['updatedAt'] as String;
      await (db.update(db.notes)..where((n) => n.id.equals('n-same-ms'))).write(
        const NotesCompanion(body: Value('v2')),
      );
      await (db.delete(db.alarms)..where((a) => a.id.equals('al-skew'))).go();
      await CloudSyncService.recordTombstone(
        db,
        'alarms',
        'al-skew',
        deletedAt: t0,
      );

      syncRound = 2;
      await sync.syncNow(user);
      final pushedNote = pushedBatches.last.firstWhere((i) => i['entityId'] == 'n-same-ms');
      expect(
        DateTime.parse(pushedNote['updatedAt'] as String)
            .isAfter(DateTime.parse(firstNoteTs)),
        isTrue,
      );
      final pushedTombstone = pushedBatches.last.firstWhere((i) => i['entityId'] == 'al-skew');
      expect(pushedTombstone['deletedAt'], isNotNull);
      expect(
        DateTime.parse(pushedTombstone['deletedAt'] as String)
            .isAfter(DateTime.parse(futureIso)),
        isTrue,
      );

      // Subsequent sync must NOT re-push the same tombstone.
      syncRound = 3;
      await sync.syncNow(user);
      expect(pushedBatches.last.any((i) => i['entityId'] == 'al-skew'), isFalse);
    });

    testWidgets('EvidenceBasedCycleTracker detects duplicate day for UTC-encoded local midnight crossing', (tester) async {
      final now = DateTime.now();
      final localEarlyToday = DateTime(now.year, now.month, now.day, 0, 15);
      final rows = <Map<String, dynamic>>[
        {'id': 'c-utc', 'start': localEarlyToday.toUtc().toIso8601String(), 'cycleLength': 28, 'periodLength': 5},
      ];
      var saveCount = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(dark: true),
          home: Scaffold(
            body: SingleChildScrollView(
              child: EvidenceBasedCycleTracker(
                gender: 'female',
                english: false,
                rows: rows,
                onSave: (_) async => saveCount++,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('cycle-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('انتخاب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ذخیره'));
      await tester.pumpAndSettle();

      expect(saveCount, 0);
      expect(find.text('برای این روز قبلاً چرخه ثبت شده.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
