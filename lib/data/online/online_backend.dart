import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../local/app_database.dart';
import '../repositories/providers.dart';
import 'cloudflare_backend.dart';
import 'user_profile.dart';
export 'cloudflare_backend.dart';
export 'user_profile.dart';

const kDefaultCloudflareApiUrl = 'https://rahyar-api.amirwoolyt.workers.dev';

class OnlineConfig {
  const OnlineConfig({
    this.cloudflareApiUrl = const String.fromEnvironment(
      'CLOUDFLARE_API_URL',
      defaultValue: kDefaultCloudflareApiUrl,
    ),
    this.endpoint = const String.fromEnvironment('APPWRITE_ENDPOINT'),
    this.projectId = const String.fromEnvironment('APPWRITE_PROJECT_ID'),
    this.databaseId = const String.fromEnvironment(
      'APPWRITE_DATABASE_ID',
      defaultValue: 'rahyar',
    ),
  });
  final String cloudflareApiUrl, endpoint, projectId, databaseId;

  bool get hasValidCloudflareUrl {
    final uri = Uri.tryParse(cloudflareApiUrl.trim());
    if (uri == null || uri.host.isEmpty || uri.hasQuery || uri.hasFragment) {
      return false;
    }
    if (uri.scheme == 'https') return true;
    if (uri.scheme == 'http' &&
        (uri.host == 'localhost' || uri.host == '127.0.0.1')) {
      return true;
    }
    return false;
  }

  bool get hasValidAppwriteConfig {
    final uri = Uri.tryParse(endpoint);
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.path == '/v1' &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        projectId.isNotEmpty &&
        databaseId.isNotEmpty;
  }

  bool get useCloudflare => hasValidCloudflareUrl;

  bool get enabled =>
      useCloudflare || (endpoint.isNotEmpty && hasValidAppwriteConfig);
}

class CloudUser {
  const CloudUser({
    required this.id,
    required this.email,
    required this.name,
    this.profile = const UserProfile(),
    this.isOffline = false,
  });
  final String id, email, name;
  final UserProfile profile;
  final bool isOffline;
  String get displayName => name.trim().isEmpty ? 'همراه راهیار' : name.trim();
}

class EmailChallenge {
  const EmailChallenge(this.userId, this.phrase, {this.delivery = ''});
  final String userId, phrase, delivery;
}

