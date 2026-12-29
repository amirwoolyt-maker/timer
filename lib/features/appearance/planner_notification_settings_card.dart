// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notifications/planner_notification_service.dart';
import '../../core/notifications/planner_reminder_coordinator.dart';
import '../../core/platform/platform_services.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_scenes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/animated_capsule.dart';
import '../../core/widgets/bubble_clock.dart';
import '../../data/konkoor_db/konkoor_db.dart';

/// Reusable Konkoor smart notifications & rest-toggle settings card backed by
/// Hive CE. Safe to embed inside `SettingsPage` or a future admin panel.
class PlannerNotificationSettingsCard extends ConsumerStatefulWidget {
  const PlannerNotificationSettingsCard({super.key});

  @override
  ConsumerState<PlannerNotificationSettingsCard> createState() =>
      _PlannerNotificationSettingsCardState();
}

class _PlannerNotificationSettingsCardState
    extends ConsumerState<PlannerNotificationSettingsCard> {
  static const List<int> _leadPresets = <int>[0, 5, 10, 15, 30];

  bool _requestingPermission = false;
  bool _saving = false;

  String _num(Object value, {required bool english}) =>
      english ? '$value' : faDigits(value);

  String _formatMinutesClock(int totalMinutes, {required bool english}) {
    final normalized = totalMinutes.clamp(0, 1440);
    if (normalized == 1440) {
      return english ? '24:00' : faDigits('24:00');
    }
    final hh = (normalized ~/ 60).toString().padLeft(2, '0');
    final mm = (normalized % 60).toString().padLeft(2, '0');
    final raw = '$hh:$mm';
    return english ? raw : faDigits(raw);
  }

  Future<void> _saveSettings(
    KonkoorPlannerRepository repo,
    NotificationSettings next,
  ) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await repo.saveNotificationSettings(next);
    } catch (_) {
      if (!mounted) return;
      final english = ref.read(languageProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              english
                  ? 'Could not save notification settings.'
                  : 'ذخیره تنظیمات یادآور انجام نشد.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleFlag(
    KonkoorPlannerRepository repo,
    NotificationToggle toggle,
    bool value,
  ) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await repo.toggleNotificationFlag(toggle, value);
    } catch (_) {
      if (!mounted) return;
      final english = ref.read(languageProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              english
                  ? 'Could not update reminder toggle.'
                  : 'تغییر وضعیت یادآور ذخیره نشد.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _requestPermissions() async {
    if (_requestingPermission) return;
    setState(() => _requestingPermission = true);
    try {
      await PlatformServices.requestTimerPermissions();
      if (!mounted) return;
      await ref
          .read(plannerReminderCoordinatorProvider.notifier)
          .reconcileNow(refreshTimezone: true);
    } finally {
      if (mounted) setState(() => _requestingPermission = false);
    }
  }

  Future<void> _pickSummaryTime(
    KonkoorPlannerRepository repo,
    NotificationSettings settings,
  ) async {
    final english = ref.read(languageProvider);
    final picked = await showBubbleTimePicker(
      context: context,
      english: english,
      title: english ? 'Daily summary time' : 'ساعت خلاصهٔ روزانه',
      initialTime: TimeOfDay(
        hour: settings.dailySummaryHour.clamp(0, 23),
        minute: settings.dailySummaryMinute.clamp(0, 59),
      ),
    );
    if (picked == null || !mounted) return;
    await _saveSettings(
      repo,
      settings.copyWith(
        dailySummaryHour: picked.hour,
        dailySummaryMinute: picked.minute,
      ),
    );
  }

  Future<void> _pickQuietBoundary(
    KonkoorPlannerRepository repo,
    NotificationSettings settings, {
    required bool isStart,
  }) async {
    final current = isStart
        ? settings.quietStartMinutes
        : settings.quietEndMinutes;
    final clamped = current.clamp(0, 1439);
    final english = ref.read(languageProvider);
    final picked = await showBubbleTimePicker(
      context: context,
      english: english,
      title: isStart
          ? (english ? 'Quiet hours start' : 'شروع ساعات سکوت')
          : (english ? 'Quiet hours end' : 'پایان ساعات سکوت'),
      initialTime: TimeOfDay(hour: clamped ~/ 60, minute: clamped % 60),
    );
    if (picked == null || !mounted) return;
    final minutes = picked.hour * 60 + picked.minute;
    await _saveSettings(
      repo,
      isStart
          ? settings.copyWith(quietStartMinutes: minutes)
          : settings.copyWith(quietEndMinutes: minutes),
    );
  }

  ({String label, Color color, IconData icon}) _statusBadgeInfo(
    BuildContext context,
    PlannerNotificationState state,
    Color accent,
    bool english,
  ) {
    final amber = AppColors.amberOf(context);
    final danger = AppColors.redOf(context);
    final muted = AppColors.mutedOf(context);
    return switch (state.status) {
      PlannerNotificationStatus.synced => (
        label: english ? 'Active · Exact' : 'فعال · زمان‌بندی دقیق',
        color: accent,
        icon: Icons.notifications_active_rounded,
      ),
      PlannerNotificationStatus.syncedInexact => (
        label: english ? 'Inexact timing' : 'زمان‌بندی تقریبی',
        color: amber,
        icon: Icons.schedule_rounded,
      ),
      PlannerNotificationStatus.permissionDenied => (
        label: english ? 'Permission needed' : 'نیاز به مجوز اعلان',
        color: danger,
        icon: Icons.notifications_off_rounded,
      ),
      PlannerNotificationStatus.disabled => (
        label: english ? 'All reminders off' : 'همه یادآورها خاموش',
        color: muted,
        icon: Icons.notifications_paused_rounded,
      ),
      PlannerNotificationStatus.unsupported => (
        label: english ? 'Android only' : 'مخصوص اندروید',
        color: muted,
        icon: Icons.phone_android_rounded,
      ),
      PlannerNotificationStatus.error => (
        label: english ? 'Scheduling error' : 'خطا در زمان‌بندی',
        color: danger,
        icon: Icons.error_outline_rounded,
      ),
      PlannerNotificationStatus.idle => (
        label: english ? 'Checking status' : 'در حال بررسی وضعیت',
        color: muted,
        icon: Icons.hourglass_top_rounded,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final dark = ref.watch(darkModeProvider);
    final scene = ref.watch(appSceneProvider);
    final accent = dark ? scene.accent : scene.lightAccent;
    final muted = AppColors.mutedOf(context);

    final notifState = ref.watch(plannerReminderCoordinatorProvider);
    final repoAsync = ref.watch(konkoorRepositoryProvider);
    final settingsAsync = ref.watch(notificationSettingsProvider);
    final badge = _statusBadgeInfo(context, notifState, accent, english);

    final showPermissionAction =
        PlatformServices.supportsBackgroundAlarms &&
        (notifState.status == PlannerNotificationStatus.permissionDenied ||
            notifState.status == PlannerNotificationStatus.syncedInexact ||
            notifState.status == PlannerNotificationStatus.error);

    return Column(
      key: const Key('planner-notifications-card'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.textScrimOf(context),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.notifications_active_rounded,
                  color: accent,
                  size: 18,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    english
                        ? 'Smart reminders & rest alerts'
                        : 'یادآورهای هوشمند و استراحت',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: scene.solidSurface(dark).withValues(alpha: dark ? .91 : .94),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: accent.withValues(alpha: dark ? .28 : .22),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Status badges + permission action (Wrap keeps 320px @ 1.5x safe)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    key: const Key('notif-status-badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badge.color.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: badge.color.withValues(alpha: .32),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(badge.icon, size: 14, color: badge.color),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            badge.label,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: badge.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (notifState.scheduledCount > 0)
                    MiniCapsuleBadge(
                      label: english
                          ? '${notifState.scheduledCount} active'
                          : '${faDigits(notifState.scheduledCount)} یادآور فعال',
                      color: accent,
                    ),
                ],
              ),
              if (notifState.status == PlannerNotificationStatus.syncedInexact)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    english
                        ? 'Exact alarm permission is off. Reminders still arrive using battery-friendly approximate timing.'
                        : 'مجوز آلارم دقیق خاموش است؛ یادآورها با زمان‌بندی تقریبی پس‌زمینه ارسال می‌شوند.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: muted,
                      height: 1.5,
                    ),
                  ),
                ),
              if (showPermissionAction)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.tonalIcon(
                      key: const Key('notif-permission-btn'),
                      onPressed: _requestingPermission
                          ? null
                          : _requestPermissions,
                      icon: _requestingPermission
                          ? const SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.security_rounded, size: 17),
                      label: Text(
                        notifState.status ==
                                PlannerNotificationStatus.syncedInexact
                            ? (english
                                  ? 'Enable exact alarms'
                                  : 'فعال‌سازی آلارم دقیق')
                            : (english
                                  ? 'Enable notifications'
                                  : 'فعال‌سازی مجوز اعلان'),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              repoAsync.when(
                loading: () => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          english
                              ? 'Loading reminder preferences...'
                              : 'در حال بارگذاری تنظیمات یادآور...',
                          style: TextStyle(fontSize: 12.5, color: muted),
                        ),
                      ),
                    ],
                  ),
                ),
                error: (_, _) => _buildStorageUnavailable(muted, english),
                data: (repo) {
                  final settings =
                      settingsAsync.asData?.value ??
                      repo.getNotificationSettings();
                  return _buildControls(
                    context,
                    repo: repo,
                    settings: settings,
                    accent: accent,
                    muted: muted,
                    english: english,
                  );
                },
              ),
            ],
          ),
          ),
        ),
      ],
    );
  }

  Widget _buildStorageUnavailable(Color muted, bool english) {
    return Padding(
      key: const Key('notif-storage-unavailable'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              english
                  ? 'Reminder storage is not available right now. Your preferences will appear once local storage is ready.'
                  : 'ذخیره‌سازی محلی یادآورها هنوز آماده نیست. پس از آماده‌شدن حافظه برنامه، کلیدها اینجا نمایش داده می‌شوند.',
              style: TextStyle(fontSize: 12, color: muted, height: 1.55),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls(
    BuildContext context, {
    required KonkoorPlannerRepository repo,
    required NotificationSettings settings,
    required Color accent,
    required Color muted,
    required bool english,
  }) {
    final currentLead = settings.reminderMinutesBefore;
    final leadOptions = <int>{..._leadPresets, currentLead}.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 16),
        SwitchListTile(
          key: const Key('notif-toggle-studyBlockReminders'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: settings.studyBlockRemindersEnabled,
          onChanged: (v) =>
              _toggleFlag(repo, NotificationToggle.studyBlockReminders, v),
          title: Text(
            english ? 'Study block reminders' : 'یادآور شروع بازه‌های مطالعاتی',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          subtitle: Text(
            english
                ? 'Alerts from your weekly Konkoor schedule'
                : 'هشدار دقیق بر اساس جدول برنامه هفتگی',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
        ),
        SwitchListTile(
          key: const Key('notif-toggle-breakReminders'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: settings.breakRemindersEnabled,
          onChanged: (v) =>
              _toggleFlag(repo, NotificationToggle.breakReminders, v),
          title: Text(
            english ? 'Break & rest reminders' : 'یادآور زمان‌های استراحت',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          subtitle: Text(
            english
                ? 'Schedule rest blocks, post-study breaks, and Pomodoro break alerts'
                : 'بازه‌های استراحت جدول، استراحت بعد از مطالعه و فاز استراحت تایمر',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          english ? 'Notify before block start' : 'زمان ارسال یادآور قبل از شروع',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final minutes in leadOptions)
              ChoiceChip(
                key: Key('notif-lead-$minutes'),
                selected: currentLead == minutes,
                onSelected: (_) => _saveSettings(
                  repo,
                  settings.copyWith(reminderMinutesBefore: minutes),
                ),
                label: Text(
                  minutes == 0
                      ? (english ? 'At start' : 'دقیقاً زمان شروع')
                      : (english
                            ? '$minutes min'
                            : '${faDigits(minutes)} دقیقه'),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
        const Divider(height: 22),
        if (!settings.breakRemindersEnabled)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              english
                  ? 'Break reminders are off; these durations apply when turned back on.'
                  : 'یادآور استراحت خاموش است؛ این زمان‌ها پس از روشن‌کردن کلید اعمال می‌شوند.',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ),
        AnimatedOpacity(
          opacity: settings.breakRemindersEnabled ? 1.0 : 0.52,
          duration: const Duration(milliseconds: 180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DurationStepperRow(
                label: english ? 'Short break' : 'استراحت کوتاه',
                valueLabel: english
                    ? '${settings.shortBreakMinutes} min'
                    : '${faDigits(settings.shortBreakMinutes)} دقیقه',
                decKey: const Key('notif-short-break-dec'),
                incKey: const Key('notif-short-break-inc'),
                onDecrement: settings.shortBreakMinutes > 1
                    ? () => _saveSettings(
                        repo,
                        settings.copyWith(
                          shortBreakMinutes: (settings.shortBreakMinutes - 1)
                              .clamp(1, 120),
                        ),
                      )
                    : null,
                onIncrement: settings.shortBreakMinutes < 120
                    ? () => _saveSettings(
                        repo,
                        settings.copyWith(
                          shortBreakMinutes: (settings.shortBreakMinutes + 1)
                              .clamp(1, 120),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 6),
              _DurationStepperRow(
                label: english ? 'Long break' : 'استراحت طولانی',
                valueLabel: english
                    ? '${settings.longBreakMinutes} min'
                    : '${faDigits(settings.longBreakMinutes)} دقیقه',
                decKey: const Key('notif-long-break-dec'),
                incKey: const Key('notif-long-break-inc'),
                onDecrement: settings.longBreakMinutes > 5
                    ? () => _saveSettings(
                        repo,
                        settings.copyWith(
                          longBreakMinutes: (settings.longBreakMinutes - 5)
                              .clamp(1, 240),
                        ),
                      )
                    : null,
                onIncrement: settings.longBreakMinutes < 240
                    ? () => _saveSettings(
                        repo,
                        settings.copyWith(
                          longBreakMinutes: (settings.longBreakMinutes + 5)
                              .clamp(1, 240),
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: 6),
              _DurationStepperRow(
                label: english
                    ? 'Blocks before long break'
                    : 'فاصله تا استراحت طولانی',
                valueLabel: english
                    ? '${settings.sessionsBeforeLongBreak} blocks'
                    : '${_num(settings.sessionsBeforeLongBreak, english: english)} بازه',
                decKey: const Key('notif-sessions-long-dec'),
                incKey: const Key('notif-sessions-long-inc'),
                onDecrement: settings.sessionsBeforeLongBreak > 1
                    ? () => _saveSettings(
                        repo,
                        settings.copyWith(
                          sessionsBeforeLongBreak:
                              (settings.sessionsBeforeLongBreak - 1).clamp(
                                1,
                                20,
                              ),
                        ),
                      )
                    : null,
                onIncrement: settings.sessionsBeforeLongBreak < 20
                    ? () => _saveSettings(
                        repo,
                        settings.copyWith(
                          sessionsBeforeLongBreak:
                              (settings.sessionsBeforeLongBreak + 1).clamp(
                                1,
                                20,
                              ),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
        const Divider(height: 22),
        SwitchListTile(
          key: const Key('notif-toggle-dailySummary'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: settings.dailySummaryEnabled,
          onChanged: (v) =>
              _toggleFlag(repo, NotificationToggle.dailySummary, v),
          title: Text(
            english ? 'Daily summary' : 'خلاصه روزانه برنامه',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          subtitle: Text(
            english
                ? 'Overview of completed and upcoming study blocks'
                : 'گزارش کوتاه از بازه‌های انجام‌شده و برنامه فردا',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
        ),
        if (settings.dailySummaryEnabled)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('notif-summary-time-btn'),
                onPressed: () => _pickSummaryTime(repo, settings),
                icon: Icon(Icons.access_time_rounded, size: 17, color: accent),
                label: Text(
                  english
                      ? 'Time: ${_formatMinutesClock(settings.dailySummaryHour * 60 + settings.dailySummaryMinute, english: true)}'
                      : 'ساعت ارسال: ${_formatMinutesClock(settings.dailySummaryHour * 60 + settings.dailySummaryMinute, english: false)}',
                ),
              ),
            ),
          ),
        SwitchListTile(
          key: const Key('notif-toggle-sound'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: settings.soundEnabled,
          onChanged: (v) => _toggleFlag(repo, NotificationToggle.sound, v),
          title: Text(
            english ? 'Notification sound' : 'صدای اعلان',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
        ),
        SwitchListTile(
          key: const Key('notif-toggle-vibration'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: settings.vibrationEnabled,
          onChanged: (v) => _toggleFlag(repo, NotificationToggle.vibration, v),
          title: Text(
            english ? 'Vibration' : 'لرزش اعلان',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
        ),
        SwitchListTile(
          key: const Key('notif-toggle-dndFocusMode'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: settings.dndFocusModeEnabled,
          onChanged: (v) =>
              _toggleFlag(repo, NotificationToggle.dndFocusMode, v),
          title: Text(
            english
                ? 'Auto DND during study sessions'
                : 'عدم مزاحمت خودکار حین جلسه مطالعه',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          subtitle: Text(
            english
                ? 'Temporarily enables system Do Not Disturb only while a study timer is active and restores your previous setting when paused, finished, or closed.'
                : 'فقط هنگام فعال‌بودن تایمر مطالعه/تمرکز فعال می‌شود و با توقف، پایان یا بستن برنامه به حالت قبلی بازمی‌گردد.',
            style: TextStyle(fontSize: 11.5, color: muted, height: 1.45),
          ),
        ),
        if (settings.dndFocusModeEnabled &&
            PlatformServices.supportsBackgroundAlarms)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('notif-dnd-permission-btn'),
                onPressed: PlatformServices.requestFocusPermission,
                icon: const Icon(Icons.do_not_disturb_on_outlined, size: 17),
                label: Text(
                  english
                      ? 'Grant DND policy access'
                      : 'بررسی مجوز عدم مزاحمت سیستم',
                ),
              ),
            ),
          ),
        SwitchListTile(
          key: const Key('notif-toggle-quietHours'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: settings.quietHoursEnabled,
          onChanged: (v) => _toggleFlag(repo, NotificationToggle.quietHours, v),
          title: Text(
            english ? 'Quiet hours' : 'ساعات سکوت',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
          ),
          subtitle: Text(
            english
                ? 'Reminders inside this window are skipped automatically.'
                : 'یادآورهایی که داخل این بازه باشند ارسال نمی‌شوند.',
            style: TextStyle(fontSize: 11.5, color: muted),
          ),
        ),
        if (settings.quietHoursEnabled) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: const Key('notif-quiet-start-btn'),
                onPressed: () =>
                    _pickQuietBoundary(repo, settings, isStart: true),
                icon: const Icon(Icons.bedtime_outlined, size: 16),
                label: Text(
                  english
                      ? 'From ${_formatMinutesClock(settings.quietStartMinutes, english: true)}'
                      : 'از ${_formatMinutesClock(settings.quietStartMinutes, english: false)}',
                ),
              ),
              OutlinedButton.icon(
                key: const Key('notif-quiet-end-btn'),
                onPressed: () =>
                    _pickQuietBoundary(repo, settings, isStart: false),
                icon: const Icon(Icons.wb_sunny_outlined, size: 16),
                label: Text(
                  english
                      ? 'To ${_formatMinutesClock(settings.quietEndMinutes, english: true)}'
                      : 'تا ${_formatMinutesClock(settings.quietEndMinutes, english: false)}',
                ),
              ),
            ],
          ),
          if (settings.quietStartMinutes.clamp(0, 1439) ==
              settings.quietEndMinutes.clamp(0, 1440))
            Padding(
              key: const Key('notif-quiet-equal-warning'),
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                english
                    ? 'Start and end times are equal, so no reminders will be skipped.'
                    : 'زمان شروع و پایان برابر است؛ هیچ یادآوری حذف نمی‌شود.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: AppColors.amberOf(context),
                  height: 1.45,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _DurationStepperRow extends StatelessWidget {
  const _DurationStepperRow({
    required this.label,
    required this.valueLabel,
    required this.decKey,
    required this.incKey,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final String valueLabel;
  final Key decKey;
  final Key incKey;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: decKey,
              onPressed: onDecrement,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.remove_circle_outline_rounded, size: 20),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 56),
              child: Text(
                valueLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              key: incKey,
              onPressed: onIncrement,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 34, height: 34),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
            ),
          ],
        ),
      ],
    );
  }
}
