part of '../../feature_pages.dart';

final studyDayProvider = NotifierProvider<StudyDayNotifier, DateTime>(
  StudyDayNotifier.new,
);

class StudyDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void syncToday() {
    final now = DateTime.now();
    final midnight = DateTime(now.year, now.month, now.day);
    if (state != midnight) state = midnight;
  }
}

final studyTimerProvider =
    NotifierProvider<StudyTimerController, StudyTimerState>(
      StudyTimerController.new,
    );

class StudyTimerState {
  const StudyTimerState({
    this.mode = 'pomodoro',
    this.clock = const StudyClock(),
    this.workMinutes = 25,
    this.breakMinutes = 5,
    this.breakPhase = false,
    this.subject = '',
    this.sessionId = '',
    this.alertSessionId = '',
    this.cycles = 0,
    this.focusMode = false,
    this.ready = false,
    this.error,
  });
  final String mode, subject, sessionId, alertSessionId;
  final StudyClock clock;
  final int workMinutes, breakMinutes, cycles;
  final bool breakPhase, focusMode, ready;
  final String? error;
  bool get running => clock.running;
  bool get alerting => alertSessionId.isNotEmpty;
  bool get countingUp => mode != 'pomodoro';
  int get duration => (breakPhase ? breakMinutes : workMinutes) * 60;
  DateTime? get deadline => countingUp || !running
      ? null
      : clock.runningSince!.add(
          Duration(seconds: duration - clock.elapsedSeconds),
        );
  int secondsAt(DateTime now) =>
      countingUp ? clock.elapsedAt(now) : clock.remainingAt(now, duration);
  StudyTimerState copyWith({
    String? mode,
    String? subject,
    String? sessionId,
    String? alertSessionId,
    StudyClock? clock,
    int? workMinutes,
    int? breakMinutes,
    int? cycles,
    bool? breakPhase,
    bool? focusMode,
    bool? ready,
    String? error,
    bool clearError = false,
  }) => StudyTimerState(
    mode: mode ?? this.mode,
    clock: clock ?? this.clock,
    workMinutes: workMinutes ?? this.workMinutes,
    breakMinutes: breakMinutes ?? this.breakMinutes,
    breakPhase: breakPhase ?? this.breakPhase,
    subject: subject ?? this.subject,
    sessionId: sessionId ?? this.sessionId,
    alertSessionId: alertSessionId ?? this.alertSessionId,
    cycles: cycles ?? this.cycles,
    focusMode: focusMode ?? this.focusMode,
    ready: ready ?? this.ready,
    error: clearError ? null : error ?? this.error,
  );
}

class StudyTimerController extends Notifier<StudyTimerState> {
  Timer? _ticker;
  Future<void> _writes = Future.value();
  bool _finishing = false;
  StreamSubscription<NotificationSettings>? _settingsSub;
  KonkoorPlannerRepository? _settingsRepo;
  bool? _lastBreakRemindersEnabled;
  int? _lastShortBreakMinutes;

  @override
  StudyTimerState build() {
    ref.listen<AsyncValue<KonkoorPlannerRepository>>(
      konkoorRepositoryProvider,
      (_, next) {
        final repo = next.asData?.value;
        if (repo == null) {
          _detachSettingsRepo();
        } else {
          _attachSettingsRepo(repo);
        }
      },
      fireImmediately: true,
    );
    ref.onDispose(() {
      _ticker?.cancel();
      _detachSettingsRepo();
    });
    Future.microtask(_restore);
    return const StudyTimerState();
  }

  void _attachSettingsRepo(KonkoorPlannerRepository repo) {
    if (identical(_settingsRepo, repo)) return;
    _detachSettingsRepo();
    _settingsRepo = repo;
    _settingsSub = repo.watchNotificationSettings().listen(
      (settings) {
        final previous = _lastBreakRemindersEnabled;
        final prevShort = _lastShortBreakMinutes;
        _lastBreakRemindersEnabled = settings.breakRemindersEnabled;
        _lastShortBreakMinutes = settings.shortBreakMinutes;
        final nextBreak = settings.shortBreakMinutes.clamp(1, 120);
        if (prevShort != settings.shortBreakMinutes &&
            ref.mounted &&
            state.ready &&
            !state.running &&
            state.clock.elapsedSeconds == 0 &&
            !state.breakPhase &&
            state.sessionId.isEmpty &&
            state.breakMinutes != nextBreak) {
          state = state.copyWith(breakMinutes: nextBreak);
        }
        if (previous == settings.breakRemindersEnabled) return;
        if (ref.mounted && state.ready && state.running && state.breakPhase) {
          unawaited(_syncNativeAlert());
        }
      },
      onError: (_) {},
    );
  }

