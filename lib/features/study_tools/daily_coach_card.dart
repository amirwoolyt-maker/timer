// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/gamification/xp_pet_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/catalog/iran_curriculum.dart';
import '../../data/catalog/iran_syllabus.dart';
import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../feature_pages.dart';
import 'study_tools_store.dart';

class _MitDialogControllers extends StatefulWidget {
  const _MitDialogControllers({required this.controller, required this.child});
  final TextEditingController controller;
  final Widget child;

  @override
  State<_MitDialogControllers> createState() => _MitDialogControllersState();
}

class _MitDialogControllersState extends State<_MitDialogControllers> {
  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 100% on-device "Local Rahyar Coach" card:
/// 1) Today's MIT (One Big Thing), auto-reset daily.
/// 2) Reality Check comparing daily goal against remaining time until midnight.
/// 3) Next uncompleted textbook sub-topic suggestion with 1-tap shortcut.
class DailyCoachCard extends ConsumerWidget {
  const DailyCoachCard({
    required this.sessions,
    required this.prefs,
    required this.english,
    super.key,
  });

  final List<StudySession> sessions;
  final List<AppPreference> prefs;
  final bool english;

  Future<void> _editMit(
    BuildContext context,
    WidgetRef ref,
    DailyMit? current,
  ) async {
    final ctrl = TextEditingController(text: current?.title ?? '');
    final db = ref.read(databaseProvider);
    final res = await showDialog<String>(
      context: context,
      builder: (dCtx) {
        final scheme = Theme.of(dCtx).colorScheme;
        final solid =
            Theme.of(dCtx).bottomSheetTheme.backgroundColor ?? scheme.surface;
        return _MitDialogControllers(
          controller: ctrl,
          child: AlertDialog(
            backgroundColor: solid,
            title: Text(
              english ? 'Today\'s One Big Thing' : 'یک کار مهم امروز (MIT)',
            ),
            content: TextField(
              key: const Key('coach-mit-input'),
              controller: ctrl,
              maxLength: 80,
              decoration: InputDecoration(
                hintText: english
                    ? 'e.g. Finish Biology Ch.2 tests'
                    : 'مثلاً: اتمام تست‌های فصل ۲ زیست',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dCtx),
                child: Text(english ? 'Cancel' : 'لغو'),
              ),
              FilledButton(
                key: const Key('coach-mit-save'),
                onPressed: () => Navigator.pop(dCtx, ctrl.text.trim()),
                child: Text(english ? 'Save' : 'ذخیره'),
              ),
            ],
          ),
        );
      },
    );
    if (res == null) return;
    if (res.isEmpty) {
      await saveDailyMit(db, null);
    } else {
      await saveDailyMit(
        db,
        DailyMit(
          title: res,
          dateKey: isoDateKey(DateTime.now()),
          completed: false,
        ),
      );
    }
  }