class CloudEntry {
  const CloudEntry({
    required this.id,
    required this.ownerId,
    required this.name,
    required this.body,
    required this.parentId,
    required this.createdAt,
  });
  final String id, ownerId, name, body, parentId;
  final DateTime createdAt;
  factory CloudEntry.fromDocument(models.Row doc) => CloudEntry(
    id: doc.$id,
    ownerId: '${doc.data['ownerId'] ?? ''}',
    name: '${doc.data['name'] ?? 'همراه راهیار'}',
    body: '${doc.data['body'] ?? ''}',
    parentId: '${doc.data['parentId'] ?? ''}',
    createdAt:
        DateTime.tryParse(doc.$createdAt) ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

abstract class OnlineBackend {
  Future<CloudUser?> currentUser();
  Future<EmailChallenge> sendCode(String email);
  Future<CloudUser> verifyCode(String userId, String code);
  Future<CloudUser> registerWithPassword({
    required String email,
    required String password,
    String name = '',
  }) => Future.error(
    UnsupportedError('Password registration is not supported by this backend.'),
  );
  Future<CloudUser> loginWithPassword({
    required String email,
    required String password,
  }) => Future.error(
    UnsupportedError('Password sign-in is not supported by this backend.'),
  );
  Future<EmailChallenge> requestPasswordReset(String email) => Future.error(
    UnsupportedError('Password reset is not supported by this backend.'),
  );
  Future<CloudUser> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => Future.error(
    UnsupportedError('Password reset is not supported by this backend.'),
  );
  Future<CloudUser> updateName(String name);
  Future<CloudUser> updateProfile(UserProfile profile);
  Future<void> signOut();
  Stream<List<CloudEntry>> watch(String collection, {String? parentId});
  Future<void> write(
    String collection,
    CloudUser user,
    String body, {
    String parentId = '',
    String? id,
  });
  Future<void> remove(String collection, String id);
}

final onlineConfigProvider = Provider<OnlineConfig>(
  (ref) => const OnlineConfig(),
);
final onlineBackendProvider = Provider<OnlineBackend?>((ref) {
  final config = ref.watch(onlineConfigProvider);
  if (!config.enabled) return null;
  final db = ref.read(databaseProvider);
  if (config.useCloudflare) {
    final backend = CloudflareBackend(config, db);
    ref.onDispose(backend.close);
    return backend;
  }
  return AppwriteBackend(config, db);
});
final cloudUserProvider = FutureProvider<CloudUser?>((ref) async {
  final backend = ref.watch(onlineBackendProvider);
  if (backend == null) return null;
  final db = ref.read(databaseProvider);
  CloudUser? user;
  try {
    user = await backend.currentUser().timeout(const Duration(seconds: 6));
  } catch (_) {
    try {
      final preferences = await db.select(db.appPreferences).get();
      final values = {for (final p in preferences) p.key: p.value};
      final id = values['account.active'];
      final cached = (id == null || id.isEmpty)
          ? null
          : values['account.cache:$id'];
      if (id != null && id.isNotEmpty && cached != null) {
        final data = jsonDecode(cached) as Map<String, dynamic>;
        return CloudUser(
          id: id,
          email: '${data['email'] ?? ''}',
          name: '${data['name'] ?? ''}',
          isOffline: true,
          profile: UserProfile.fromMap(data['profile'] as Map? ?? {}),
        );
      }
    } catch (_) {
      /* Fall back cleanly to signed-out landing/login screen. */
    }
    return null;
  }
  if (user == null) {
    try {
      await db.savePreference('account.active', '');
    } catch (_) {
      /* Cache is best effort. */
    }
    return null;
  }
  final current = user;
  try {
    await db.transaction(() async {
      await db.savePreference('account.active', current.id);
      await db.savePreference(
        'account.cache:${current.id}',
        jsonEncode({
          'email': current.email,
          'name': current.name,
          'profile': current.profile.toMap(),
        }),
      );
      final profileMap = current.profile.toMap();
      const syncedProfileKeys = [
        'name',
        'age',
        'grade',
        'gender',
        'avatar',
        'subject',
        'lockedFieldsUpdatedAt',
      ];
      for (final key in syncedProfileKeys) {
        final raw = profileMap[key];
        final value = raw == null ? '' : '$raw'.trim();
        final scopedKey = 'profile.$key:${current.id}';
        if (value.isNotEmpty) {
          await db.savePreference(scopedKey, value);
        } else {
          await (db.delete(
            db.appPreferences,
          )..where((p) => p.key.equals(scopedKey))).go();
        }
      }
      // Preserve local device photoPath when server omits/strips it.
      if (current.profile.photoPath.trim().isNotEmpty) {
        await db.savePreference(
          'profile.photoPath:${current.id}',
          current.profile.photoPath.trim(),
        );
      }
      // These compatibility keys feed existing local study tools only.
      if (current.profile.grade.isNotEmpty) {
        await db.savePreference('profile.grade', current.profile.grade);
      } else {
        await (db.delete(
          db.appPreferences,
        )..where((p) => p.key.equals('profile.grade'))).go();
      }
      if (gradeHasNoTrack(current.profile.grade) ||
          current.profile.subject.trim().isEmpty) {
        await (db.delete(
          db.appPreferences,
        )..where((p) => p.key.equals('profile.subject'))).go();
      }
      await db.savePreference('profile.name', current.displayName);
    });
  } catch (_) {
    /* Online sign-in remains usable if the cache is unavailable. */
  }
  return current;
});
typedef CloudFeed = ({String collection, String? parentId});
final cloudFeedProvider = StreamProvider.autoDispose
    .family<List<CloudEntry>, CloudFeed>((ref, feed) {
      final backend = ref.watch(onlineBackendProvider);
      final user = ref.watch(cloudUserProvider).asData?.value;
      if (backend == null || user == null || user.isOffline) {
        return Stream.value([]);
      }
      return backend.watch(feed.collection, parentId: feed.parentId);
    });

const List<String> kUnscopedProfileCacheKeys = [
  'profile.grade',
  'profile.name',
  'profile.subject',
  'profile.photoPath',
];

Future<void> clearUnscopedProfileCache(AppDatabase db) async {
  await (db.delete(
    db.appPreferences,
  )..where((p) => p.key.isIn(kUnscopedProfileCacheKeys))).go();
}

String normalizeEmail(String value) => value.trim().toLowerCase();
bool validEmail(String value) =>
    value.length <= 254 &&
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);
String normalizeEmailCode(String value) {
  const fa = '۰۱۲۳۴۵۶۷۸۹', ar = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    value = value.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
  }
  return value.replaceAll(RegExp(r'\s'), '');
}

