import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_10y.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../data/konkoor_db/models/notification_settings.dart';
import 'reminder_schedule_calculator.dart';

/// Current runtime state of the planner local notification scheduler.
enum PlannerNotificationStatus {
  idle,
  synced,
  syncedInexact,
  disabled,
  permissionDenied,
  unsupported,
  error,
}

/// Snapshot surfaced to Settings UI and diagnostics.
class PlannerNotificationState {
  const PlannerNotificationState({
    this.status = PlannerNotificationStatus.idle,
    this.notificationsEnabled,
    this.exactAlarmsEnabled,
    this.scheduledCount = 0,
    this.timezoneName,
    this.lastSyncedAt,
    this.errorMessage,
  });

  final PlannerNotificationStatus status;
  final bool? notificationsEnabled;
  final bool? exactAlarmsEnabled;
  final int scheduledCount;
  final String? timezoneName;
  final DateTime? lastSyncedAt;
  final String? errorMessage;

  PlannerNotificationState copyWith({
    PlannerNotificationStatus? status,
    bool? notificationsEnabled,
    bool? exactAlarmsEnabled,
    int? scheduledCount,
    String? timezoneName,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
  }) => PlannerNotificationState(
    status: status ?? this.status,
    notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    exactAlarmsEnabled: exactAlarmsEnabled ?? this.exactAlarmsEnabled,
    scheduledCount: scheduledCount ?? this.scheduledCount,
    timezoneName: timezoneName ?? this.timezoneName,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
  );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PlannerNotificationState &&
        other.status == status &&
        other.notificationsEnabled == notificationsEnabled &&
        other.exactAlarmsEnabled == exactAlarmsEnabled &&
        other.scheduledCount == scheduledCount &&
        other.timezoneName == timezoneName &&
        other.lastSyncedAt == lastSyncedAt &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
    status,
    notificationsEnabled,
    exactAlarmsEnabled,
    scheduledCount,
    timezoneName,
    lastSyncedAt,
    errorMessage,
  );
}

/// Minimal backend-agnostic representation of a pending scheduled notification.
class PendingNotificationItem {
  const PendingNotificationItem({
    required this.id,
    this.title,
    this.body,
    this.payload,
  });

  final int id;
  final String? title;
  final String? body;
  final String? payload;
}

/// Android notification channel variant metadata.
///
/// Android 8+ locks `playSound` and `enableVibration` after a channel is
/// created, so four stable variant channels live inside one group.
class PlannerChannelVariant {
  const PlannerChannelVariant._({
    required this.id,
    required this.name,
    required this.description,
    required this.playSound,
    required this.enableVibration,
    required this.importance,
    required this.priority,
  });

  static const String groupId = 'rahyar_planner_group';
  static const String groupName = 'یادآورهای برنامه کنکور';
  static const String groupDescription =
      'یادآور بازه‌های مطالعاتی، استراحت و خلاصه روزانه راهیار';

  final String id;
  final String name;
  final String description;
  final bool playSound;
  final bool enableVibration;
  final Importance importance;
  final Priority priority;