  String _fmtMinutes(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    if (english) {
      if (h == 0) return '${m}m';
      if (m == 0) return '${h}h';
      return '${h}h ${m}m';
    }
    if (h == 0) return '${faDigits(m)} دقیقه';
    if (m == 0) return '${faDigits(h)} ساعت';
    return '${faDigits(h)} ساعت و ${faDigits(m)} دقیقه';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final studiedToday = sessions
        .where((s) => !s.startedAt.isBefore(todayStart))
        .fold<int>(0, (sum, s) => sum + s.durationMinutes);
    final mit = loadDailyMit(prefs, now);
    final goal = loadStudyGoal(prefs);
    final check = computeRealityCheck(
      goalMinutes: goal.dailyMinutes,
      studiedTodayMinutes: studiedToday,
      now: now,
    );

    final progressMap = loadSyllabusProgress(prefs);
    final completedKeys = {
      for (final e in progressMap.entries)
        if (e.value.completed) e.key,
    };
    final rawGrade = prefs
            .where((p) => p.key == 'profile.grade')
            .firstOrNull
            ?.value
            .trim() ??
        '';
    final rawTrack = prefs
            .where((p) => p.key == 'profile.subject')
            .firstOrNull
            ?.value
            .trim() ??
        '';
    final grade = {'elementary', '7', '8', '9', '10', '11', '12'}.contains(rawGrade)
        ? rawGrade
        : '10';
    final track = rawTrack.isNotEmpty
        ? inferTrackFromText(rawTrack)
        : StudyTrack.tajrobi;
    final suggestion = nextUncompletedSubtopic(
      grade: grade,
      track: track,
      completedKeys: completedKeys,
    );

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = AppColors.mutedOf(context);
    final warnColor = AppColors.amberOf(context);
    final okColor = scheme.primary;
    final db = ref.read(databaseProvider);

    return Container(
      key: const Key('daily-coach-card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          scheme.primary.withValues(alpha: .08),
          theme.bottomSheetTheme.backgroundColor ?? scheme.surface,
        ).withValues(alpha: .9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary.withValues(alpha: .26)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 17, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  english ? 'Rahyar Local Coach' : 'مربی محلی راهیار',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              InkWell(
                key: const Key('coach-open-syllabus'),
                onTap: () => openFeaturePage(context, ref, 'syllabus'),
                borderRadius: BorderRadius.circular(99),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Text(
                    english ? 'Syllabus' : 'فصل‌ها',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // MIT Row
          InkWell(
            onTap: () => _editMit(context, ref, mit),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: .65),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.dividerColor),
              ),
              child: Row(
                children: [
                  if (mit != null)
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Checkbox(
                        value: mit.completed,
                        onChanged: (v) => saveDailyMit(
                          db,
                          DailyMit(
                            title: mit.title,
                            dateKey: mit.dateKey,
                            completed: v == true,
                          ),
                        ),
                      ),
                    )
                  else
                    Icon(Icons.flag_outlined, size: 17, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      mit?.title ??
                          (english
                              ? 'Tap to set today\'s one big task (MIT)'
                              : 'برای ثبت «یک کار مهم امروز» لمس کن'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.2,
                        fontWeight: mit == null
                            ? FontWeight.w500
                            : FontWeight.w700,
                        color: mit == null ? muted : scheme.onSurface,
                        decoration: mit?.completed == true
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  Icon(Icons.edit_outlined, size: 15, color: muted),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          // Reality check line
          Row(
            children: [
              Icon(
                check.isGoalMet
                    ? Icons.verified_rounded
                    : check.isUnrealistic
                    ? Icons.warning_amber_rounded
                    : Icons.schedule_rounded,
                size: 15,
                color: check.isGoalMet
                    ? okColor
                    : check.isUnrealistic
                    ? warnColor
                    : muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  check.isGoalMet
                      ? (english
                            ? 'Daily goal reached! (${_fmtMinutes(studiedToday)})'
                            : 'هدف امروز تکمیل شد! (${_fmtMinutes(studiedToday)})')
                      : check.isUnrealistic
                      ? (english
                            ? 'Reality check: ${_fmtMinutes(check.remainingGoalMinutes)} left, only ${_fmtMinutes(check.minutesUntilMidnight)} till midnight.'
                            : 'هشدار زمان: ${_fmtMinutes(check.remainingGoalMinutes)} باقی‌مانده اما تا نیمه‌شب ${_fmtMinutes(check.minutesUntilMidnight)} فرصت داری.')
                      : (english
                            ? 'Goal left: ${_fmtMinutes(check.remainingGoalMinutes)} of ${_fmtMinutes(check.goalMinutes)}'
                            : 'باقی‌مانده هدف امروز: ${_fmtMinutes(check.remainingGoalMinutes)} از ${_fmtMinutes(check.goalMinutes)}'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: check.isUnrealistic
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: check.isGoalMet
                        ? okColor
                        : check.isUnrealistic
                        ? warnColor
                        : muted,
                  ),
                ),
              ),
            ],
          ),
          if (suggestion != null) ...[
            const SizedBox(height: 6),
            Text(
              english
                  ? 'Next: ${suggestion.subject.titleEn} · ${suggestion.subtopic.title}'
                  : 'پیشنهاد بعدی: ${suggestion.subject.title} · ${suggestion.subtopic.title}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: scheme.primary),
            ),
          ],
        ],
      ),
    );
  }
}
