import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rahyar/data/local/app_database.dart';
import 'package:rahyar/data/online/leaderboard_repository.dart';
import 'package:rahyar/data/online/online_backend.dart';
import 'package:rahyar/data/repositories/providers.dart';

class RecordedRequest {
  const RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
  });

  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String? body;

  Map<String, dynamic> get jsonBody =>
      body == null ? const {} : jsonDecode(body!) as Map<String, dynamic>;
}

void main() {
  test('OnlineConfig.enabled supports CLOUDFLARE_API_URL and Appwrite fallback', () {
    const defaultConfig = OnlineConfig();
    expect(defaultConfig.cloudflareApiUrl, kDefaultCloudflareApiUrl);
    expect(defaultConfig.useCloudflare, isTrue);
    expect(defaultConfig.enabled, isTrue);

    expect(
      const OnlineConfig(cloudflareApiUrl: 'http://localhost:8787').enabled,
      isTrue,
    );
    expect(
      const OnlineConfig(cloudflareApiUrl: 'http://127.0.0.1:8787').enabled,
      isTrue,
    );
    expect(
      const OnlineConfig(cloudflareApiUrl: 'http://insecure.example.com').enabled,
      isFalse,
    );
    expect(
      const OnlineConfig(cloudflareApiUrl: '').enabled,
      isFalse,
    );
    expect(
      const OnlineConfig(
        cloudflareApiUrl: '',
        endpoint: 'https://fra.cloud.appwrite.io/v1',
        projectId: '123',
      ).useCloudflare,
      isFalse,
    );
    expect(
      const OnlineConfig(
        cloudflareApiUrl: '',
        endpoint: 'https://fra.cloud.appwrite.io/v1',
        projectId: '123',
      ).enabled,
      isTrue,
    );
    expect(
      const OnlineConfig(
        cloudflareApiUrl: '',
        endpoint: 'http://insecure/v1',
        projectId: '123',
      ).enabled,
      isFalse,
    );
  });

  test('providers wire CloudflareBackend and CloudflareLeaderboardRepository by default', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    addTearDown(container.dispose);

    final backend = container.read(onlineBackendProvider);
    final repo = container.read(leaderboardRepositoryProvider);
    expect(backend, isA<CloudflareBackend>());
    expect(repo, isA<CloudflareLeaderboardRepository>());
  });

  test('CloudflareBackend auth flow persists token and handles 401/signOut', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final requests = <RecordedRequest>[];
    var failMeWith401 = false;

    Future<CloudflareHttpResponse> sender(
      String method,
      Uri uri,
      Map<String, String> headers,
      String? body,
    ) async {
      requests.add(
        RecordedRequest(method: method, uri: uri, headers: headers, body: body),
      );
      if (uri.path == '/auth/send-code') {
        return const CloudflareHttpResponse(
          200,
          '{"ok":true,"challengeId":"chal-1","delivery":"email"}',
        );
      }
      if (uri.path == '/auth/verify-code') {
        return CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'token': 'tok-abc-123',
            'user': {
              'id': 'u-1',
              'email': 'student@example.com',
              'name': 'سارا',
              'profile': {
                'name': 'سارا',
                'age': 17,
                'grade': '12',
                'gender': 'female',
                'avatar': 'owl',
                'subject': 'علوم تجربی',
              },
            },
          }),
        );
      }
      if (uri.path == '/auth/me') {
        if (failMeWith401) {
          return const CloudflareHttpResponse(401, '{"error":"Unauthorized"}');
        }
        return CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'user': {
              'id': 'u-1',
              'email': 'student@example.com',
              'name': 'سارا',
              'profile': {'name': 'سارا', 'grade': '12'},
            },
          }),
        );
      }
      if (uri.path == '/auth/profile') {
        return CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'user': {
              'id': 'u-1',
              'email': 'student@example.com',
              'name': 'سارا احمدی',
              'profile': {
                'name': 'سارا احمدی',
                'age': 17,
                'grade': '12',
                'gender': 'female',
                'avatar': 'owl',
                'subject': 'علوم تجربی',
              },
            },
          }),
        );
      }
      if (uri.path == '/auth/sign-out') {
        return const CloudflareHttpResponse(200, '{"ok":true}');
      }
      return const CloudflareHttpResponse(404, '{"error":"Not found"}');
    }

    const config = OnlineConfig(cloudflareApiUrl: 'https://api.example.workers.dev');
    final backend = CloudflareBackend(config, db, sender);

    // No token yet -> returns null without network request
    expect(await backend.currentUser(), isNull);
    expect(requests, isEmpty);

    final challenge = await backend.sendCode(' Student@Example.com ');
    expect(challenge.userId, 'chal-1');
    expect(requests.last.jsonBody['email'], 'student@example.com');

    final user = await backend.verifyCode(challenge.userId, '۱۲۳۴۵۶');
    expect(user.id, 'u-1');
    expect(user.displayName, 'سارا');
    expect(requests.last.jsonBody['challengeId'], 'chal-1');
    expect(requests.last.jsonBody['email'], 'student@example.com');
    expect(requests.last.jsonBody['code'], '123456');

    // New backend instance restores persisted bearer token from AppDatabase
    final restoredBackend = CloudflareBackend(config, db, sender);
    final restoredUser = await restoredBackend.currentUser();
    expect(restoredUser, isNotNull);
    expect(restoredUser!.id, 'u-1');
    expect(requests.last.headers['Authorization'], 'Bearer tok-abc-123');

    final updated = await restoredBackend.updateName('سارا احمدی');
    expect(updated.displayName, 'سارا احمدی');
    expect(requests.last.method, 'PATCH');
    expect(requests.last.uri.path, '/auth/profile');

    // Sign out revokes token and clears local storage
    await restoredBackend.signOut();
    expect(requests.last.uri.path, '/auth/sign-out');
    expect(await restoredBackend.currentUser(), isNull);

    // 401 on /auth/me clears token cleanly
    await backend.verifyCode(
      (await backend.sendCode('student@example.com')).userId,
      '123456',
    );
    failMeWith401 = true;
    expect(await backend.currentUser(), isNull);
    expect(await backend.currentUser(), isNull);
  });

  test('CloudflareBackend write supports JSON whole-hour scores, legacy minutes, and watch cancels cleanly', () async {
    final requests = <RecordedRequest>[];
    var listCalls = 0;

    Future<CloudflareHttpResponse> sender(
      String method,
      Uri uri,
      Map<String, String> headers,
      String? body,
    ) async {
      requests.add(
        RecordedRequest(method: method, uri: uri, headers: headers, body: body),
      );
      if (method == 'GET' && uri.path == '/entries/messages') {
        listCalls++;
        return CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'entries': [
              {
                'id': 'm-$listCalls',
                'ownerId': 'u-1',
                'name': 'علی',
                'body': 'سلام دوستان',
                'parentId': 'general',
                'createdAt': '2026-12-26T10:00:00.000Z',
              },
            ],
          }),
        );
      }
      if (method == 'POST' && uri.path.startsWith('/entries/')) {
        return const CloudflareHttpResponse(201, '{"ok":true,"id":"e-1"}');
      }
      if (method == 'DELETE' && uri.path == '/entries/posts/p-1') {
        return const CloudflareHttpResponse(200, '{"ok":true}');
      }
      return const CloudflareHttpResponse(404, '{"error":"Not found"}');
    }

    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.example.workers.dev'),
      null,
      sender,
    );
    const user = CloudUser(id: 'u-1', email: 'a@b.com', name: 'علی');

    // Structured JSON whole-hour score payload
    final jsonScore = jsonEncode({'boardId': 'pomodoro', 'hours': 12});
    await backend.write('scores', user, jsonScore, parentId: 'pomodoro', id: 'u-1_123');
    expect(requests.last.uri.path, '/entries/scores');
    expect(requests.last.jsonBody['body'], jsonScore);
    expect(requests.last.jsonBody['parentId'], 'pomodoro');
    expect(requests.last.jsonBody['id'], 'u-1_123');

    // Legacy integer minutes score payload
    await backend.write('scores', user, '180', id: 'u-1');
    expect(requests.last.jsonBody['body'], '180');

    // Invalid scores and empty posts rejected
    await expectLater(
      backend.write('scores', user, '99999'),
      throwsArgumentError,
    );
    await expectLater(
      backend.write('scores', user, '{"boardId":"pomodoro","hours":-1}'),
      throwsArgumentError,
    );
    await expectLater(
      backend.write('posts', user, '   '),
      throwsArgumentError,
    );

    await backend.remove('posts', 'p-1');
    expect(requests.last.method, 'DELETE');
    expect(requests.last.uri.path, '/entries/posts/p-1');

    // Watch stream emits immediately and stops polling on cancel
    final emitted = <List<CloudEntry>>[];
    final sub = backend.watch('messages', parentId: 'general').listen(emitted.add);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(emitted, hasLength(1));
    expect(emitted.single.single.body, 'سلام دوستان');
    expect(requests.last.uri.queryParameters['parentId'], 'general');
    await sub.cancel();
    final callsAtCancel = listCalls;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(listCalls, callsAtCancel);
  });

  test('HybridLeaderboardRepository publishes whole hours and reads Top 10 via CloudflareBackend', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final storedEntries = <Map<String, dynamic>>[];

    Future<CloudflareHttpResponse> sender(
      String method,
      Uri uri,
      Map<String, String> headers,
      String? body,
    ) async {
      if (method == 'POST' && uri.path == '/entries/scores') {
        final payload = jsonDecode(body!) as Map<String, dynamic>;
        storedEntries.add({
          'id': payload['id'] ?? 'id-1',
          'ownerId': 'u-1',
          'name': 'سارا',
          'body': payload['body'],
          'parentId': payload['parentId'] ?? '',
          'createdAt': '2026-12-26T12:00:00.000Z',
        });
        return const CloudflareHttpResponse(201, '{"ok":true}');
      }
      if (method == 'GET' && uri.path == '/entries/scores') {
        return CloudflareHttpResponse(
          200,
          jsonEncode({'ok': true, 'entries': storedEntries}),
        );
      }
      return const CloudflareHttpResponse(404, '{"error":"Not found"}');
    }

    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.example.workers.dev'),
      db,
      sender,
    );
    final repo = HybridLeaderboardRepository(db: db, backend: backend);
    const user = CloudUser(id: 'u-1', email: 'sara@example.com', name: 'سارا');

    await repo.publishWholeHours(
      boardId: 'pomodoro',
      user: user,
      totalMinutes: 185, // 3 whole hours
    );

    final top = await repo.fetchTop10('pomodoro', currentUserId: 'u-1');
    expect(top, hasLength(1));
    expect(top.single.userId, 'u-1');
    expect(top.single.hours, 3);
    expect(top.single.isCurrentUser, isTrue);
  });

  test('CloudflareLeaderboardRepository publishes and fetches Top 10 via /leaderboard endpoints', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final requests = <RecordedRequest>[];

    Future<CloudflareHttpResponse> sender(
      String method,
      Uri uri,
      Map<String, String> headers,
      String? body,
    ) async {
      requests.add(
        RecordedRequest(method: method, uri: uri, headers: headers, body: body),
      );
      if (method == 'POST' && uri.path == '/leaderboard/publish') {
        return const CloudflareHttpResponse(200, '{"ok":true}');
      }
      if (method == 'GET' && uri.path == '/leaderboard/pomodoro') {
        return CloudflareHttpResponse(
          200,
          jsonEncode({
            'ok': true,
            'boardId': 'pomodoro',
            'entries': [
              {
                'userId': 'u-2',
                'boardId': 'pomodoro',
                'displayName': 'مریم',
                'hours': 9,
                'updatedAt': '2026-12-26T11:00:00.000Z',
              },
              {
                'userId': 'u-1',
                'boardId': 'pomodoro',
                'displayName': 'سارا',
                'hours': 4,
                'updatedAt': '2026-12-26T12:00:00.000Z',
              },
            ],
            'resetNotice': null,
          }),
        );
      }
      return const CloudflareHttpResponse(404, '{"error":"Not found"}');
    }

    final backend = CloudflareBackend(
      const OnlineConfig(cloudflareApiUrl: 'https://api.example.workers.dev'),
      db,
      sender,
    );
    final repo = CloudflareLeaderboardRepository(db: db, backend: backend);
    const user = CloudUser(id: 'u-1', email: 'sara@example.com', name: 'سارا');

    await repo.publishWholeHours(
      boardId: 'pomodoro',
      user: user,
      totalMinutes: 245, // 4 whole hours
    );
    final publishReq = requests.firstWhere(
      (r) => r.method == 'POST' && r.uri.path == '/leaderboard/publish',
    );
    expect(publishReq.jsonBody['boardId'], 'pomodoro');
    expect(publishReq.jsonBody['hours'], 4);

    final top = await repo.fetchTop10('pomodoro', currentUserId: 'u-1');
    expect(top.map((e) => e.userId).toList(), ['u-2', 'u-1']);
    expect(top[0].hours, 9);
    expect(top[1].hours, 4);
    expect(top[1].isCurrentUser, isTrue);
  });

  test('onlineError maps CloudflareApiException status codes', () {
    expect(
      onlineError(const CloudflareApiException(429, 'rate limit'), english: true),
      contains('Too many requests'),
    );
    expect(
      onlineError(const CloudflareApiException(401, 'bad otp'), english: true),
      contains('Invalid or expired code'),
    );
    expect(
      onlineError(const CloudflareApiException(403, 'locked'), english: true),
      contains('Not enough permissions'),
    );
  });

  test('CloudflareBackend default HttpClient sender handles UTF-8 Persian JSON round-trip over localhost', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));

    String? receivedBody;
    server.listen((request) async {
      receivedBody = await utf8.decoder.bind(request).join();
      request.response.statusCode = 201;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'ok': true, 'id': 'e-persian'}));
      await request.response.close();
    });

    final backend = CloudflareBackend(
      OnlineConfig(cloudflareApiUrl: 'http://127.0.0.1:${server.port}'),
    );
    addTearDown(backend.close);
    const user = CloudUser(id: 'u-1', email: 'a@b.com', name: 'سارا');
    await backend.write('posts', user, 'سلام دنیا! مطالعه امروز عالی بود.');

    expect(receivedBody, isNotNull);
    final decoded = jsonDecode(receivedBody!) as Map<String, dynamic>;
    expect(decoded['body'], 'سلام دنیا! مطالعه امروز عالی بود.');
  });
}
