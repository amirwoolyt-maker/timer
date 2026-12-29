import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SystemAlarmSound {
  const SystemAlarmSound({
    required this.uri,
    required this.title,
    required this.category,
  });

  final String uri;
  final String title;
  final String category;
}

class FocusProtectionStatus {
  const FocusProtectionStatus({
    this.dndGranted = false,
    this.accessibilityEnabled = false,
    this.usageStatsGranted = false,
    this.active = false,
    this.essentialCount = 0,
    this.lastBlockedApp,
  });

  final bool dndGranted;
  final bool accessibilityEnabled;
  final bool usageStatsGranted;
  final bool active;
  final int essentialCount;
  final String? lastBlockedApp;
}

/// The native Android bridge for alarms, reminders, study timers, and focus mode.
abstract final class PlatformServices {
  static const _channel = MethodChannel('rahyar/platform');
  static bool get supportsBackgroundAlarms =>
      defaultTargetPlatform == TargetPlatform.android;

  static Future<T?> _invoke<T>(
    String method, [
    Map<String, Object?>? arguments,
  ]) async {
    if (!supportsBackgroundAlarms) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('Platform service $method: ${error.code}');
      return null;
    }
  }

  static Future<bool> scheduleAlarm(
    String id,
    int hour,
    int minute,
    String label, {
    bool vibrate = true,
    bool deleteAfterFiring = false,
  }) async =>
      await _invoke<bool>('scheduleAlarm', {
        'id': id,
        'hour': hour,
        'minute': minute,
        'label': label,
        'vibrate': vibrate,
        'deleteAfterFiring': deleteAfterFiring,
      }) ??
      false;
  static Future<void> cancelAlarm(String id) async =>
      _invoke<void>('cancelAlarm', {'id': id});
  static Future<void> unscheduleAlarm(String id) async =>
      _invoke<void>('unscheduleAlarm', {'id': id});
  static Future<String?> pendingAlarmId() => _invoke<String>('pendingAlarmId');
  static Future<bool> isPendingAlarmTest() async =>
      await _invoke<bool>('isPendingAlarmTest') ?? false;
  static Future<String?> pendingAlarmError() =>
      _invoke<String>('pendingAlarmError');
  static Future<void> stopAlarm(String id) async =>
      _invoke<void>('stopAlarm', {'id': id});
  static Future<bool> startAlarmPreview(String id) async =>
      await _invoke<bool>('startAlarmPreview', {'id': id}) ?? false;
  static Future<bool> startAlarmChallenge(
    String id, {
    bool isTest = false,
  }) async =>
      await _invoke<bool>('startAlarmChallenge', {
        'id': id,
        if (isTest) 'isTest': true,
      }) ??
      false;
  static Future<void> stopAlarmPreview(String id) async =>
      _invoke<void>('stopAlarmPreview', {'id': id});
  static Future<bool> requestAlarmPermissions({bool fullScreen = true}) async =>
      await _invoke<bool>(
        'requestAlarmPermissions',
        fullScreen ? null : {'fullScreen': false},
      ) ??
      false;
  static Future<bool> requestTimerPermissions() async =>
      await _invoke<bool>('requestTimerPermissions') ?? false;
  static Future<bool> scheduleStudyTimer(
    String id,
    DateTime deadline, {
    required String title,
  }) async =>
      await _invoke<bool>('scheduleStudyTimer', {
        'id': id,
        'at': deadline.millisecondsSinceEpoch,
        'title': title,
      }) ??
      false;
  static Future<void> cancelStudyTimer(
    String id, {
    bool dismissRinging = true,
  }) async => _invoke<void>('cancelStudyTimer', {
    'id': id,
    'dismissRinging': dismissRinging,
  });
  static Future<bool> completeStudyTimer(String id) async =>
      await _invoke<bool>('completeStudyTimer', {'id': id}) ?? false;
  static Future<String?> pendingStudyTimerId() =>
      _invoke<String>('pendingStudyTimerId');
  static Future<bool> setFocusMode(bool enabled, {DateTime? deadline}) async =>
      await _invoke<bool>('setFocusMode', {
        'enabled': enabled,
        if (deadline != null) 'deadlineMs': deadline.millisecondsSinceEpoch,
      }) ??
      false;
  static Future<void> requestFocusPermission() async =>
      _invoke<void>('requestFocusPermission');
  static Future<FocusProtectionStatus> focusProtectionStatus() async {
    final raw = await _invoke<Map<Object?, Object?>>('focusProtectionStatus');
    if (raw == null) return const FocusProtectionStatus();
    return FocusProtectionStatus(
      dndGranted: raw['dndGranted'] == true,
      accessibilityEnabled: raw['accessibilityEnabled'] == true,
      usageStatsGranted: raw['usageStatsGranted'] == true,
      active: raw['active'] == true,
      essentialCount: (raw['essentialCount'] as num?)?.toInt() ?? 0,
      lastBlockedApp: raw['lastBlockedApp'] as String?,
    );
  }

  static Future<void> openAccessibilitySettings() async =>
      _invoke<void>('openAccessibilitySettings');
  static Future<void> openUsageAccessSettings() async =>
      _invoke<void>('openUsageAccessSettings');
  static Future<bool> launchEssentialApp(String kind) async =>
      await _invoke<bool>('launchEssentialApp', {'kind': kind}) ?? false;
  static Future<String?> consumeBlockedFocusApp() =>
      _invoke<String>('consumeBlockedFocusApp');

  static Future<List<SystemAlarmSound>> listSystemAlarmSounds() async {
    final raw = await _invoke<List<Object?>>('listSystemAlarmSounds');
    if (raw == null) return const [];
    return [
      for (final entry in raw)
        if (entry is Map && entry['uri'] is String)
          SystemAlarmSound(
            uri: entry['uri'] as String,
            title: (entry['title'] as String?)?.trim().isNotEmpty == true
                ? (entry['title'] as String).trim()
                : 'System sound',
            category: (entry['category'] as String?) ?? 'alarm',
          ),
    ];
  }

  static Future<int?> setSystemAlarmSound(
    String alarmId, {
    required String uri,
    required String title,
  }) => _invoke<int>('setSystemAlarmSound', {
    'id': alarmId,
    'uri': uri,
    'title': title,
  });

  static Future<bool> previewRingtoneUri(String uri) async =>
      await _invoke<bool>('previewRingtoneUri', {'uri': uri}) ?? false;

  static Future<void> stopRingtonePreview() async =>
      _invoke<void>('stopRingtonePreview');

  static Future<String?> pickAlarmSound(
    String alarmId, {
    bool record = false,
  }) => _invoke<String>('pickAlarmSound', {'id': alarmId, 'record': record});
  static Future<void> resetAlarmSound(String id) async =>
      _invoke<void>('resetAlarmSound', {'id': id});
  static Future<bool> finishAlarmSoundEdit(
    String id, {
    required bool commit,
  }) async =>
      await _invoke<bool>('finishAlarmSoundEdit', {
        'id': id,
        'commit': commit,
      }) ??
      false;
  static Future<int?> alarmSoundDuration(String id) =>
      _invoke<int>('alarmSoundDuration', {'id': id});
  static Future<bool> setAlarmSoundStart(String id, int milliseconds) async =>
      await _invoke<bool>('setAlarmSoundStart', {
        'id': id,
        'milliseconds': milliseconds,
      }) ??
      false;
  static Future<bool> setAlarmSoundRange(
    String id, {
    required int startMs,
    required int endMs,
  }) async =>
      await _invoke<bool>('setAlarmSoundRange', {
        'id': id,
        'startMs': startMs,
        'endMs': endMs,
      }) ??
      false;
  static Future<bool> scheduleTask(
    String id,
    String title,
    DateTime dueAt, {
    String body = '',
  }) async =>
      await _invoke<bool>('scheduleTask', {
        'id': id,
        'title': title,
        'body': body,
        'at': dueAt.millisecondsSinceEpoch,
      }) ??
      false;
  static Future<void> cancelTask(String id) async =>
      _invoke<void>('cancelTask', {'id': id});
}