  static const List<PlannerChannelVariant> all = <PlannerChannelVariant>[
    PlannerChannelVariant._(
      id: 'rahyar_planner_s1_v1',
      name: 'یادآور برنامه (صدا و لرزش)',
      description: 'یادآورهای برنامه هفتگی با صدا و لرزش',
      playSound: true,
      enableVibration: true,
      importance: Importance.high,
      priority: Priority.high,
    ),
    PlannerChannelVariant._(
      id: 'rahyar_planner_s1_v0',
      name: 'یادآور برنامه (فقط صدا)',
      description: 'یادآورهای برنامه هفتگی فقط با صدا',
      playSound: true,
      enableVibration: false,
      importance: Importance.high,
      priority: Priority.high,
    ),
    PlannerChannelVariant._(
      id: 'rahyar_planner_s0_v1',
      name: 'یادآور برنامه (فقط لرزش)',
      description: 'یادآورهای برنامه هفتگی فقط با لرزش',
      playSound: false,
      enableVibration: true,
      importance: Importance.high,
      priority: Priority.high,
    ),
    PlannerChannelVariant._(
      id: 'rahyar_planner_s0_v0',
      name: 'یادآور برنامه (بی‌صدا)',
      description: 'یادآورهای برنامه هفتگی بدون صدا و لرزش',
      playSound: false,
      enableVibration: false,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  ];

  static PlannerChannelVariant forSettings({
    required bool sound,
    required bool vibration,
  }) {
    final targetId =
        'rahyar_planner_s${sound ? 1 : 0}_v${vibration ? 1 : 0}';
    return all.firstWhere((v) => v.id == targetId);
  }
}

/// Abstract platform adapter enabling full unit testing without platform channels.
abstract class PlannerNotificationBackend {
  bool get isSupported;

  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  });

  Future<String?> getLaunchPayload();

  Future<String?> getLocalTimezoneIdentifier();

  Future<void> ensureChannels();

  Future<bool?> areNotificationsEnabled();

  Future<bool?> canScheduleExactNotifications();

  Future<List<PendingNotificationItem>> pendingNotifications();

  Future<void> zonedSchedule({
    required PlannedReminder reminder,
    required tz.TZDateTime scheduledDate,
    required PlannerChannelVariant channel,
    required AndroidScheduleMode scheduleMode,
  });

  Future<void> cancel(int id);
}

/// Production backend powered by `flutter_local_notifications` v22.x.
class FlutterLocalNotificationsBackend implements PlannerNotificationBackend {
  FlutterLocalNotificationsBackend({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  @override
  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_rahyar'),
      ),
      onDidReceiveNotificationResponse: (response) {
        onNotificationTap(response.payload);
      },
    );
  }

  @override
  Future<String?> getLaunchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    return details?.notificationResponse?.payload;
  }

  @override
  Future<String?> getLocalTimezoneIdentifier() async {
    final info = await FlutterTimezone.getLocalTimezone();
    return info.identifier;
  }

  @override
  Future<void> ensureChannels() async {
    final android = _android;
    if (android == null) return;
    await android.createNotificationChannelGroup(
      const AndroidNotificationChannelGroup(
        PlannerChannelVariant.groupId,
        PlannerChannelVariant.groupName,
        description: PlannerChannelVariant.groupDescription,
      ),
    );
    for (final variant in PlannerChannelVariant.all) {
      await android.createNotificationChannel(
        AndroidNotificationChannel(
          variant.id,
          variant.name,
          description: variant.description,
          groupId: PlannerChannelVariant.groupId,
          importance: variant.importance,
          playSound: variant.playSound,
          enableVibration: variant.enableVibration,
        ),
      );
    }
  }

  @override
  Future<bool?> areNotificationsEnabled() async =>
      _android?.areNotificationsEnabled();

  @override
  Future<bool?> canScheduleExactNotifications() async =>
      _android?.canScheduleExactNotifications();

  @override
  Future<List<PendingNotificationItem>> pendingNotifications() async {
    final items = await _plugin.pendingNotificationRequests();
    return items
        .map(
          (item) => PendingNotificationItem(
            id: item.id,
            title: item.title,
            body: item.body,
            payload: item.payload,
          ),
        )
        .toList();
  }

  @override
  Future<void> zonedSchedule({
    required PlannedReminder reminder,
    required tz.TZDateTime scheduledDate,
    required PlannerChannelVariant channel,
    required AndroidScheduleMode scheduleMode,
  }) async {
    await _plugin.zonedSchedule(
      id: reminder.id,
      title: reminder.title,
      body: reminder.body,
      scheduledDate: scheduledDate,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          icon: 'ic_stat_rahyar',
          importance: channel.importance,
          priority: channel.priority,
          playSound: channel.playSound,
          enableVibration: channel.enableVibration,
          silent: !channel.playSound && !channel.enableVibration,
          autoCancel: true,
          category: AndroidNotificationCategory.reminder,
        ),
      ),
      androidScheduleMode: scheduleMode,
      payload: reminder.payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await _plugin.cancel(id: id);
  }
}

/// Manages initialization, timezone resolution, permission verification, tap
/// routing, and diff-based reconciliation strictly inside ID range
/// `700000..799999` so existing native alarms/timers/tasks are never touched.
class PlannerNotificationService {
  PlannerNotificationService({
    required PlannerNotificationBackend backend,
    DateTime Function()? clock,
  }) : _backend = backend,
       _clock = clock ?? DateTime.now;