String onlineError(Object error, {bool english = false}) {
  if (error is ArgumentError) {
    return english
        ? 'The entered value is not valid.'
        : 'مقدار واردشده معتبر نیست.';
  }
  if (error is CloudflareApiException) {
    if (error.statusCode == 429) {
      return english
          ? 'Too many requests; please wait a moment and try again.'
          : 'درخواست‌ها زیاد شده؛ کمی صبر کن و دوباره تلاش کن.';
    }
    if (error.statusCode == 401) {
      final lower = error.message.toLowerCase();
      if (lower.contains('password')) {
        return english
            ? 'Email or password is incorrect.'
            : 'ایمیل یا رمز عبور اشتباه است.';
      }
      return english
          ? 'Invalid or expired code, or you need to sign in again.'
          : 'کد نامعتبر یا منقضی است، یا باید دوباره وارد حساب شوی.';
    }
    if (error.statusCode == 403) {
      final msg = error.message.trim();
      final lower = msg.toLowerCase();
      final daysMatch = RegExp(
        r'remaining(?:days|_days)?\D*(\d+)',
        caseSensitive: false,
      ).firstMatch(msg);
      final remainingDays =
          error.remainingDays?.toString() ?? daysMatch?.group(1);
      if (remainingDays != null) {
        return english
            ? 'Access denied ($remainingDays days remaining): $msg'
            : 'دسترسی مجاز نیست ($remainingDays روز باقی مانده): $msg';
      }
      if (msg.isNotEmpty && lower != 'http 403' && lower != 'forbidden') {
        return english
            ? 'Not enough permissions: $msg'
            : 'دسترسی کافی نیست: $msg';
      }
      return english
          ? 'Not enough permissions; check your sign-in and account rules.'
          : 'دسترسی کافی نیست؛ ورود و مجوزهای حساب را بررسی کن.';
    }
    if (error.statusCode == 404) {
      return english
          ? 'Online service is not ready yet; check service configuration.'
          : 'سرویس آنلاین آماده نیست؛ تنظیمات سرویس را بررسی کن.';
    }
    if (error.statusCode == 409) {
      final lower = error.message.toLowerCase();
      if (lower.contains('email')) {
        return english
            ? 'This email is already registered. Please sign in.'
            : 'این ایمیل قبلاً ثبت‌نام شده است؛ از بخش ورود وارد شو.';
      }
      return english ? 'This item already exists.' : 'این مورد قبلاً ثبت شده است.';
    }
    if (error.statusCode == 400) {
      final msg = error.message.trim();
      final lower = msg.toLowerCase();
      if (msg.isNotEmpty && lower != 'http 400' && lower != 'bad request') {
        return english
            ? 'Invalid input: $msg'
            : 'مقدار واردشده معتبر نیست: $msg';
      }
      return english
          ? 'The entered value is not valid.'
          : 'مقدار واردشده معتبر نیست.';
    }
    if (error.statusCode >= 500) {
      return english
          ? 'Server error (${error.statusCode}): ${error.message}'
          : 'خطای سرور (${error.statusCode}): سرویس پاسخ مناسبی نداد؛ کمی بعد دوباره تلاش کن.';
    }
    return english
        ? 'Request failed (${error.statusCode}): ${error.message}'
        : 'درخواست ناموفق بود (${error.statusCode}): ${error.message}';
  }
  if (error is AppwriteException) {
    if (error.code == 429) {
      return english
          ? 'Too many requests; please wait a moment and try again.'
          : 'درخواست‌ها زیاد شده؛ کمی صبر کن و دوباره تلاش کن.';
    }
    if (error.code == 401) {
      return english
          ? 'Invalid or expired code, or you need to sign in again.'
          : 'کد نامعتبر یا منقضی است، یا باید دوباره وارد حساب شوی.';
    }
    if (error.code == 403) {
      return english
          ? 'Not enough permissions; check your sign-in and project rules.'
          : 'دسترسی کافی نیست؛ ورود و مجوزهای پروژه را بررسی کن.';
    }
    if (error.code == 404) {
      return english
          ? 'Online service is not ready yet; check project configuration.'
          : 'سرویس آنلاین آماده نیست؛ تنظیمات پروژه و پایگاه‌داده را بررسی کن.';
    }
    if (error.code == 409) {
      return english ? 'This item already exists.' : 'این مورد قبلاً ثبت شده است.';
    }
    if (error.type == 'user_email_not_whitelisted') {
      return english
          ? 'Email delivery is not enabled for this address yet.'
          : 'ارسال ایمیل پروژه هنوز برای این نشانی فعال نیست.';
    }
  }
  if (error is SocketException || error is TimeoutException) {
    return english
        ? 'Network connection failed or timed out. Check your internet and try again.'
        : 'اتصال اینترنت برقرار نشد یا زمان پاسخ به پایان رسید. اینترنت را بررسی و دوباره تلاش کن.';
  }
  return english
      ? 'Could not connect. Check your internet and service settings and try again.'
      : 'ارتباط برقرار نشد. اینترنت و تنظیمات سرویس را بررسی و دوباره تلاش کن.';
}