  void _detachSettingsRepo() {
    unawaited(_settingsSub?.cancel());
    _settingsSub = null;
    _settingsRepo = null;
    _lastBreakRemindersEnabled = null;
    _lastShortBreakMinutes = null;
  }

  Future<void> _restore() async {
    try {
      final db = ref.read(databaseProvider);
      final preference = await (db.select(
        db.appPreferences,
      )..where((p) => p.key.equals('activeStudyTimer'))).getSingleOrNull();
      if (!ref.mounted) return;
      if (preference != null) {
        final saved = jsonDecode(preference.value) as Map<String, dynamic>;
        final mode = saved['mode'] as String? ?? 'pomodoro';
        state = StudyTimerState(
          mode: ['pomodoro', 'study', 'stopwatch'].contains(mode)
              ? mode
              : 'pomodoro',
          clock: StudyClock(
            elapsedSeconds: (saved['elapsed'] as int? ?? 0).clamp(0, 31536000),
            runningSince: DateTime.tryParse(saved['since'] as String? ?? ''),
          ),
          workMinutes: (saved['work'] as int? ?? 25).clamp(1, 180),
          breakMinutes: (saved['break'] as int? ?? 5).clamp(1, 240),
          breakPhase: saved['breakPhase'] == true,
          subject: saved['subject'] as String? ?? '',
          sessionId: saved['id'] as String? ?? '',
          alertSessionId: saved['alertId'] as String? ?? '',
          cycles: saved['cycles'] as int? ?? 0,
          focusMode: saved['focusMode'] == true,
          ready: true,
        );
      } else {
        final repo = ref.read(konkoorRepositoryProvider).asData?.value;
        final hiveBreak = repo == null
            ? null
            : _readNotificationSettings().shortBreakMinutes.clamp(1, 120);
        state = state.copyWith(
          ready: true,
          breakMinutes: hiveBreak ?? state.breakMinutes,
        );
      }
      _ensureTicker();
      await refresh();
    } catch (_) {
      if (ref.mounted) {
        final english = ref.read(languageProvider);
        state = state.copyWith(
          ready: true,
          error: english
              ? 'Could not restore timer; you can start a new session.'
              : 'بازیابی زمان‌سنج ممکن نشد؛ می‌توانی جلسهٔ تازه‌ای شروع کنی.',
        );
      }
    }
  }

  void _ensureTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  /// Reconcile wall-clock time immediately after returning from the lock screen.
  Future<void> refresh() async {
    if (!ref.mounted || !state.ready) return;
    ref.read(studyDayProvider.notifier).syncToday();
    if (PlatformServices.supportsBackgroundAlarms) {
      final ringing = await PlatformServices.pendingStudyTimerId();
      if (!ref.mounted) return;
      state = state.copyWith(alertSessionId: ringing ?? '');
    }
    if (state.running &&
        !state.countingUp &&
        state.clock.elapsedAt(DateTime.now()) >= state.duration) {
      await _completePhase();
      return;
    }
    state = state.copyWith();
    await _syncNativeAlert();
  }

  NotificationSettings _readNotificationSettings() {
    final repo = ref.read(konkoorRepositoryProvider).asData?.value;
    if (repo != null) {
      try {
        return repo.getNotificationSettings();
      } catch (_) {
        // Fall back safely when Hive boxes are closed or unavailable.
      }
    }
    return const NotificationSettings();
  }

