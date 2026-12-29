// ignore_for_file: deprecated_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/cloud_sync_service.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';
import 'package:rahyar/features/feature_pages.dart';
import 'package:rahyar/features/online/account_page.dart';

void main() {
  test('onlineError distinguishes server errors from network failures', () {
    final serverErr = onlineError(
      const CloudflareApiException(502, 'Email delivery service unavailable'),
      english: true,
    );
    expect(serverErr, contains('502'));
    expect(serverErr.toLowerCase(), contains('server error'));

    final serverErrFa = onlineError(
      const CloudflareApiException(500, 'Internal error'),
      english: false,
    );
    expect(serverErrFa, contains('500'));
    expect(serverErrFa, contains('خطای سرور'));

    final netErr = onlineError(
      const SocketException('Connection refused'),
      english: false,
    );
    expect(netErr, contains('اتصال اینترنت'));

    final timeoutErr = onlineError(
      TimeoutException('timed out'),
      english: true,
    );
    expect(timeoutErr.toLowerCase(), contains('timed out'));
  });

  test('CloudSyncService skips offline users and syncs push/pull with LWW', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await db.into(db.tasks).insert(
      TasksCompanion.insert(
        id: 't-local',
        title: 'Local Task',
        createdAt: DateTime.utc(2026, 12, 26, 10, 0),
      ),
    );
    await db.savePreference('tools.habits', '[{"id":"h1","title":"Read","days":[]}]');

    final calls = <({String method, String path, Map<String, dynamic>? body})>[];
    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (method, uri, headers, body) async {
        final decoded = body == null ? null : jsonDecode(body) as Map<String, dynamic>;
        calls.add((method: method, path: uri.path, body: decoded));
        if (method == 'POST' && uri.path == '/sync') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'accepted': (decoded?['items'] as List).length,
              'serverTime': '2026-12-26T12:00:00.000Z',
            }),
          );
        }
        if (method == 'GET' && uri.path == '/sync') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'serverTime': '2026-12-26T12:00:01.000Z',
              'items': [
                {
                  'entityType': 'tasks',
                  'entityId': 't-remote',
                  'updatedAt': '2026-12-26T11:00:00.000Z',
                  'deletedAt': null,
                  'payload': {
                    'id': 't-remote',
                    'title': 'Synced From Cloud',
                    'completed': true,
                    'completedAt': '2026-12-26T11:00:00.000Z',
                    'createdAt': '2026-12-26T09:00:00.000Z',
                  },
                },
                {
                  'entityType': 'tasks',
                  'entityId': 't-local',
                  'updatedAt': '2026-12-26T08:00:00.000Z', // older than local
                  'deletedAt': null,
                  'payload': {
                    'id': 't-local',
                    'title': 'Stale Cloud Title',
                    'completed': false,
                    'createdAt': '2026-12-26T08:00:00.000Z',
                  },
                },
              ],
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );
    addTearDown(backend.close);

    final syncService = CloudSyncService(db: db, backend: backend);

    // Offline user is skipped cleanly
    final offlineResult = await syncService.syncNow(
      const CloudUser(
        id: 'u1',
        email: 'a@b.com',
        name: 'Ali',
        isOffline: true,
      ),
    );
    expect(offlineResult.skippedOffline, isTrue);
    expect(calls, isEmpty);

    // Online user pushes local items and pulls remote items with LWW
    final onlineResult = await syncService.syncNow(
      const CloudUser(
        id: 'u1',
        email: 'a@b.com',
        name: 'Ali',
        isOffline: false,
      ),
    );
    expect(onlineResult.skippedOffline, isFalse);
    expect(onlineResult.pushed, 2); // 1 task + 1 habit pref
    expect(onlineResult.pulled, 1); // only t-remote applied; stale t-local ignored

    final allTasks = await db.select(db.tasks).get();
    final local = allTasks.firstWhere((t) => t.id == 't-local');
    final remote = allTasks.firstWhere((t) => t.id == 't-remote');
    expect(local.title, 'Local Task');
    expect(remote.title, 'Synced From Cloud');
    expect(remote.completed, isTrue);

    // Second sync without local edits must reuse stored updatedAt for unchanged habits,
    // and ignore stale remote habits older than the local meta updatedAt.
    final firstPushItems = (calls.firstWhere((c) => c.method == 'POST').body!['items'] as List)
        .cast<Map<String, dynamic>>();
    final firstHabitsUpdatedAt = firstPushItems
        .firstWhere((i) => i['entityType'] == 'habits')['updatedAt'] as String;

    await syncService.syncNow(
      const CloudUser(
        id: 'u1',
        email: 'a@b.com',
        name: 'Ali',
        isOffline: false,
      ),
    );
    final secondPushItems = (calls.where((c) => c.method == 'POST').last.body!['items'] as List)
        .cast<Map<String, dynamic>>();
    final secondHabitsUpdatedAt = secondPushItems
        .firstWhere((i) => i['entityType'] == 'habits')['updatedAt'] as String;
    expect(secondHabitsUpdatedAt, firstHabitsUpdatedAt);
  });

  test('CloudSyncService ignores stale remote preference & project updates via LWW', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await db.savePreference('tools.habits', '[{"id":"h1","title":"Local Newer","days":["2026-12-26"]}]');
    await db.into(db.projects).insert(
      ProjectsCompanion.insert(id: 'p1', name: 'Local Project'),
    );

    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (method, uri, headers, body) async {
        if (method == 'POST' && uri.path == '/sync') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({'ok': true, 'accepted': 2, 'serverTime': '2026-12-26T12:00:00.000Z'}),
          );
        }
        if (method == 'GET' && uri.path == '/sync') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'serverTime': '2026-12-26T12:00:01.000Z',
              'items': [
                {
                  'entityType': 'habits',
                  'entityId': 'tools.habits',
                  'updatedAt': '2020-01-01T00:00:00.000Z', // stale!
                  'deletedAt': null,
                  'payload': {'raw': '[{"id":"h1","title":"Stale Remote"}]'},
                },
                {
                  'entityType': 'projects',
                  'entityId': 'p1',
                  'updatedAt': '2020-01-01T00:00:00.000Z', // stale!
                  'deletedAt': null,
                  'payload': {'id': 'p1', 'name': 'Stale Remote Project'},
                },
              ],
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );
    addTearDown(backend.close);

    final syncService = CloudSyncService(db: db, backend: backend);
    final res = await syncService.syncNow(
      const CloudUser(id: 'u1', email: 'a@b.com', name: 'Ali', isOffline: false),
    );
    expect(res.pulled, 0);

    final pref = await (db.select(db.appPreferences)
          ..where((p) => p.key.equals('tools.habits')))
        .getSingle();
    expect(pref.value, contains('Local Newer'));

    final proj = await (db.select(db.projects)..where((p) => p.id.equals('p1'))).getSingle();
    expect(proj.name, 'Local Project');
  });

  testWidgets('AccountPage shows honest notice when delivery is pending_email_config', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (method, uri, headers, body) async {
        if (method == 'POST' && uri.path == '/auth/send-code') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'challengeId': 'ch-1',
              'delivery': 'pending_email_config',
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );
    addTearDown(backend.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          onlineBackendProvider.overrideWithValue(backend),
          cloudUserProvider.overrideWith((ref) async => null),
        ],
        child: const MaterialApp(home: Scaffold(body: AccountPage())),
      ),
    );
    await tester.pumpAndSettle();

    final otpSwitch = find.byKey(const Key('auth-otp-switch'));
    await tester.ensureVisible(otpSwitch);
    await tester.tap(otpSwitch);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'student@example.com');
    await tester.tap(find.byType(FilledButton).first);
    await tester.pumpAndSettle();

    expect(find.textContaining('RESEND_API_KEY'), findsOneWidget);
    expect(find.textContaining('کد به ایمیلت ارسال شد'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('TasksPage rapid double-tap on repeating task never spawns duplicate children', (
    tester,
  ) async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    await tester.runAsync(() async {
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 'repeat-1',
          title: 'Daily Review',
          createdAt: DateTime(2026, 12, 26, 9, 0),
          dueAt: Value(DateTime(2026, 12, 26, 18, 0)),
        ),
      );
      await db.savePreference(
        'taskConfig:repeat-1',
        jsonEncode({'repeat': 'daily', 'tags': ''}),
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: Scaffold(body: TasksPage())),
      ),
    );
    await tester.pumpAndSettle();

    // Tap checkbox twice rapidly without settling in between
    final checkbox = find.byType(Checkbox).first;
    await tester.ensureVisible(checkbox);
    await tester.pumpAndSettle();
    await tester.tap(checkbox);
    await tester.tap(checkbox);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    await tester.pumpAndSettle();

    final tasksAfter = await tester.runAsync(() => db.select(db.tasks).get());
    expect(tasksAfter, hasLength(2)); // original + exactly 1 next occurrence
    expect(tasksAfter!.where((t) => t.title == 'Daily Review'), hasLength(2));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('TasksPage unchecking and re-checking repeating task never spawns duplicates', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(() => tester.runAsync(db.close));

    await tester.runAsync(() async {
      await db.into(db.tasks).insert(
        TasksCompanion.insert(
          id: 'repeat-2',
          title: 'Daily Vocab',
          createdAt: DateTime(2026, 12, 26, 9, 0),
          dueAt: Value(DateTime(2026, 12, 26, 18, 0)),
        ),
      );
      await db.savePreference(
        'taskConfig:repeat-2',
        jsonEncode({'repeat': 'daily', 'tags': ''}),
      );
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: const MaterialApp(home: Scaffold(body: TasksPage())),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Check -> spawns 1 child
    await tester.tap(find.byType(Checkbox).first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
    await tester.pumpAndSettle();
    var tasks = await tester.runAsync(() => db.select(db.tasks).get());
    expect(tasks, hasLength(2));

    // 2. Uncheck the completed parent task
    final completedCheckbox = find.byWidgetPredicate(
      (w) => w is Checkbox && w.value == true,
    );
    expect(completedCheckbox, findsOneWidget);
    await tester.tap(completedCheckbox);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
    await tester.pumpAndSettle();
    tasks = await tester.runAsync(() => db.select(db.tasks).get());
    expect(tasks!.where((t) => t.completed), isEmpty);

    // 3. Re-check the parent task -> must NOT spawn a 3rd task
    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 250)));
    await tester.pumpAndSettle();
    tasks = await tester.runAsync(() => db.select(db.tasks).get());
    expect(tasks, hasLength(2));
    expect(tasks!.where((t) => t.completed), hasLength(1));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  test('CloudSyncService isolates accounts on switch without pushing previous account data', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    // Seed Account A's local data across tables and unscoped prefs
    await db.into(db.tasks).insert(
      TasksCompanion.insert(
        id: 'a-task',
        title: 'Account A Secret Task',
        createdAt: DateTime.utc(2026, 12, 26, 10, 0),
      ),
    );
    await db.into(db.alarms).insert(
      AlarmsCompanion.insert(
        id: 'a-alarm',
        label: 'A Alarm',
        hour: 6,
        minute: 30,
      ),
    );
    await db.into(db.books).insert(
      BooksCompanion.insert(
        id: 'a-book',
        title: 'A Book',
        grade: '12',
      ),
    );
    await db.savePreference('tools.habits', '[{"id":"a-h1","title":"A Habit"}]');
    await db.savePreference('taskConfig:a-task', '{"repeat":"daily"}');
    await db.savePreference('project.meta:a-p1', '{"icon":"book"}');
    await db.savePreference('note.meta:a-n1', '{"color":"blue"}');
    await db.savePreference(CloudSyncService.lastAccountPrefKey, 'account-a');

    final postCalls = <Map<String, dynamic>>[];
    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (method, uri, headers, body) async {
        if (method == 'POST' && uri.path == '/sync') {
          postCalls.add(jsonDecode(body!) as Map<String, dynamic>);
          return CloudflareHttpResponse(
            200,
            jsonEncode({'ok': true, 'accepted': 0}),
          );
        }
        if (method == 'GET' && uri.path == '/sync') {
          // Account B has its own task in D1
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'hasMore': false,
              'nextOffset': null,
              'serverTime': '2026-12-26T15:00:00.000Z',
              'items': [
                {
                  'entityType': 'tasks',
                  'entityId': 'b-task',
                  'updatedAt': '2026-12-26T14:00:00.000Z',
                  'deletedAt': null,
                  'payload': {
                    'id': 'b-task',
                    'title': 'Account B Cloud Task',
                    'completed': false,
                    'createdAt': '2026-12-26T14:00:00.000Z',
                  },
                },
              ],
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );
    addTearDown(backend.close);

    final syncService = CloudSyncService(db: db, backend: backend);
    final result = await syncService.syncNow(
      const CloudUser(id: 'account-b', email: 'b@example.com', name: 'Bob'),
    );

    expect(result.accountSwitched, isTrue);
    expect(result.pushed, 0);
    expect(postCalls, isEmpty); // Account A data MUST NOT be pushed to Account B!
    expect(result.pulled, 1);

    final tasks = await db.select(db.tasks).get();
    expect(tasks.map((t) => t.id), ['b-task']);
    expect(await db.select(db.alarms).get(), isEmpty);
    expect(await db.select(db.books).get(), isEmpty);

    final prefs = await db.select(db.appPreferences).get();
    final prefMap = {for (final p in prefs) p.key: p.value};
    expect(prefMap['tools.habits'], isNull);
    expect(prefMap['taskConfig:a-task'], isNull);
    expect(prefMap['project.meta:a-p1'], isNull);
    expect(prefMap['note.meta:a-n1'], isNull);
    expect(prefMap[CloudSyncService.lastAccountPrefKey], 'account-b');
  });

  test('CloudSyncService bumps task updatedAt on local uncheck/edit and ignores stale cloud revert', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    await db.into(db.tasks).insert(
      TasksCompanion.insert(
        id: 't1',
        title: 'Study Math',
        completed: const Value(true),
        completedAt: Value(DateTime.utc(2026, 12, 26, 10, 0)),
        createdAt: DateTime.utc(2026, 12, 26, 8, 0),
      ),
    );

    final pushedItems = <List<Map<String, dynamic>>>[];
    var serveStaleCompletedTask = false;
    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (method, uri, headers, body) async {
        if (method == 'POST' && uri.path == '/sync') {
          final items = ((jsonDecode(body!) as Map<String, dynamic>)['items'] as List)
              .cast<Map<String, dynamic>>();
          pushedItems.add(items);
          return CloudflareHttpResponse(
            200,
            jsonEncode({'ok': true, 'accepted': items.length}),
          );
        }
        if (method == 'GET' && uri.path == '/sync') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({
              'ok': true,
              'hasMore': false,
              'nextOffset': null,
              'serverTime': '2026-12-26T12:00:00.000Z',
              'items': serveStaleCompletedTask
                  ? [
                      {
                        'entityType': 'tasks',
                        'entityId': 't1',
                        'updatedAt': '2026-12-26T10:00:00.000Z', // stale!
                        'deletedAt': null,
                        'payload': {
                          'id': 't1',
                          'title': 'Study Math',
                          'completed': true,
                          'completedAt': '2026-12-26T10:00:00.000Z',
                          'createdAt': '2026-12-26T08:00:00.000Z',
                        },
                      },
                    ]
                  : [],
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );
    addTearDown(backend.close);

    final syncService = CloudSyncService(db: db, backend: backend);
    const user = CloudUser(id: 'u1', email: 'u1@example.com', name: 'Ali');

    // Initial sync records completed task hash and timestamp
    await syncService.syncNow(user);
    final firstUpdatedAt = pushedItems.last.first['updatedAt'] as String;
    expect(firstUpdatedAt, '2026-12-26T10:00:00.000Z');

    // User unchecks the task locally (completedAt becomes null)
    await (db.update(db.tasks)..where((t) => t.id.equals('t1'))).write(
      const TasksCompanion(
        completed: Value(false),
        completedAt: Value(null),
      ),
    );
    serveStaleCompletedTask = true;
    await syncService.syncNow(user);

    final secondItem = pushedItems.last.first;
    expect(secondItem['payload']['completed'], isFalse);
    expect(
      DateTime.parse(secondItem['updatedAt'] as String)
          .isAfter(DateTime.parse(firstUpdatedAt)),
      isTrue,
    );

    // Local unchecked state must NOT be reverted by stale cloud task
    final afterTask = await (db.select(db.tasks)..where((t) => t.id.equals('t1')))
        .getSingle();
    expect(afterTask.completed, isFalse);
  });

  test('CloudSyncService paginates GET /sync and syncs alarms, books, and metadata prefs', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    final requestedOffsets = <String?>[];
    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.rahyar.test'),
      db,
      (method, uri, headers, body) async {
        if (method == 'POST' && uri.path == '/sync') {
          return CloudflareHttpResponse(
            200,
            jsonEncode({'ok': true, 'accepted': 0}),
          );
        }
        if (method == 'GET' && uri.path == '/sync') {
          final offset = uri.queryParameters['offset'];
          requestedOffsets.add(offset);
          if (offset == null) {
            return CloudflareHttpResponse(
              200,
              jsonEncode({
                'ok': true,
                'hasMore': true,
                'nextOffset': 2,
                'serverTime': '2026-12-26T12:00:00.000Z',
                'items': [
                  {
                    'entityType': 'alarms',
                    'entityId': 'al1',
                    'updatedAt': '2026-12-26T10:00:00.000Z',
                    'payload': {
                      'id': 'al1',
                      'label': 'Wake Up',
                      'hour': 7,
                      'minute': 15,
                      'enabled': true,
                    },
                  },
                  {
                    'entityType': 'books',
                    'entityId': 'bk1',
                    'updatedAt': '2026-12-26T10:01:00.000Z',
                    'payload': {
                      'id': 'bk1',
                      'title': 'Calculus',
                      'grade': '12',
                      'subject': 'Math',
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
              'serverTime': '2026-12-26T12:00:01.000Z',
              'items': [
                {
                  'entityType': 'task_configs',
                  'entityId': 'taskConfig:t1',
                  'updatedAt': '2026-12-26T10:02:00.000Z',
                  'payload': {'raw': '{"repeat":"weekly"}'},
                },
                {
                  'entityType': 'project_metas',
                  'entityId': 'project.meta:p1',
                  'updatedAt': '2026-12-26T10:03:00.000Z',
                  'payload': {'raw': '{"priority":"high"}'},
                },
                {
                  'entityType': 'note_metas',
                  'entityId': 'note.meta:n1',
                  'updatedAt': '2026-12-26T10:04:00.000Z',
                  'payload': {'raw': '{"color":"amber"}'},
                },
              ],
            }),
          );
        }
        return const CloudflareHttpResponse(404, '{}');
      },
    );
    addTearDown(backend.close);

    final syncService = CloudSyncService(db: db, backend: backend);
    final res = await syncService.syncNow(
      const CloudUser(id: 'u1', email: 'u1@example.com', name: 'Ali'),
    );

    expect(requestedOffsets, [null, '2']);
    expect(res.pulled, 5);

    expect((await db.select(db.alarms).get()).single.label, 'Wake Up');
    expect((await db.select(db.books).get()).single.title, 'Calculus');

    final prefs = {for (final p in await db.select(db.appPreferences).get()) p.key: p.value};
    expect(prefs['taskConfig:t1'], '{"repeat":"weekly"}');
    expect(prefs['project.meta:p1'], '{"priority":"high"}');
    expect(prefs['note.meta:n1'], '{"color":"amber"}');
  });
}