class AppwriteBackend implements OnlineBackend {
  @override
  Future<CloudUser> registerWithPassword({
    required String email,
    required String password,
    String name = '',
  }) => Future.error(
    UnsupportedError('Password registration is not supported by AppwriteBackend.'),
  );

  @override
  Future<CloudUser> loginWithPassword({
    required String email,
    required String password,
  }) => Future.error(
    UnsupportedError('Password sign-in is not supported by AppwriteBackend.'),
  );

  @override
  Future<EmailChallenge> requestPasswordReset(String email) => Future.error(
    UnsupportedError('Password reset is not supported by AppwriteBackend.'),
  );

  @override
  Future<CloudUser> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) => Future.error(
    UnsupportedError('Password reset is not supported by AppwriteBackend.'),
  );
  AppwriteBackend(this.config, [this._db]) {
    final client = Client()
        .setEndpoint(config.endpoint)
        .setProject(config.projectId);
    account = Account(client);
    database = TablesDB(client);
    realtime = Realtime(client);
  }
  final OnlineConfig config;
  final AppDatabase? _db;
  late final Account account;
  late final TablesDB database;
  late final Realtime realtime;
  final _subscriptions = <RealtimeSubscription>{};
  static const collections = {
    'posts',
    'comments',
    'likes',
    'messages',
    'rooms',
    'members',
    'scores',
  };
  CloudUser _user(models.User user) => CloudUser(
    id: user.$id,
    email: user.email,
    name: user.name,
    profile: UserProfile.fromMap(
      user.prefs.data['rahyarProfile'] is Map
          ? user.prefs.data['rahyarProfile'] as Map
          : {},
      name: user.name,
    ),
  );
  void _checkCollection(String collection) {
    if (!collections.contains(collection)) {
      throw ArgumentError('Unknown collection');
    }
  }

  @override
  Future<CloudUser?> currentUser() async {
    try {
      return _user(await account.get());
    } on AppwriteException catch (error) {
      if (error.code == 401) return null;
      rethrow;
    }
  }

  @override
  Future<EmailChallenge> sendCode(String email) async {
    final normalized = normalizeEmail(email);
    if (!validEmail(normalized)) throw ArgumentError('Invalid email');
    final token = await account.createEmailToken(
      userId: ID.unique(),
      email: normalized,
      phrase: true,
    );
    return EmailChallenge(token.userId, token.phrase);
  }

  @override
  Future<CloudUser> verifyCode(String userId, String code) async {
    final normalized = normalizeEmailCode(code);
    if (!RegExp(r'^\d{6}$').hasMatch(normalized)) {
      throw ArgumentError('Invalid code');
    }
    await account.createSession(userId: userId, secret: normalized);
    return _user(await account.get());
  }

  @override
  Future<CloudUser> updateName(String name) async =>
      _user(await account.updateName(name: name.trim()));
  @override
  Future<CloudUser> updateProfile(UserProfile profile) async {
    if (!profile.complete) throw ArgumentError('Incomplete profile');
    final existing = await account.get();
    // updatePrefs replaces the whole preferences object: preserve other keys.
    await account.updateName(name: profile.name.trim());
    return _user(
      await account.updatePrefs(
        prefs: {...existing.prefs.data, 'rahyarProfile': profile.toMap()},
      ),
    );
  }

  @override
  Future<void> signOut() async {
    for (final subscription in _subscriptions.toList()) {
      _subscriptions.remove(subscription);
      try {
        await subscription.close();
      } catch (_) {
        /* Best-effort realtime cleanup. */
      }
    }
    try {
      await account
          .deleteSession(sessionId: 'current')
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Offline or already-expired sessions still must clear local active cache.
    } finally {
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
    final pageLimit = fetchAll ? 100 : 50;
    final maxPages = fetchAll ? 10 : 1;
    final entries = <CloudEntry>[];
    String? cursor;
    for (var page = 0; page < maxPages; page++) {
      final result = await database.listRows(
        databaseId: config.databaseId,
        tableId: collection,
        queries: [
          if (parentId != null) Query.equal('parentId', parentId),
          Query.orderDesc(r'$createdAt'),
          Query.limit(pageLimit),
          if (cursor != null) Query.cursorAfter(cursor),
        ],
      );
      if (result.rows.isEmpty) break;
      entries.addAll(result.rows.map(CloudEntry.fromDocument));
      if (result.rows.length < pageLimit) break;
      cursor = result.rows.last.$id;
    }
    return entries;
  }

  @override
  Stream<List<CloudEntry>> watch(String collection, {String? parentId}) {
    _checkCollection(collection);
    late StreamController<List<CloudEntry>> controller;
    RealtimeSubscription? subscription;
    StreamSubscription<dynamic>? events;
    Timer? debounce;
    var closed = false, loading = false, again = false;
    Future<void> refresh() async {
      if (closed) return;
      if (loading) {
        again = true;
        return;
      }
      loading = true;
      try {
        final rows = await _list(collection, parentId);
        if (!closed) controller.add(rows);
      } catch (error, stack) {
        if (!closed) controller.addError(error, stack);
      } finally {
        loading = false;
        if (again && !closed) {
          again = false;
          unawaited(refresh());
        }
      }
    }

    controller = StreamController<List<CloudEntry>>(
      onListen: () {
        subscription = realtime.subscribe([
          'databases.${config.databaseId}.tables.$collection.rows',
        ]);
        _subscriptions.add(subscription!);
        events = subscription!.stream.listen(
          (_) {
            debounce?.cancel();
            debounce = Timer(const Duration(milliseconds: 350), refresh);
          },
          onError: (Object error, StackTrace stack) {
            if (!closed) controller.addError(error, stack);
          },
        );
        unawaited(refresh());
      },
      onCancel: () async {
        closed = true;
        debounce?.cancel();
        await events?.cancel();
        if (subscription != null && _subscriptions.remove(subscription)) {
          await subscription!.close();
        }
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
      final score = int.tryParse(trimmed);
      if (score == null || score < 0 || score > 10080) {
        throw ArgumentError('Score out of range');
      }
    } else if (const {'posts', 'comments', 'messages', 'rooms'}
            .contains(collection) &&
        trimmed.isEmpty) {
      throw ArgumentError('Content cannot be empty');
    }
    final data = {
      'ownerId': user.id,
      'name': user.displayName,
      'body': trimmed,
      'parentId': parentId,
    };
    if (id != null) {
      try {
        await database.updateRow(
          databaseId: config.databaseId,
          tableId: collection,
          rowId: id,
          data: data,
        );
        return;
      } on AppwriteException catch (error) {
        if (error.code != 404) rethrow;
      }
    }
    await database.createRow(
      databaseId: config.databaseId,
      tableId: collection,
      rowId: id ?? const Uuid().v4(),
      data: data,
      permissions: [
        Permission.read(Role.users()),
        Permission.update(Role.user(user.id)),
        Permission.delete(Role.user(user.id)),
      ],
    );
  }

  @override
  Future<void> remove(String collection, String id) async {
    _checkCollection(collection);
    await database.deleteRow(
      databaseId: config.databaseId,
      tableId: collection,
      rowId: id,
    );
  }
}
