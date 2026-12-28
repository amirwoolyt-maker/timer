import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/konkoor_db/konkoor_db.dart';
import '../state/app_state.dart';
import 'planner_notification_service.dart';
import 'reminder_schedule_calculator.dart';

/// Platform backend provider (overridable with a fake in tests).
final plannerNotificationBackendProvider = Provider<PlannerNotificationBackend>(
  (ref) => FlutterLocalNotificationsBackend(),
);

/// App-scope notification service singleton.
final plannerNotificationServiceProvider = Provider<PlannerNotificationService>(
  (ref) {
    final backend = ref.watch(plannerNotificationBackendProvider);
    final service = PlannerNotificationService(backend: backend);
    ref.onDispose(service.dispose);
    return service;
  },
);

/// Configurable debounce interval for Hive write bursts (e.g. `clearAll()`).
final plannerReminderDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 250),
);

/// App-scope coordinator that watches Hive schedules, per-block exceptions,
/// notification settings, and language changes, debouncing bursts before
/// reconciling OS scheduled notifications.
final plannerReminderCoordinatorProvider =
    NotifierProvider<PlannerReminderCoordinator, PlannerNotificationState>(
      PlannerReminderCoordinator.new,
    );

class PlannerReminderCoordinator extends Notifier<PlannerNotificationState> {
  StreamSubscription<List<DailySchedule>>? _schedulesSub;
  StreamSubscription<Map<String, Map<String, String>>>? _exceptionsSub;
  StreamSubscription<NotificationSettings>? _settingsSub;
  KonkoorPlannerRepository? _attachedRepo;
  Timer? _debounceTimer;

  bool _reconciling = false;
  bool _pendingRun = false;
  bool _pendingTzRefresh = false;

  @override
  PlannerNotificationState build() {
    final service = ref.watch(plannerNotificationServiceProvider);

    ref.listen<AsyncValue<KonkoorPlannerRepository>>(
      konkoorRepositoryProvider,
      (_, next) {
        final repo = next.asData?.value;
        if (repo == null) {
          _detachRepo();
        } else {
          _attachRepo(repo);
        }
      },
      fireImmediately: true,
    );

    ref.listen<bool>(languageProvider, (_, _) {
      if (_attachedRepo != null) {
        _scheduleDebouncedReconcile();
      }
    });

    ref.onDispose(_cleanup);

    if (!service.isSupported) {
      return const PlannerNotificationState(
        status: PlannerNotificationStatus.unsupported,
      );
    }
    return const PlannerNotificationState();
  }

  void _attachRepo(KonkoorPlannerRepository repo) {
    if (identical(_attachedRepo, repo)) return;
    _detachRepo();
    _attachedRepo = repo;
    final service = ref.read(plannerNotificationServiceProvider);
    if (!service.isSupported) return;

    _schedulesSub = repo.watchAllSchedules().listen(
      (_) => _scheduleDebouncedReconcile(),
      onError: (_) {},
    );
    _exceptionsSub = repo.watchBlockExceptions().listen(
      (_) => _scheduleDebouncedReconcile(),
      onError: (_) {},
    );
    _settingsSub = repo.watchNotificationSettings().listen(
      (_) => _scheduleDebouncedReconcile(),
      onError: (_) {},
    );
    _scheduleDebouncedReconcile();
  }

  void _detachRepo() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    unawaited(_schedulesSub?.cancel());
    unawaited(_exceptionsSub?.cancel());
    unawaited(_settingsSub?.cancel());
    _schedulesSub = null;
    _exceptionsSub = null;
    _settingsSub = null;
    _attachedRepo = null;
  }

  void _cleanup() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _detachRepo();
  }

  void _scheduleDebouncedReconcile() {
    _debounceTimer?.cancel();
    final delay = ref.read(plannerReminderDebounceProvider);
    _debounceTimer = Timer(delay, () {
      _debounceTimer = null;
      if (!ref.mounted) return;
      unawaited(reconcileNow());
    });
  }

  /// Triggers an immediate serialized reconcile (e.g. on app resume or after
  /// granting notification / exact-alarm permissions).
  Future<void> reconcileNow({bool refreshTimezone = false}) async {
    final service = ref.read(plannerNotificationServiceProvider);
    if (!service.isSupported) {
      if (ref.mounted) {
        state = const PlannerNotificationState(
          status: PlannerNotificationStatus.unsupported,
        );
      }
      return;
    }

    if (_reconciling) {
      _pendingRun = true;
      if (refreshTimezone) _pendingTzRefresh = true;
      return;
    }

    final repo = _attachedRepo ?? ref.read(konkoorRepositoryProvider).asData?.value;
    if (repo == null) return;

    _reconciling = true;
    try {
      var tzRefresh = refreshTimezone;
      do {
        _pendingRun = false;
        _pendingTzRefresh = false;

        final List<DailySchedule> schedules;
        final Map<String, Map<String, String>> exceptions;
        final NotificationSettings settings;
        try {
          schedules = repo.getAllSchedules();
          exceptions = repo.getBlockExceptions();
          settings = repo.getNotificationSettings();
        } catch (_) {
          // Box may have closed during teardown or account switch.
          return;
        }

        final english = ref.read(languageProvider);
        final desired = ReminderScheduleCalculator.calculate(
          allSchedules: schedules,
          blockExceptions: exceptions,
          settings: settings,
          now: DateTime.now(),
          english: english,
        );
        final result = await service.reconcile(
          desired: desired,
          settings: settings,
          refreshTimezone: tzRefresh,
        );
        if (ref.mounted) {
          state = result;
        }
        tzRefresh = _pendingTzRefresh;
      } while (_pendingRun && ref.mounted);
    } finally {
      _reconciling = false;
    }
  }
}
