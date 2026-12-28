import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'konkoor_database.dart';
import 'konkoor_planner_repository.dart';
import 'models/daily_schedule.dart';
import 'models/notification_settings.dart';

/// Lazily opens and disposes the [KonkoorDatabase].
///
/// Override this provider in tests (e.g. using [KonkoorDatabase.openAtPath]).
final konkoorDatabaseProvider = FutureProvider<KonkoorDatabase>(
  (ref) async {
    final database = await KonkoorDatabase.open();
    ref.onDispose(() {
      unawaited(database.close());
    });
    return database;
  },
  retry: (retryCount, error) => null,
);

/// Provides [KonkoorPlannerRepository] backed by [konkoorDatabaseProvider].
final konkoorRepositoryProvider = FutureProvider<KonkoorPlannerRepository>(
  (ref) async {
    final database = await ref.watch(konkoorDatabaseProvider.future);
    return KonkoorPlannerRepository(database);
  },
  retry: (retryCount, error) => null,
);

/// Streams the [DailySchedule] for an ISO date key (`yyyy-MM-dd`).
final dailyScheduleProvider = StreamProvider.family<DailySchedule?, String>((
  ref,
  dateIso,
) async* {
  final repository = await ref.watch(konkoorRepositoryProvider.future);
  yield* repository.watchSchedule(dateIso);
});

/// Streams persisted schedules for the 7 consecutive days starting at
/// [weekStart] (pass a normalized local midnight [DateTime] for cache reuse).
final weeklySchedulesProvider =
    StreamProvider.family<List<DailySchedule>, DateTime>((
      ref,
      weekStart,
    ) async* {
      final repository = await ref.watch(konkoorRepositoryProvider.future);
      yield* repository.watchWeek(weekStart);
    });

/// Streams all persisted daily schedules sorted ascending by ISO date id.
final allSchedulesProvider = StreamProvider<List<DailySchedule>>((ref) async* {
  final repository = await ref.watch(konkoorRepositoryProvider.future);
  yield* repository.watchAllSchedules();
});

/// Streams active dynamic hourly intervals for the Konkoor planner table.
final plannerTimeIntervalsProvider = StreamProvider<List<TimeSlotRange>>((
  ref,
) async* {
  final repository = await ref.watch(konkoorRepositoryProvider.future);
  yield* repository.watchTimeIntervals();
});

/// Streams default columns used for days that do not yet have a saved schedule.
final plannerDefaultColumnsProvider = StreamProvider<List<ScheduleColumn>>((
  ref,
) async* {
  final repository = await ref.watch(konkoorRepositoryProvider.future);
  yield* repository.watchDefaultColumns();
});

/// Streams per-block exception reasons keyed by `dateIso -> blockId -> reason`.
final plannerBlockExceptionsProvider =
    StreamProvider<Map<String, Map<String, String>>>((ref) async* {
      final repository = await ref.watch(konkoorRepositoryProvider.future);
      yield* repository.watchBlockExceptions();
    });

/// Streams the current [NotificationSettings], emitting defaults until saved.
final notificationSettingsProvider = StreamProvider<NotificationSettings>((
  ref,
) async* {
  final repository = await ref.watch(konkoorRepositoryProvider.future);
  yield* repository.watchNotificationSettings();
});
