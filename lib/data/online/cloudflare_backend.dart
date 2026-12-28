import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../local/app_database.dart';
import 'online_backend.dart';

class CloudflareApiException implements Exception {
  const CloudflareApiException(
    this.statusCode,
    this.message, {
    this.remainingDays,
  });

  final int statusCode;
  final String message;
  final int? remainingDays;

  @override
  String toString() => remainingDays != null
      ? 'CloudflareApiException($statusCode, remainingDays=$remainingDays): $message'
      : 'CloudflareApiException($statusCode): $message';
}

class CloudflareHttpResponse {
  const CloudflareHttpResponse(this.statusCode, this.body);

  final int statusCode;
  final String body;
}

typedef CloudflareHttpSender =
    Future<CloudflareHttpResponse> Function(
      String method,
      Uri uri,
      Map<String, String> headers,
      String? body,
    );

Future<CloudflareHttpResponse> _sendWithClient(
  HttpClient client,
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body, {
  Duration timeout = const Duration(seconds: 12),
}) async {
  HttpClientRequest? request;
  try {
    request = await client.openUrl(method, uri).timeout(timeout);
    headers.forEach(request.headers.set);
    if (body != null) {
      final bytes = utf8.encode(body);
      request.headers.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close().timeout(timeout);
    final responseBody = await utf8.decoder
        .bind(response)
        .join()
        .timeout(timeout);
    return CloudflareHttpResponse(response.statusCode, responseBody);
  } on TimeoutException {
    request?.abort();
    rethrow;
  }
}

class CloudflareBackend implements OnlineBackend {
  CloudflareBackend(
    this.config, [
    this._db,
    CloudflareHttpSender? sender,
  ]) : _customSender = sender;

  final OnlineConfig config;
  final AppDatabase? _db;
  final CloudflareHttpSender? _customSender;
  HttpClient? _httpClient;

  Future<CloudflareHttpResponse> _send(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body, {
    Duration timeout = const Duration(seconds: 12),
  }) {
    final custom = _customSender;
    if (custom != null) {
      return custom(method, uri, headers, body).timeout(timeout);
    }
    final client = _httpClient ??=
        (HttpClient()..connectionTimeout = const Duration(seconds: 12));
    return _sendWithClient(
      client,
      method,
      uri,
      headers,
      body,
      timeout: timeout,
    );
  }

  void close() {
    _httpClient?.close(force: true);
    _httpClient = null;
  }

  static const _tokenPrefKey = 'account.cf_token';
  static const collections = {
    'posts',
    'comments',
    'likes',
    'messages',
    'rooms',
    'members',
    'scores',
  };

  String? _token;
  bool _tokenLoaded = false;
  final Map<String, String> _pendingChallenges = <String, String>{};
  String? _lastChallengeId;

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final base = Uri.parse(config.cloudflareApiUrl.trim());
    final basePath = base.path.endsWith('/')
        ? base.path.substring(0, base.path.length - 1)
        : base.path;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return base.replace(
      path: '$basePath$cleanPath',
      queryParameters: queryParameters == null || queryParameters.isEmpty
          ? null
          : queryParameters,
    );
  }

  void _checkCollection(String collection) {
    if (!collections.contains(collection)) {
      throw ArgumentError('Unknown collection');
    }
  }

  Future<String?> _getToken() async {
    if (_tokenLoaded) return _token;
    _tokenLoaded = true;
    if (_db == null) return _token;
    try {
      final rows = await (_db.select(
        _db.appPreferences,
      )..where((p) => p.key.equals(_tokenPrefKey))).get();
      final value = rows.isEmpty ? '' : rows.single.value.trim();
      _token = value.isEmpty ? null : value;
    } catch (_) {
      // Best-effort token restore.
    }
    return _token;
  }

  Future<void> _saveToken(String? token) async {
    final clean = token?.trim();
    _token = (clean == null || clean.isEmpty) ? null : clean;
    _tokenLoaded = true;
    if (_db == null) return;
    try {
      await _db.savePreference(_tokenPrefKey, _token ?? '');
    } catch (_) {
      // Best-effort token persistence.
    }
  }

  Future<Map<String, dynamic>> requestJson(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    bool includeAuth = true,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    final headers = <String, String>{
      'Accept': 'application/json',
      if (body != null) 'Content-Type': 'application/json; charset=utf-8',
      ...?extraHeaders,
    };
    if (includeAuth) {
      final token = await _getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }

    final response = await _send(
      method,
      _uri(path, queryParameters),
      headers,
      body == null ? null : jsonEncode(body),
      timeout: timeout,
    );

    Map<String, dynamic> decoded = const <String, dynamic>{};
    if (response.body.trim().isNotEmpty) {
      try {
        final raw = jsonDecode(response.body);
        if (raw is Map<String, dynamic>) {
          decoded = raw;
        } else if (raw is Map) {
          decoded = Map<String, dynamic>.from(raw);
        }
      } catch (_) {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          throw CloudflareApiException(
            response.statusCode,
            'Invalid JSON response',
          );
        }
      }
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final msg = '${decoded['error'] ?? decoded['message'] ?? 'HTTP ${response.statusCode}'}';
      final remainingDays = (decoded['remainingDays'] as num?)?.toInt();
      throw CloudflareApiException(
        response.statusCode,
        msg,
        remainingDays: remainingDays,
      );
    }

    return decoded;
  }

  CloudUser _parseUser(Map<String, dynamic> rawUser) {
    final profileRaw = rawUser['profile'];
    final profileMap = profileRaw is Map ? profileRaw : const <dynamic, dynamic>{};
    final name = '${rawUser['name'] ?? ''}';
    return CloudUser(
      id: '${rawUser['id'] ?? ''}',
      email: '${rawUser['email'] ?? ''}',
      name: name,
      profile: UserProfile.fromMap(profileMap, name: name),
    );
  }

  CloudEntry _parseEntry(Map<String, dynamic> raw) {
    return CloudEntry(
      id: '${raw['id'] ?? ''}',
      ownerId: '${raw['ownerId'] ?? ''}',
      name: '${raw['name'] ?? 'همراه راهیار'}',
      body: '${raw['body'] ?? ''}',
      parentId: '${raw['parentId'] ?? ''}',
      createdAt:
          DateTime.tryParse('${raw['createdAt'] ?? ''}') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  @override
  Future<CloudUser?> currentUser() async {
    final token = await _getToken();
    if (token == null || token.isEmpty) return null;
    try {
      final data = await requestJson(
        'GET',
        '/auth/me',
        timeout: const Duration(seconds: 5),
      );
      final rawUser = data['user'];
      if (rawUser is Map<String, dynamic>) {
        return _parseUser(rawUser);
      }
      if (rawUser is Map) {
        return _parseUser(Map<String, dynamic>.from(rawUser));
      }
      return null;
    } on CloudflareApiException catch (error) {
      if (error.statusCode == 401) {
        await _saveToken(null);
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<EmailChallenge> sendCode(String email) async {
    final normalized = normalizeEmail(email);
    if (!validEmail(normalized)) throw ArgumentError('Invalid email');
    final data = await requestJson(
      'POST',
      '/auth/send-code',
      body: {'email': normalized},
      includeAuth: false,
    );
    final challengeId = '${data['challengeId'] ?? ''}'.trim();
    if (challengeId.isEmpty) {
      throw const CloudflareApiException(502, 'Missing challengeId');
    }
    _pendingChallenges[challengeId] = normalized;
    _lastChallengeId = challengeId;
    final phrase = '${data['phrase'] ?? data['devCode'] ?? ''}';
    final delivery = '${data['delivery'] ?? ''}';
    return EmailChallenge(challengeId, phrase, delivery: delivery);
  }

  @override
  Future<CloudUser> verifyCode(String userId, String code) async {
    final normalizedCode = normalizeEmailCode(code);
    if (!RegExp(r'^\d{6}$').hasMatch(normalizedCode)) {
      throw ArgumentError('Invalid code');
    }

    String challengeId = userId.trim();
    String? email = _pendingChallenges[challengeId];
    if (email == null) {
      final maybeEmail = normalizeEmail(userId);
      if (validEmail(maybeEmail)) {
        email = maybeEmail;
        challengeId = _lastChallengeId ?? '';
      }
    }
    if (email == null || !validEmail(email)) {
      throw ArgumentError('Invalid email challenge');
    }

    final data = await requestJson(
      'POST',
      '/auth/verify-code',
      body: {
        if (challengeId.isNotEmpty) 'challengeId': challengeId,
        'email': email,
        'code': normalizedCode,
      },
      includeAuth: false,
    );

    final token = '${data['token'] ?? ''}'.trim();
    if (token.isEmpty) {
      throw const CloudflareApiException(502, 'Missing session token');
    }
    await _saveToken(token);
    _pendingChallenges.remove(challengeId);

    final rawUser = data['user'];
    if (rawUser is Map<String, dynamic>) {
      return _parseUser(rawUser);
    }
    if (rawUser is Map) {
      return _parseUser(Map<String, dynamic>.from(rawUser));
    }
    throw const CloudflareApiException(502, 'Missing user payload');
  }

  Future<CloudUser> _parseAuthSessionResponse(Map<String, dynamic> data) async {
    final token = '${data['token'] ?? ''}'.trim();
    if (token.isEmpty) {
      throw const CloudflareApiException(502, 'Missing session token');
    }
    await _saveToken(token);
    final rawUser = data['user'];
    if (rawUser is Map<String, dynamic>) {
      return _parseUser(rawUser);
    }
    if (rawUser is Map) {
      return _parseUser(Map<String, dynamic>.from(rawUser));
    }
    throw const CloudflareApiException(502, 'Missing user payload');
  }

  @override
  Future<CloudUser> registerWithPassword({
    required String email,
    required String password,
    String name = '',
  }) async {
    final normalized = normalizeEmail(email);
    if (!validEmail(normalized)) throw ArgumentError('Invalid email');
    if (password.length < 8) throw ArgumentError('Password too short');
    final data = await requestJson(
      'POST',
      '/auth/register',
      body: {
        'email': normalized,
        'password': password,
        if (name.trim().isNotEmpty) 'name': name.trim(),
      },
      includeAuth: false,
    );
    return _parseAuthSessionResponse(data);
  }

  @override
  Future<CloudUser> loginWithPassword({
    required String email,
    required String password,
  }) async {
    final normalized = normalizeEmail(email);
    if (!validEmail(normalized) || password.isEmpty) {
      throw ArgumentError('Invalid email or password');
    }
    final data = await requestJson(
      'POST',
      '/auth/login',
      body: {'email': normalized, 'password': password},
      includeAuth: false,
    );
    return _parseAuthSessionResponse(data);
  }

  @override
  Future<EmailChallenge> requestPasswordReset(String email) async {
    final normalized = normalizeEmail(email);
    if (!validEmail(normalized)) throw ArgumentError('Invalid email');
    final data = await requestJson(
      'POST',
      '/auth/forgot-password',
      body: {'email': normalized},
      includeAuth: false,
    );
    final phrase = '${data['devCode'] ?? ''}';
    final delivery = '${data['delivery'] ?? ''}';
    return EmailChallenge(normalized, phrase, delivery: delivery);
  }

  @override
  Future<CloudUser> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final normalized = normalizeEmail(email);
    final normalizedCode = normalizeEmailCode(code);
    if (!validEmail(normalized) || !RegExp(r'^\d{6}$').hasMatch(normalizedCode)) {
      throw ArgumentError('Invalid email or code');
    }
    if (newPassword.length < 8) throw ArgumentError('Password too short');
    final data = await requestJson(
      'POST',
      '/auth/reset-password',
      body: {
        'email': normalized,
        'code': normalizedCode,
        'newPassword': newPassword,
      },
      includeAuth: false,
    );
    return _parseAuthSessionResponse(data);
  }

  @override
  Future<CloudUser> updateName(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty || trimmed.length > 60) {
      throw ArgumentError('Invalid name');
    }
    final data = await requestJson(
      'PATCH',
      '/auth/profile',
      body: {'name': trimmed},
    );
    final rawUser = data['user'];
    if (rawUser is Map<String, dynamic>) {
      return _parseUser(rawUser);
    }
    if (rawUser is Map) {
      return _parseUser(Map<String, dynamic>.from(rawUser));
    }
    throw const CloudflareApiException(502, 'Missing user payload');
  }

  @override
  Future<CloudUser> updateProfile(UserProfile profile) async {
    if (!profile.complete) throw ArgumentError('Incomplete profile');
    final data = await requestJson(
      'PATCH',
      '/auth/profile',
      body: profile.toMap(),
    );
    final rawUser = data['user'];
    if (rawUser is Map<String, dynamic>) {
      return _parseUser(rawUser);
    }
    if (rawUser is Map) {
      return _parseUser(Map<String, dynamic>.from(rawUser));
    }
    throw const CloudflareApiException(502, 'Missing user payload');
  }

  @override
  Future<void> signOut() async {
    try {
      final token = await _getToken();
      if (token != null && token.isNotEmpty) {
        await requestJson(
          'POST',
          '/auth/sign-out',
        ).timeout(const Duration(seconds: 8));
      }
    } catch (_) {
      // Offline or already-expired sessions still must clear local token & cache.
    } finally {
      await _saveToken(null);
      if (_db != null) {
        try {
          await _db.savePreference('account.active', '');
          await clearUnscopedProfileCache(_db);
        } catch (_) {
          /* Best-effort cache cleanup. */
        }
      }
    }
  }

  Future<List<CloudEntry>> _list(String collection, String? parentId) async {
    _checkCollection(collection);
    final fetchAll = const {'scores', 'likes', 'members'}.contains(collection);
    final query = <String, String>{
      'limit': fetchAll ? '100' : '50',
      'parentId': ?parentId,
    };
    final data = await requestJson(
      'GET',
      '/entries/$collection',
      queryParameters: query,
    );
    final rawEntries = data['entries'];
    if (rawEntries is! List) return const [];
    return rawEntries
        .whereType<Map>()
        .map((item) => _parseEntry(Map<String, dynamic>.from(item)))
        .toList();
  }

  @override
  Stream<List<CloudEntry>> watch(String collection, {String? parentId}) {
    _checkCollection(collection);
    final interval = const {'messages', 'rooms'}.contains(collection)
        ? const Duration(seconds: 5)
        : const Duration(seconds: 15);

    late StreamController<List<CloudEntry>> controller;
    Timer? timer;
    var closed = false;
    var loading = false;

    Future<void> refresh() async {
      if (closed || loading) return;
      loading = true;
      try {
        final rows = await _list(collection, parentId);
        if (!closed) controller.add(rows);
      } catch (error, stack) {
        if (!closed) controller.addError(error, stack);
      } finally {
        loading = false;
      }
    }

    controller = StreamController<List<CloudEntry>>.broadcast(
      onListen: () {
        closed = false;
        timer?.cancel();
        timer = Timer.periodic(interval, (_) => unawaited(refresh()));
        unawaited(refresh());
      },
      onCancel: () {
        closed = true;
        timer?.cancel();
        timer = null;
      },
    );
    return controller.stream;
  }

  @override
  Future<void> write(
    String collection,
    CloudUser user,
    String body, {
    String parentId = '',
    String? id,
  }) async {
    _checkCollection(collection);
    final trimmed = body.trim();
    if (trimmed.length > 4000 || user.displayName.length > 100) {
      throw ArgumentError('Content too long');
    }

    if (collection == 'scores') {
      if (trimmed.startsWith('{')) {
        dynamic parsed;
        try {
          parsed = jsonDecode(trimmed);
        } catch (_) {
          throw ArgumentError('Invalid score JSON');
        }
        if (parsed is! Map) {
          throw ArgumentError('Invalid score JSON');
        }
        final boardId = '${parsed['boardId'] ?? ''}'.trim();
        final hours = parsed['hours'];
        if (boardId.isEmpty ||
            boardId.length > 80 ||
            hours is! int ||
            hours < 0 ||
            hours > 10000) {
          throw ArgumentError('Score out of range');
        }
      } else {
        final score = int.tryParse(trimmed);
        if (score == null || score < 0 || score > 10080) {
          throw ArgumentError('Score out of range');
        }
      }
    } else if (const {'posts', 'comments', 'messages', 'rooms'}
            .contains(collection) &&
        trimmed.isEmpty) {
      throw ArgumentError('Content cannot be empty');
    }

    final cleanId = id?.trim();
    await requestJson(
      'POST',
      '/entries/$collection',
      body: {
        if (cleanId != null && cleanId.isNotEmpty) 'id': cleanId,
        'body': trimmed,
        'parentId': parentId,
      },
    );
  }

  @override
  Future<void> remove(String collection, String id) async {
    _checkCollection(collection);
    final cleanId = Uri.encodeComponent(id.trim());
    await requestJson('DELETE', '/entries/$collection/$cleanId');
  }

  /// Pulls synced user items from Cloudflare D1 (`GET /sync`).
  Future<({
    List<Map<String, dynamic>> items,
    String? serverTime,
    bool hasMore,
    int? nextOffset,
  })> syncPull({
    String? since,
    String? entityType,
    int? limit,
    int? offset,
  }) async {
    final query = <String, String>{
      if (since != null && since.trim().isNotEmpty) 'since': since.trim(),
      if (entityType != null && entityType.trim().isNotEmpty)
        'entityType': entityType.trim(),
      if (limit != null) 'limit': '$limit',
      if (offset != null) 'offset': '$offset',
    };
    final data = await requestJson('GET', '/sync', queryParameters: query);
    final rawItems = data['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList()
        : const <Map<String, dynamic>>[];
    final serverTime = data['serverTime'] as String?;
    final hasMore = data['hasMore'] == true;
    final nextOffset = (data['nextOffset'] as num?)?.toInt();
    return (
      items: items,
      serverTime: serverTime,
      hasMore: hasMore,
      nextOffset: nextOffset,
    );
  }

  /// Pushes a batch of user items to Cloudflare D1 (`POST /sync`).
  Future<({int accepted, String? serverTime})> syncPush(
    List<Map<String, dynamic>> items,
  ) async {
    final data = await requestJson(
      'POST',
      '/sync',
      body: {'items': items},
    );
    final accepted = (data['accepted'] as num?)?.toInt() ?? items.length;
    final serverTime = data['serverTime'] as String?;
    return (accepted: accepted, serverTime: serverTime);
  }
}