  Future<void> _syncNativeAlert() async {
    if (!ref.mounted || !PlatformServices.supportsBackgroundAlarms) return;
    final snapshot = state;
    final deadline = snapshot.deadline;
    final settings = _readNotificationSettings();
    if (deadline == null ||
        (snapshot.breakPhase && !settings.breakRemindersEnabled)) {
      if (snapshot.sessionId.isNotEmpty) {
        await PlatformServices.cancelStudyTimer(
          snapshot.sessionId,
          dismissRinging: false,
        );
      }
      return;
    }
    final english = ref.read(languageProvider);
    final scheduled = await PlatformServices.scheduleStudyTimer(
      snapshot.sessionId,
      deadline,
      title: snapshot.breakPhase
          ? (english
                ? 'Break is over — ready to study?'
                : 'استراحت تمام شد؛ آمادهٔ مطالعه‌ای؟')
          : (english
                ? 'Great work! Study session complete'
                : 'آفرین! زمان مطالعه تمام شد'),
    );
    if (!ref.mounted) return;
    if (state.sessionId != snapshot.sessionId ||
        !state.running ||
        state.deadline != deadline) {
      await _syncNativeAlert();
      return;
    }
    if (!scheduled &&
        ref.mounted &&
        state.running &&
        state.sessionId == snapshot.sessionId) {
      state = state.copyWith(
        error: english
            ? 'Timer is running; enable notification and exact alarm permissions for background alerts.'
            : 'زمان‌سنج ادامه دارد؛ برای زنگ پایان در پس‌زمینه، مجوز اعلان و آلارم دقیق را فعال کن.',
      );
    } else if (scheduled &&
        ref.mounted &&
        state.running &&
        state.sessionId == snapshot.sessionId) {
      state = state.copyWith(clearError: true);
    }
  }

  void _tick() {
    if (!ref.mounted) return;
    ref.read(studyDayProvider.notifier).syncToday();
    if (!state.running) return;
    if (!state.countingUp &&
        state.clock.elapsedAt(DateTime.now()) >= state.duration) {
      unawaited(_completePhase());
    } else {
      state = state.copyWith();
    }
  }

  Future<void> _persist() {
    final snapshot = state;
    final payload = jsonEncode({
      'mode': snapshot.mode,
      'elapsed': snapshot.clock.elapsedSeconds,
      'since': snapshot.clock.runningSince?.toIso8601String(),
      'work': snapshot.workMinutes,
      'break': snapshot.breakMinutes,
      'breakPhase': snapshot.breakPhase,
      'subject': snapshot.subject,
      'id': snapshot.sessionId,
      'alertId': snapshot.alertSessionId,
      'cycles': snapshot.cycles,
      'focusMode': snapshot.focusMode,
    });
    final db = ref.read(databaseProvider);
    _writes = _writes
        .catchError((Object _) {})
        .then((_) => db.savePreference('activeStudyTimer', payload));
    return _writes;
  }

  Future<void> configure({
    String? mode,
    int? workMinutes,
    int? breakMinutes,
    String? subject,
    bool? focusMode,
  }) async {
    if (!state.ready || state.running || state.clock.elapsedSeconds > 0) return;
    state = state.copyWith(
      mode: mode,
      workMinutes: workMinutes,
      breakMinutes: breakMinutes,
      subject: subject,
      focusMode: focusMode,
      breakPhase: mode == null ? null : false,
      clearError: true,
    );
    await _persist();
  }

  Future<void> start({bool focusMode = false}) async {
    if (!state.ready || state.running || _finishing) return;
    final settings = _readNotificationSettings();
    final effectiveFocusMode =
        focusMode || (settings.dndFocusModeEnabled && !state.breakPhase);
    // Starting the next phase is an explicit acknowledgement of the last alarm.
    final oldAlertId = state.alertSessionId;
    state = state.copyWith(
      clock: state.clock.start(DateTime.now()),
      sessionId: state.sessionId.isEmpty ? const Uuid().v4() : state.sessionId,
      focusMode: effectiveFocusMode,
      alertSessionId: '',
      clearError: true,
    );
    _ensureTicker();
    await _persist();
    if (oldAlertId.isNotEmpty) {
      await PlatformServices.cancelStudyTimer(oldAlertId);
    }
    if (!ref.mounted || !state.running) return;
    if (effectiveFocusMode && state.running) {
      await PlatformServices.setFocusMode(true);
    }
    if (!ref.mounted || !state.running) return;
    if (!state.countingUp &&
        PlatformServices.supportsBackgroundAlarms &&
        (!state.breakPhase || settings.breakRemindersEnabled)) {
      await PlatformServices.requestTimerPermissions();
    }
    if (ref.mounted) await _syncNativeAlert();
  }

  Future<void> pause() async {
    if (!state.running) return;
    state = state.copyWith(clock: state.clock.pause(DateTime.now()));
    await PlatformServices.cancelStudyTimer(
      state.sessionId,
      dismissRinging: false,
    );
    if (state.focusMode) await PlatformServices.setFocusMode(false);
    await _persist();
  }