  final PlannerNotificationBackend _backend;
  final DateTime Function() _clock;

  final StreamController<String?> _tapController =
      StreamController<String?>.broadcast();

  bool _initialized = false;
  Future<bool>? _initInFlight;
  bool _timezonesLoaded = false;
  bool _resolvedFromDeviceTz = false;
  String? _timezoneName;
  String? _pendingLaunchPayload;
  int _generation = 0;
  final Map<int, String> _lastScheduledSignatures = <int, String>{};

  bool get isSupported => _backend.isSupported;

  /// Broadcast stream of notification tap payloads received while running.
  Stream<String?> get tappedPayloads => _tapController.stream;

  /// Returns and clears a cold-start notification payload targeting `weeklyMap`.
  String? consumePendingLaunchPayload() {
    final value = _pendingLaunchPayload;
    _pendingLaunchPayload = null;
    return value;
  }

  /// Idempotent startup initialization (safe to call concurrently or repeatedly).
  Future<bool> ensureInitialized({bool refreshTimezone = false}) async {
    if (!_backend.isSupported) return false;
    final inFlight = _initInFlight;
    if (inFlight != null) {
      final ready = await inFlight;
      if (!ready) return false;
      if (refreshTimezone) {
        try {
          await _configureTimezone();
        } catch (_) {
          return false;
        }
      }
      return true;
    }

    if (_initialized) {
      if (!_timezonesLoaded || refreshTimezone) {
        try {
          await _configureTimezone();
        } catch (_) {
          return false;
        }
      }
      return true;
    }

    final future = _initializeOnce();
    _initInFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_initInFlight, future)) {
        _initInFlight = null;
      }
    }
  }

  Future<bool> _initializeOnce() async {
    try {
      await _backend.initialize(onNotificationTap: _handleTap);
      await _backend.ensureChannels();
      final launchPayload = await _backend.getLaunchPayload();
      if (PlannerNotificationPayload.tryParse(launchPayload) != null) {
        _pendingLaunchPayload = launchPayload;
      }
      _initialized = true;
      await _configureTimezone();
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _configureTimezone() async {
    if (!_timezonesLoaded) {
      tz_data.initializeTimeZones();
      _timezonesLoaded = true;
    }
    try {
      final identifier = await _backend.getLocalTimezoneIdentifier();
      if (identifier != null && identifier.trim().isNotEmpty) {
        final location = tz.getLocation(identifier.trim());
        tz.setLocalLocation(location);
        _timezoneName = location.name;
        _resolvedFromDeviceTz = true;
        return;
      }
    } catch (_) {
      // Fallback below keeps scheduling safe on unknown OEM IDs or test hosts.
    }
    final nowMs = _clock().millisecondsSinceEpoch;
    final localOffsetMs = _clock().timeZoneOffset.inMilliseconds;
    tz.Location? matched;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.timeZone(nowMs).offset.inMilliseconds == localOffsetMs) {
        matched = loc;
        break;
      }
    }
    final fallback = matched ?? tz.UTC;
    tz.setLocalLocation(fallback);
    _timezoneName = fallback.name;
    _resolvedFromDeviceTz = matched != null;
  }

  void _handleTap(String? payload) {
    if (_tapController.isClosed) return;
    if (PlannerNotificationPayload.tryParse(payload) == null) return;
    _tapController.add(payload);
  }

  /// Cancels ONLY planner-managed pending notifications (`700000..799999`)
  /// and increments the generation counter to abort any stale in-flight sync.
  Future<void> cancelAllManaged() async {
    _generation++;
    _lastScheduledSignatures.clear();
    if (!_backend.isSupported) return;
    try {
      final ready = await ensureInitialized();
      if (!ready) return;
      final pending = await _backend.pendingNotifications();
      for (final item in pending) {
        if (ReminderScheduleCalculator.isManagedId(item.id)) {
          await _backend.cancel(item.id);
        }
      }
    } on MissingPluginException {
      // Ignore in headless test runs.
    } on PlatformException {
      // Best-effort cleanup during account switch.
    } catch (_) {
      // Never block account switching on notification plugin errors.
    }
  }

  /// Diff-reconciles OS scheduled notifications against [desired] and returns
  /// the honest permission/sync outcome.
  Future<PlannerNotificationState> reconcile({
    required List<PlannedReminder> desired,
    required NotificationSettings settings,
    bool refreshTimezone = false,
  }) async {
    if (!_backend.isSupported) {
      return const PlannerNotificationState(
        status: PlannerNotificationStatus.unsupported,
      );
    }

    final myGeneration = _generation;
    final ready = await ensureInitialized(refreshTimezone: refreshTimezone);
    if (!ready) {
      return const PlannerNotificationState(
        status: PlannerNotificationStatus.unsupported,
      );
    }
    if (myGeneration != _generation) {
      return PlannerNotificationState(
        status: PlannerNotificationStatus.idle,
        timezoneName: _timezoneName,
      );
    }

    try {
      final allEnabled =
          settings.studyBlockRemindersEnabled ||
          settings.breakRemindersEnabled ||
          settings.dailySummaryEnabled;

      final notificationsEnabled = await _backend.areNotificationsEnabled();
      final exactAllowed = await _backend.canScheduleExactNotifications();

      if (myGeneration != _generation) {
        return PlannerNotificationState(
          status: PlannerNotificationStatus.idle,
          timezoneName: _timezoneName,
        );
      }

      if (notificationsEnabled == false) {
        // Cancel stale managed alarms so scheduledCount: 0 stays truthful and
        // disabled/outdated entries cannot fire if permission is later restored.
        final pending = await _backend.pendingNotifications();
        if (myGeneration != _generation) {
          return PlannerNotificationState(
            status: PlannerNotificationStatus.idle,
            timezoneName: _timezoneName,
          );
        }
        for (final item in pending) {
          if (!ReminderScheduleCalculator.isManagedId(item.id)) continue;
          if (myGeneration != _generation) break;
          await _backend.cancel(item.id);
          _lastScheduledSignatures.remove(item.id);
        }
        _lastScheduledSignatures.clear();
        return PlannerNotificationState(
          status: PlannerNotificationStatus.permissionDenied,
          notificationsEnabled: false,
          exactAlarmsEnabled: exactAllowed,
          scheduledCount: 0,
          timezoneName: _timezoneName,
          lastSyncedAt: _clock(),
        );
      }

      final pending = await _backend.pendingNotifications();
      if (myGeneration != _generation) {
        return PlannerNotificationState(
          status: PlannerNotificationStatus.idle,
          timezoneName: _timezoneName,
        );
      }

      final managedPendingIds = <int>{
        for (final item in pending)
          if (ReminderScheduleCalculator.isManagedId(item.id)) item.id,
      };

      if (!allEnabled || desired.isEmpty) {
        for (final id in managedPendingIds) {
          if (myGeneration != _generation) break;
          await _backend.cancel(id);
          _lastScheduledSignatures.remove(id);
        }
        return PlannerNotificationState(
          status: allEnabled
              ? (exactAllowed == false
                    ? PlannerNotificationStatus.syncedInexact
                    : PlannerNotificationStatus.synced)
              : PlannerNotificationStatus.disabled,
          notificationsEnabled: notificationsEnabled,
          exactAlarmsEnabled: exactAllowed,
          scheduledCount: 0,
          timezoneName: _timezoneName,
          lastSyncedAt: _clock(),
        );
      }

      final desiredById = <int, PlannedReminder>{
        for (final r in desired)
          if (ReminderScheduleCalculator.isManagedId(r.id)) r.id: r,
      };

      // Cancel only stale IDs inside the reserved planner range.
      for (final id in managedPendingIds) {
        if (!desiredById.containsKey(id)) {
          if (myGeneration != _generation) break;
          await _backend.cancel(id);
          _lastScheduledSignatures.remove(id);
        }
      }

      final channel = PlannerChannelVariant.forSettings(
        sound: settings.soundEnabled,
        vibration: settings.vibrationEnabled,
      );
      var scheduleMode = exactAllowed == true
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
      var usedInexactFallback = exactAllowed != true;

      final tzNow = _toTzDateTime(_clock());
      var scheduledCount = 0;

      for (final reminder in desiredById.values) {
        if (myGeneration != _generation) {
          return PlannerNotificationState(
            status: PlannerNotificationStatus.idle,
            timezoneName: _timezoneName,
          );
        }

        final tzScheduled = _toTzDateTime(reminder.scheduledAt);
        if (!tzScheduled.isAfter(tzNow)) {
          if (managedPendingIds.contains(reminder.id)) {
            await _backend.cancel(reminder.id);
          }
          _lastScheduledSignatures.remove(reminder.id);
          continue;
        }

        final signature = _signatureFor(
          reminder,
          tzScheduled: tzScheduled,
          channelId: channel.id,
          scheduleMode: scheduleMode,
        );
        if (managedPendingIds.contains(reminder.id) &&
            _lastScheduledSignatures[reminder.id] == signature) {
          scheduledCount++;
          continue;
        }

        try {
          await _backend.zonedSchedule(
            reminder: reminder,
            scheduledDate: tzScheduled,
            channel: channel,
            scheduleMode: scheduleMode,
          );
          _lastScheduledSignatures[reminder.id] = signature;
          scheduledCount++;
        } on PlatformException catch (error) {
          if (error.code == 'exact_alarms_not_permitted' &&
              scheduleMode != AndroidScheduleMode.inexactAllowWhileIdle) {
            scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
            usedInexactFallback = true;
            try {
              await _backend.zonedSchedule(
                reminder: reminder,
                scheduledDate: tzScheduled,
                channel: channel,
                scheduleMode: scheduleMode,
              );
              _lastScheduledSignatures[reminder.id] = _signatureFor(
                reminder,
                tzScheduled: tzScheduled,
                channelId: channel.id,
                scheduleMode: scheduleMode,
              );
              scheduledCount++;
            } on PlatformException {
              _lastScheduledSignatures.remove(reminder.id);
              // Skip this entry safely rather than breaking UI flow.
            } on ArgumentError {
              _lastScheduledSignatures.remove(reminder.id);
              // Crossed into the past mid-sync; ignore safely.
            }
          } else {
            _lastScheduledSignatures.remove(reminder.id);
          }
        } on ArgumentError {
          // Crossed into the past during debounce; skip cleanly.
          _lastScheduledSignatures.remove(reminder.id);
        }
      }

      return PlannerNotificationState(
        status: usedInexactFallback
            ? PlannerNotificationStatus.syncedInexact
            : PlannerNotificationStatus.synced,
        notificationsEnabled: notificationsEnabled,
        exactAlarmsEnabled: usedInexactFallback ? false : exactAllowed,
        scheduledCount: scheduledCount,
        timezoneName: _timezoneName,
        lastSyncedAt: _clock(),
      );
    } on PlatformException catch (error) {
      return PlannerNotificationState(
        status: PlannerNotificationStatus.error,
        timezoneName: _timezoneName,
        lastSyncedAt: _clock(),
        errorMessage: error.message ?? error.code,
      );
    } catch (error) {
      return PlannerNotificationState(
        status: PlannerNotificationStatus.error,
        timezoneName: _timezoneName,
        lastSyncedAt: _clock(),
        errorMessage: '$error',
      );
    }
  }

  tz.TZDateTime _toTzDateTime(DateTime localTime) {
    if (_resolvedFromDeviceTz) {
      return tz.TZDateTime(
        tz.local,
        localTime.year,
        localTime.month,
        localTime.day,
        localTime.hour,
        localTime.minute,
        localTime.second,
      );
    }
    return tz.TZDateTime.from(localTime, tz.local);
  }

  String _signatureFor(
    PlannedReminder reminder, {
    required tz.TZDateTime tzScheduled,
    required String channelId,
    required AndroidScheduleMode scheduleMode,
  }) =>
      '${_timezoneName ?? ''}|${tzScheduled.millisecondsSinceEpoch}|'
      '${reminder.title}|${reminder.body}|${reminder.payload}|'
      '$channelId|${scheduleMode.name}';

  void dispose() {
    unawaited(_tapController.close());
  }
}