  Future<void> reset() async {
    if (state.running || _finishing) return;
    await dismissAlert();
    await PlatformServices.cancelStudyTimer(state.sessionId);
    state = state.copyWith(
      clock: const StudyClock(),
      sessionId: '',
      breakPhase: false,
      clearError: true,
    );
    await _persist();
  }

  Future<void> finish() async {
    if (_finishing) return;
    _finishing = true;
    final snapshot = state;
    final endedAt = DateTime.now();
    await dismissAlert();
    state = state.copyWith(clock: state.clock.pause(endedAt));
    await PlatformServices.cancelStudyTimer(snapshot.sessionId);
    if (snapshot.focusMode) await PlatformServices.setFocusMode(false);
    try {
      if (!snapshot.breakPhase) {
        final seconds = snapshot.clock.elapsedAt(endedAt);
        await _saveSession(
          snapshot,
          snapshot.countingUp ? seconds : seconds.clamp(0, snapshot.duration),
          endedAt: endedAt,
        );
      }
      if (!ref.mounted) return;
      state = state.copyWith(
        clock: const StudyClock(),
        sessionId: '',
        breakPhase: false,
        focusMode: false,
        clearError: true,
      );
      await _persist();
    } catch (_) {
      if (ref.mounted) {
        final english = ref.read(languageProvider);
        state = state.copyWith(
          error: english
              ? 'Could not save session; please try again.'
              : 'ذخیرهٔ جلسه انجام نشد؛ دوباره تلاش کن.',
        );
      }
    } finally {
      _finishing = false;
    }
  }

  Future<void> _saveSession(
    StudyTimerState snapshot,
    int seconds, {
    required DateTime endedAt,
  }) async {
    if (seconds < 60 || snapshot.sessionId.isEmpty) return;
    final db = ref.read(databaseProvider);
    // Stable session ID makes retrying a failed save safe.
    await db
        .into(db.studySessions)
        .insertOnConflictUpdate(
          StudySessionsCompanion.insert(
            id: snapshot.sessionId,
            subject: Value(
              snapshot.subject.trim().isEmpty
                  ? 'مطالعه آزاد'
                  : snapshot.subject.trim(),
            ),
            durationMinutes: seconds ~/ 60,
            startedAt: endedAt.subtract(Duration(seconds: seconds)),
          ),
        );
  }

  Future<void> _completePhase() async {
    if (_finishing) return;
    _finishing = true;
    final snapshot = state;
    final settings = _readNotificationSettings();
    final allowBreakAlert =
        !snapshot.breakPhase || settings.breakRemindersEnabled;
    state = state.copyWith(clock: StudyClock(elapsedSeconds: state.duration));
    final nativeRinging = allowBreakAlert
        ? await PlatformServices.completeStudyTimer(snapshot.sessionId)
        : false;
    if (ref.mounted && nativeRinging) {
      // The stop action must stay available even if recording this session fails.
      state = state.copyWith(alertSessionId: snapshot.sessionId);
    }
    if (snapshot.focusMode) await PlatformServices.setFocusMode(false);
    try {
      if (!snapshot.breakPhase) {
        await _saveSession(
          snapshot,
          snapshot.duration,
          endedAt: snapshot.deadline ?? DateTime.now(),
        );
      }
      if (!ref.mounted) return;
      final repo = ref.read(konkoorRepositoryProvider).asData?.value;
      final nextCycles = snapshot.cycles + (snapshot.breakPhase ? 0 : 1);
      var nextBreakMinutes = snapshot.breakMinutes;
      if (!snapshot.breakPhase && repo != null) {
        final isLongBreak =
            settings.sessionsBeforeLongBreak > 0 &&
            nextCycles % settings.sessionsBeforeLongBreak == 0;
        nextBreakMinutes =
            (isLongBreak
                    ? settings.longBreakMinutes
                    : settings.shortBreakMinutes)
                .clamp(1, 240);
      }
      state = state.copyWith(
        clock: const StudyClock(),
        sessionId: '',
        alertSessionId: nativeRinging ? snapshot.sessionId : '',
        breakPhase: !snapshot.breakPhase,
        breakMinutes: nextBreakMinutes,
        focusMode: false,
        cycles: nextCycles,
        clearError: true,
      );
      await _persist();
      if (allowBreakAlert) {
        if (!nativeRinging) unawaited(SystemSound.play(SystemSoundType.alert));
        unawaited(HapticFeedback.mediumImpact());
      }
    } catch (_) {
      if (ref.mounted) {
        final english = ref.read(languageProvider);
        state = state.copyWith(
          error: english
              ? 'Could not save session; tap Finish to retry.'
              : 'ذخیرهٔ جلسه انجام نشد؛ دکمهٔ پایان را بزن.',
        );
      }
    } finally {
      _finishing = false;
    }
  }

  Future<void> dismissAlert() async {
    final id = state.alertSessionId;
    if (id.isEmpty) return;
    await PlatformServices.cancelStudyTimer(id);
    if (!ref.mounted || state.alertSessionId != id) return;
    state = state.copyWith(alertSessionId: '');
    await _persist();
  }
}

class StudyTimerPage extends ConsumerWidget {
  const StudyTimerPage({this.focusOnly = false, super.key});
  final bool focusOnly;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final primary = scheme.primary;
    final secondary = Color.lerp(primary, scheme.tertiary, .42) ?? primary;
    final muted = AppColors.mutedOf(context);
    final state = ref.watch(studyTimerProvider);
    final controller = ref.read(studyTimerProvider.notifier);
    final english = ref.watch(languageProvider);
    String tr(String fa, String en) => english ? en : fa;
    String digits(Object value) => english ? '$value' : faDigits(value);
    final seconds = state.secondsAt(DateTime.now());
    final locked = state.running || state.clock.elapsedSeconds > 0;
    final sessions = ref.watch(_todayStudySessionsProvider);
    final progress = state.countingUp
        ? ((seconds % 3600) / 3600.0)
        : (1 - seconds / state.duration).clamp(0.0, 1.0);
    final timeText = english
        ? formatDuration(seconds).replaceAllMapped(
            RegExp('[۰-۹]'),
            (m) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!).toString(),
          )
        : formatDuration(seconds);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.textScrimOf(context),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                tr(
                  'هر دقیقه، یک قدم به هدفت نزدیک‌تر.',
                  'One focused minute at a time.',
                ),
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (!focusOnly)
            AnimatedCapsuleSegmented<String>(
              selected: state.mode,
              enabled: !(locked || !state.ready),
              onChanged: (mode) => controller.configure(mode: mode),
              segments: [
                CapsuleSegment<String>(
                  value: 'pomodoro',
                  label: tr('پومودورو', 'Pomodoro'),
                  icon: Icons.timelapse_rounded,
                ),
                CapsuleSegment<String>(
                  value: 'study',
                  label: tr('تایمر درس', 'Study'),
                  icon: Icons.menu_book_rounded,
                ),
                CapsuleSegment<String>(
                  value: 'stopwatch',
                  label: tr('کرنومتر', 'Stopwatch'),
                  icon: Icons.timer_rounded,
                ),
              ],
            ),
          const SizedBox(height: 10),
          AnimatedContainer(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: primary.withValues(alpha: state.running ? .55 : .26),
                width: state.running ? 1.4 : 1.0,
              ),
              boxShadow: [
                BoxShadow(
                  color: primary.withValues(
                    alpha: state.running
                        ? (dark ? .24 : .16)
                        : (dark ? .08 : .05),
                  ),
                  blurRadius: state.running ? 26 : 14,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                MiniCapsuleBadge(
                  label: state.breakPhase
                      ? tr('زمان استراحت', 'Break time')
                      : state.running
                      ? tr('در حال تمرکز', 'Focus in progress')
                      : tr('برای تمرکز آماده‌ای؟', 'Ready to focus?'),
                  icon: state.breakPhase
                      ? Icons.coffee_outlined
                      : Icons.spa_outlined,
                  color: primary,
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: 176,
                  height: 176,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (state.running)
                        _FocusPulseAura(
                          color: primary,
                          reduceMotion: reduceMotion,
                        ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TimerRingPainter(
                            progress: progress,
                            primary: primary,
                            secondary: secondary,
                            trackColor: primary.withValues(alpha: .13),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AnimatedSwitcher(
                              duration: reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 220),
                              transitionBuilder: (child, anim) =>
                                  FadeTransition(opacity: anim, child: child),
                              child: Text(
                                timeText,
                                key: const Key('timer-display'),
                                style: const TextStyle(
                                  fontSize: 44,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: locked
                        ? null
                        : () => _subject(context, ref, state.subject),
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                    label: Text(
                      state.subject.isEmpty
                          ? tr('انتخاب درس یا موضوع', 'Choose a subject')
                          : state.subject,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow =
                        constraints.maxWidth < 310 ||
                        MediaQuery.textScalerOf(context).scale(13.5) > 17;
                    final startBtn = FilledButton.icon(
                      key: const Key('timer-toggle'),
                      onPressed: !state.ready
                          ? null
                          : () => state.running
                                ? controller.pause()
                                : controller.start(focusMode: focusOnly),
                      icon: Icon(
                        state.running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(
                        state.running
                            ? tr('مکث', 'Pause')
                            : state.clock.elapsedSeconds > 0
                            ? tr('ادامه', 'Resume')
                            : tr('شروع', 'Start'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                    );
                    final finishBtn = OutlinedButton.icon(
                      key: const Key('timer-finish'),
                      onPressed:
                          !state.ready ||
                              (!state.running &&
                                  state.clock.elapsedSeconds == 0)
                          ? null
                          : controller.finish,
                      icon: const Icon(Icons.stop_rounded, size: 19),
                      label: Text(
                        tr('پایان و ثبت', 'Finish and save'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                    final resetBtn = IconButton(
                      tooltip: tr('شروع دوباره', 'Reset'),
                      onPressed: state.running ? null : controller.reset,
                      icon: const Icon(Icons.refresh_rounded),
                    );
                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          startBtn,
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(child: finishBtn),
                              const SizedBox(width: 4),
                              resetBtn,
                            ],
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: startBtn),
                        const SizedBox(width: 8),
                        Expanded(child: finishBtn),
                        resetBtn,
                      ],
                    );
                  },
                ),
                if (state.alerting) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('timer-dismiss-alarm'),
                      onPressed: controller.dismissAlert,
                      icon: const Icon(Icons.volume_off_rounded),
                      label: Text(
                        tr('قطع صدای پایان زمان‌سنج', 'Stop timer alarm'),
                      ),
                    ),
                  ),
                ],
                if (state.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      state.error!,
                      style: TextStyle(color: AppColors.redOf(context)),
                    ),
                  ),
              ],
            ),
          ),
          if (state.mode == 'pomodoro') ...[
            SectionTitle(tr('زمان کار و استراحت', 'Work and break duration')),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: locked ? null : () => _settings(context, ref),
                    icon: const Icon(Icons.tune_rounded, size: 17),
                    label: Text(
                      '${digits(state.workMinutes)} ${tr('کار', 'work')} / ${digits(state.breakMinutes)} ${tr('استراحت', 'break')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                MiniCapsuleBadge(
                  label: '${digits(state.cycles)} ${tr('چرخه', 'cycles')}',
                  color: primary,
                  icon: Icons.repeat_rounded,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final minutes in [15, 25, 45, 60])
                  AnimatedCapsule(
                    label: '${digits(minutes)} ${tr('دقیقه', 'min')}',
                    selected: state.workMinutes == minutes,
                    enabled: !locked,
                    compact: true,
                    onTap: locked
                        ? null
                        : () => controller.configure(workMinutes: minutes),
                  ),
              ],
            ),
          ],
          SectionTitle(tr('مطالعهٔ امروز', 'Today’s study')),
          sessions.when(
            data: (items) => Column(
              children: [
                InfoTile(
                  icon: Icons.insights_rounded,
                  title:
                      '${digits(items.fold<int>(0, (sum, item) => sum + item.durationMinutes))} ${tr('دقیقه مطالعه ثبت‌شده', 'minutes recorded')}',
                  subtitle: tr(
                    'جلسه‌های یک دقیقه‌ای و بیشتر به آمار اضافه می‌شوند.',
                    'Sessions of one minute or more count toward your progress.',
                  ),
                  color: primary,
                ),
                ...items.map(
                  (session) => InfoTile(
                    icon: Icons.history_rounded,
                    title: session.subject,
                    subtitle:
                        '${digits(session.durationMinutes)} ${tr('دقیقه', 'min')} · ${formatClock(session.startedAt)}',
                    color: AppColors.blueOf(context),
                  ),
                ),
              ],
            ),
            error: (_, _) => Text(
              tr('خواندن آمار ممکن نشد.', 'Could not load study history.'),
            ),
            loading: () => const LinearProgressIndicator(),
          ),
          const SizedBox(height: 12),
          // Quick links to whole-hour leaderboards & study charts
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('open-leaderboards-from-timer'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SceneScaffold(
                      title: tr('لیدربورد ۱۰ نفر برتر', 'Top 10 Leaderboards'),
                      body: const LeaguePage(),
                    ),
                  ),
                ),
                icon: const Icon(Icons.emoji_events_outlined, size: 17),
                label: Text(tr('لیدربورد ۱۰ نفر برتر', 'Top 10 Leaderboards')),
              ),
              OutlinedButton.icon(
                key: const Key('open-analytics-from-timer'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SceneScaffold(
                      title: tr('نمودارهای مطالعه', 'Study charts'),
                      body: const DashboardPage(),
                    ),
                  ),
                ),
                icon: const Icon(Icons.show_chart_rounded, size: 17),
                label: Text(tr('نمودارهای مطالعه', 'Study charts')),
              ),
            ],
          ),
          if (focusOnly && PlatformServices.supportsBackgroundAlarms)
            OutlinedButton.icon(
              onPressed: () async {
                await PlatformServices.requestFocusPermission();
              },
              icon: const Icon(Icons.notifications_off_outlined, size: 18),
              label: Text(
                tr('دسترسی حالت مزاحم نشوید', 'Do Not Disturb permission'),
              ),
            ),
          if (focusOnly)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                tr(
                  'برای خروج از جلسهٔ فعال، تأیید لازم است. برای سکوت اعلان‌های سیستم از حالت مزاحم نشوید دستگاه استفاده کن.',
                  'Leaving an active focus session requires confirmation. Use your device’s Do Not Disturb setting for system notifications.',
                ),
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _subject(
    BuildContext context,
    WidgetRef ref,
    String current,
  ) async {
    final english = ref.read(languageProvider);
    final text = TextEditingController(text: current);
    final books = await ref
        .read(databaseProvider)
        .select(ref.read(databaseProvider).books)
        .get();
    final grade = profilePreference(ref, 'profile.grade', '12');
    final profileMajor = profilePreference(ref, 'profile.subject', '');
    final track = inferTrackFromText(profileMajor);
    final curriculum = grade == 'student' || grade == 'graduate'
        ? (general: <CurriculumSubject>[], specialized: <CurriculumSubject>[])
        : groupedCurriculumSubjects(
            grade: grade == 'elementary' ||
                    {'7', '8', '9', '10', '11', '12'}.contains(grade)
                ? grade
                : '12',
            track: track,
          );
    if (!context.mounted) {
      text.dispose();
      return;
    }
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => _DialogControllers(
        controllers: [text],
        child: AlertDialog(
          title: Text(english ? 'Study subject' : 'انتخاب درس یا موضوع'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: text,
                  maxLength: 80,
                  decoration: InputDecoration(
                    labelText: english
                        ? 'Book or custom topic'
                        : 'درس یا موضوع دلخواه',
                  ),
                ),
                if (curriculum.specialized.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    english
                        ? 'Specialized (${trackLabel(track, english: true)})'
                        : 'دروس تخصصی (${trackLabel(track)})',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: curriculum.specialized
                        .map(
                          (s) => ActionChip(
                            label: Text(
                              english ? s.titleEn : s.title,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onPressed: () => text.text = s.title,
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (curriculum.general.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    english ? 'General subjects' : 'دروس عمومی (مشترک)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: curriculum.general
                        .map(
                          (s) => ActionChip(
                            label: Text(
                              english ? s.titleEn : s.title,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            onPressed: () => text.text = s.title,
                          ),
                        )
                        .toList(),
                  ),
                ],
                if (books.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    english ? 'My books' : 'کتاب‌های من',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: books
                        .map(
                          (book) => ActionChip(
                            label: Text(book.title),
                            onPressed: () => text.text = book.title,
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(english ? 'Cancel' : 'انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, text.text.trim()),
              child: Text(english ? 'Select' : 'انتخاب'),
            ),
          ],
        ),
      ),
    );
    if (saved != null) {
      await ref.read(studyTimerProvider.notifier).configure(subject: saved);
    }
  }

  Future<void> _settings(BuildContext context, WidgetRef ref) async {
    final english = ref.read(languageProvider);
    final state = ref.read(studyTimerProvider);
    var work = state.workMinutes.toDouble(),
        rest = state.breakMinutes.toDouble();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(english ? 'Custom duration' : 'زمان دلخواه'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  english
                      ? 'Study: ${work.round()} min'
                      : 'مطالعه: ${faDigits(work.round())} دقیقه',
                ),
                Slider(
                  value: work,
                  min: 1,
                  max: 180,
                  divisions: 179,
                  onChanged: (v) => setDialog(() => work = v),
                ),
                Text(
                  english
                      ? 'Break: ${rest.round()} min'
                      : 'استراحت: ${faDigits(rest.round())} دقیقه',
                ),
                Slider(
                  value: rest,
                  min: 1,
                  max: 60,
                  divisions: 59,
                  onChanged: (v) => setDialog(() => rest = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(english ? 'Cancel' : 'انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(english ? 'Save' : 'ذخیره'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await ref
          .read(studyTimerProvider.notifier)
          .configure(workMinutes: work.round(), breakMinutes: rest.round());
    }
  }
}

final _todayStudySessionsProvider = StreamProvider<List<StudySession>>((ref) {
  final db = ref.watch(databaseProvider);
  final midnight = ref.watch(studyDayProvider);
  final nextMidnight = midnight.add(const Duration(days: 1));
  return (db.select(db.studySessions)
        ..where(
          (row) =>
              row.startedAt.isBiggerOrEqualValue(midnight) &
              row.startedAt.isSmallerThanValue(nextMidnight),
        )
        ..orderBy([(row) => OrderingTerm.desc(row.startedAt)]))
      .watch();
});

class FocusModePage extends ConsumerWidget {
  const FocusModePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PopScope(
    canPop: !ref.watch(studyTimerProvider).running,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final english = ref.read(languageProvider);
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(english ? 'Are you sure?' : 'آیا مطمئنی؟'),
          content: Text(
            english
                ? 'Leaving will pause your focus session and keep your progress.'
                : 'با خروج، جلسهٔ تمرکز مکث می‌شود و پیشرفتت باقی می‌ماند.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(english ? 'Keep focusing' : 'ادامهٔ تمرکز'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(english ? 'Leave' : 'خروج'),
            ),
          ],
        ),
      );
      if (leave == true) {
        unawaited(ref.read(studyTimerProvider.notifier).pause());
        if (context.mounted) Navigator.of(context).pop();
      }
    },
    child: const StudyTimerPage(focusOnly: true),
  );
}

class _FocusPulseAura extends StatefulWidget {
  const _FocusPulseAura({required this.color, required this.reduceMotion});
  final Color color;
  final bool reduceMotion;

  @override
  State<_FocusPulseAura> createState() => _FocusPulseAuraState();
}

class _FocusPulseAuraState extends State<_FocusPulseAura>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (!widget.reduceMotion) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _FocusPulseAura oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.reduceMotion) {
      return Container(
        width: 160,
        height: 160,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color.withValues(alpha: .08),
        ),
      );
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.scale(
          scale: 0.94 + t * 0.08,
          child: Container(
            width: 166,
            height: 166,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color.withValues(alpha: .05 + t * .07),
            ),
          ),
        );
      },
    );
  }
}

class _TimerRingPainter extends CustomPainter {
  const _TimerRingPainter({
    required this.progress,
    required this.primary,
    required this.secondary,
    required this.trackColor,
  });

  final double progress;
  final Color primary;
  final Color secondary;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.shortestSide / 2) - 10;
    const strokeWidth = 10.0;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    if (progress <= 0) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final sweep = 2 * 3.141592653589793 * progress.clamp(0.0, 1.0);
    final startAngle = -3.141592653589793 / 2;

    canvas.drawArc(
      rect,
      startAngle,
      sweep,
      false,
      Paint()
        ..color = primary.withValues(alpha: .28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth + 5
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    canvas.drawArc(
      rect,
      startAngle,
      sweep,
      false,
      Paint()
        ..shader = SweepGradient(
          startAngle: 0,
          endAngle: 2 * 3.141592653589793,
          colors: [primary, secondary, primary],
          transform: const GradientRotation(-3.141592653589793 / 2),
        ).createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.trackColor != trackColor;
}
