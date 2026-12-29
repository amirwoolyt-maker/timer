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

class _CompassSuggestion {
  const _CompassSuggestion({
    required this.subject,
    required this.subtopicTitle,
    required this.recommendedMinutes,
    required this.weekMinutes,
    required this.reasonFa,
    required this.reasonEn,
  });

  final CurriculumSubject subject;
  final String subtopicTitle;
  final int recommendedMinutes;
  final int weekMinutes;
  final String reasonFa;
  final String reasonEn;
}

/// 100% on-device original Rahyar "قطب‌نمای مطالعه" (Study Compass):
/// - Recommends the best subject & session length right now based on
///   least-studied subjects this week, unchecked textbook chapters, and
///   remaining goal time until midnight.
/// - Lets the student start immediately, cycle suggestions, inspect the
///   reason, snooze briefly, or rate the recommendation.
/// - Shows today's main priority and a compact 6-hour look-ahead strip.
class DailyCoachCard extends ConsumerStatefulWidget {
  const DailyCoachCard({
    required this.sessions,
    required this.prefs,
    required this.english,
    this.tasks = const [],
    super.key,
  });

  final List<StudySession> sessions;
  final List<AppPreference> prefs;
  final List<Task> tasks;
  final bool english;

  @override
  ConsumerState<DailyCoachCard> createState() => _DailyCoachCardState();
}

class _DailyCoachCardState extends ConsumerState<DailyCoachCard> {
  int _suggestionOffset = 0;
  bool _expanded = false;

  String _fmtMinutes(int mins, bool english) {
    final h = mins ~/ 60;
    final m = mins % 60;
    if (english) {
      if (h == 0) return '$m min';
      if (m == 0) return '$h hr';
      return '$h hr $m min';
    }
    if (h == 0) return '${faDigits(m)} دقیقه';
    if (m == 0) return '${faDigits(h)} ساعت';
    return '${faDigits(h)} ساعت و ${faDigits(m)} دقیقه';
  }

  List<_CompassSuggestion> _buildSuggestions({
    required String grade,
    required StudyTrack track,
    required Set<String> completedKeys,
    required CompassFeedbackState feedback,
    required RealityCheckResult check,
  }) {
    final now = DateTime.now();
    final weekStart = DateTime(now.year, now.month, now.day)
        .subtract(const Duration(days: 6));

    final weekMinutesBySubject = <String, int>{};
    for (final s in widget.sessions) {
      if (s.startedAt.isBefore(weekStart)) continue;
      final name = s.subject.trim();
      if (name.isEmpty) continue;
      weekMinutesBySubject[name] =
          (weekMinutesBySubject[name] ?? 0) + s.durationMinutes;
    }

    final candidates = curriculumSubjectsFor(grade: grade, track: track);
    final items = <_CompassSuggestion>[];

    final baseMinutes = check.isGoalMet
        ? 30
        : (check.remainingGoalMinutes ~/ 2).clamp(25, 50);

    for (final subject in candidates) {
      final weekMins = weekMinutesBySubject[subject.title] ?? 0;
      String? nextTitle;
      for (final ch in syllabusChaptersFor(subject)) {
        for (final st in ch.subtopics) {
          final k = syllabusSubtopicKey(subject.id, ch.id, st.id);
          if (!completedKeys.contains(k)) {
            nextTitle = st.title;
            break;
          }
        }
        if (nextTitle != null) break;
      }

      final reasonFa = weekMins == 0
          ? 'این هفته هنوز برای ${subject.title} زمانی ثبت نشده'
              '${nextTitle != null ? ' و مبحث «$nextTitle» منتظر شروع است.' : '.'}'
          : 'در ۷ روز گذشته فقط ${_fmtMinutes(weekMins, false)} ${subject.title} خوانده‌ای'
              '${nextTitle != null ? '؛ نوبت «$nextTitle» است.' : '.'}';
      final reasonEn = weekMins == 0
          ? 'No study time logged for ${subject.titleEn} this week'
              '${nextTitle != null ? ' and "$nextTitle" is next.' : '.'}'
          : 'Only ${_fmtMinutes(weekMins, true)} logged for ${subject.titleEn} in 7 days'
              '${nextTitle != null ? '; next is "$nextTitle".' : '.'}';

      items.add(
        _CompassSuggestion(
          subject: subject,
          subtopicTitle: nextTitle ?? '',
          recommendedMinutes: baseMinutes,
          weekMinutes: weekMins,
          reasonFa: reasonFa,
          reasonEn: reasonEn,
        ),
      );
    }

    items.sort((a, b) {
      final aDisliked = feedback.dislikedSubjectIds.contains(a.subject.id) ? 1 : 0;
      final bDisliked = feedback.dislikedSubjectIds.contains(b.subject.id) ? 1 : 0;
      if (aDisliked != bDisliked) return aDisliked.compareTo(bDisliked);

      final aLiked = feedback.likedSubjectIds.contains(a.subject.id) ? -1 : 0;
      final bLiked = feedback.likedSubjectIds.contains(b.subject.id) ? -1 : 0;
      if (aLiked != bLiked) return aLiked.compareTo(bLiked);

      final aUnfinished = a.subtopicTitle.isNotEmpty ? 0 : 1;
      final bUnfinished = b.subtopicTitle.isNotEmpty ? 0 : 1;
      if (aUnfinished != bUnfinished) return aUnfinished.compareTo(bUnfinished);

      final weekCmp = a.weekMinutes.compareTo(b.weekMinutes);
      if (weekCmp != 0) return weekCmp;
      return a.subject.order.compareTo(b.subject.order);
    });

    return items;
  }

  Future<void> _editMainGoal(DailyMit? current) async {
    final english = widget.english;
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
              english ? 'Main priority today' : 'مهم‌ترین هدف امروز',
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

  Future<void> _editDailyGoal(StudyGoalPrefs current) async {
    final e = widget.english;
    final db = ref.read(databaseProvider);
    final selectedHours = await showDialog<int>(
      context: context,
      builder: (dCtx) {
        final scheme = Theme.of(dCtx).colorScheme;
        final solid =
            Theme.of(dCtx).bottomSheetTheme.backgroundColor ?? scheme.surface;
        final currentHours = (current.dailyMinutes / 60).round().clamp(1, 10);
        return AlertDialog(
          backgroundColor: solid,
          title: Text(e ? 'Daily study goal' : 'هدف مطالعه روزانه'),
          content: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in [1, 2, 3, 4, 5, 6, 8, 10])
                ChoiceChip(
                  label: Text(e ? '${h}h' : '${faDigits(h)} ساعت'),
                  selected: h == currentHours,
                  onSelected: (_) => Navigator.pop(dCtx, h),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: Text(e ? 'Close' : 'بستن'),
            ),
          ],
        );
      },
    );
    if (selectedHours != null) {
      await saveStudyGoal(
        db,
        StudyGoalPrefs(dailyMinutes: selectedHours * 60),
      );
    }
  }

  Future<void> _showReasonDialog(
    _CompassSuggestion suggestion,
    RealityCheckResult check,
  ) async {
    final e = widget.english;
    await showDialog<void>(
      context: context,
      builder: (dCtx) {
        final scheme = Theme.of(dCtx).colorScheme;
        final solid =
            Theme.of(dCtx).bottomSheetTheme.backgroundColor ?? scheme.surface;
        return AlertDialog(
          backgroundColor: solid,
          title: Text(e ? 'Why this suggestion?' : 'دلیل این انتخاب'),
          content: Text(
            e
                ? '${suggestion.reasonEn}\n\nSuggested block: ${_fmtMinutes(suggestion.recommendedMinutes, true)}.'
                    '${check.isUnrealistic ? '\nNote: Remaining goal (${_fmtMinutes(check.remainingGoalMinutes, true)}) exceeds time left until midnight.' : ''}'
                : '${suggestion.reasonFa}\n\nمدت پیشنهادی: ${_fmtMinutes(suggestion.recommendedMinutes, false)}.'
                    '${check.isUnrealistic ? '\nنکته: زمان باقی‌مانده از هدف امروز (${_fmtMinutes(check.remainingGoalMinutes, false)}) بیشتر از فرصت تا نیمه‌شب است؛ با یک بازه کوتاه شروع کن.' : ''}',
            style: const TextStyle(height: 1.55),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dCtx),
              child: Text(e ? 'Got it' : 'متوجه شدم'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _recordFeedback({
    required CompassFeedbackState current,
    required String subjectId,
    required bool liked,
  }) async {
    final db = ref.read(databaseProvider);
    final likes = {...current.likedSubjectIds};
    final dislikes = {...current.dislikedSubjectIds};
    if (liked) {
      if (likes.contains(subjectId)) {
        likes.remove(subjectId);
      } else {
        likes.add(subjectId);
        dislikes.remove(subjectId);
      }
    } else {
      if (dislikes.contains(subjectId)) {
        dislikes.remove(subjectId);
      } else {
        dislikes.add(subjectId);
        likes.remove(subjectId);
      }
      if (mounted) {
        setState(() => _suggestionOffset++);
      }
    }
    await saveCompassState(
      db,
      CompassFeedbackState(
        snoozedUntilMs: current.snoozedUntilMs,
        likedSubjectIds: likes.toList(),
        dislikedSubjectIds: dislikes.toList(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.english;
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    final sixHoursLater = now.add(const Duration(hours: 6));

    final studiedToday = widget.sessions
        .where((s) => !s.startedAt.isBefore(todayStart))
        .fold<int>(0, (sum, s) => sum + s.durationMinutes);
    final mit = loadDailyMit(widget.prefs, now);
    final goal = loadStudyGoal(widget.prefs);
    final feedback = loadCompassState(widget.prefs);
    final check = computeRealityCheck(
      goalMinutes: goal.dailyMinutes,
      studiedTodayMinutes: studiedToday,
      now: now,
    );

    final progressMap = loadSyllabusProgress(widget.prefs);
    final completedKeys = {
      for (final entry in progressMap.entries)
        if (entry.value.completed) entry.key,
    };
    final rawGrade = widget.prefs
            .where((p) => p.key == 'profile.grade')
            .firstOrNull
            ?.value
            .trim() ??
        '';
    final rawTrack = widget.prefs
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

    final suggestions = _buildSuggestions(
      grade: grade,
      track: track,
      completedKeys: completedKeys,
      feedback: feedback,
      check: check,
    );
    final active = suggestions.isEmpty
        ? null
        : suggestions[_suggestionOffset % suggestions.length];

    // Upcoming 6-hour task look-ahead
    final todayTasks = widget.tasks
        .where(
          (t) =>
              t.dueAt != null &&
              !t.dueAt!.isBefore(todayStart) &&
              t.dueAt!.isBefore(tomorrowStart),
        )
        .toList();
    final todayDone = todayTasks.where((t) => t.completed).length;
    final nextSixHoursCount = widget.tasks
        .where(
          (t) =>
              !t.completed &&
              t.dueAt != null &&
              !t.dueAt!.isBefore(now) &&
              !t.dueAt!.isAfter(sixHoursLater),
        )
        .length;

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = AppColors.mutedOf(context);
    final warnColor = AppColors.amberOf(context);
    final okColor = scheme.primary;
    final db = ref.read(databaseProvider);
    final snoozed = feedback.isSnoozed(now);

    return Container(
      key: const Key('daily-coach-card'),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
          scheme.primary.withValues(alpha: .1),
          theme.bottomSheetTheme.backgroundColor ?? scheme.surface,
        ).withValues(alpha: .92),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.primary.withValues(alpha: .28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.explore_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 5),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _expanded = !_expanded),
                  child: Text(
                    e ? 'Study Compass' : 'قطب‌نمای مطالعه',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ),
              InkWell(
                key: const Key('coach-open-syllabus'),
                onTap: () => openFeaturePage(context, ref, 'syllabus'),
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    e ? 'Chapters' : 'مسیر فصل‌ها',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                key: const Key('coach-expand-toggle'),
                onTap: () => setState(() => _expanded = !_expanded),
                borderRadius: BorderRadius.circular(99),
                child: Icon(
                  _expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: muted,
                ),
              ),
            ],
          ),

          if (snoozed) ...[
            const SizedBox(height: 4),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const Key('compass-unsnooze'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () => saveCompassState(
                  db,
                  CompassFeedbackState(
                    snoozedUntilMs: 0,
                    likedSubjectIds: feedback.likedSubjectIds,
                    dislikedSubjectIds: feedback.dislikedSubjectIds,
                  ),
                ),
                icon: const Icon(Icons.visibility_rounded, size: 14),
                label: Text(
                  e ? 'Show suggestion again' : 'نمایش دوباره پیشنهاد مطالعه',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          ] else if (active != null) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const Key('compass-start-btn'),
                  onPressed: () async {
                    await ref.read(studyTimerProvider.notifier).configure(
                      mode: 'pomodoro',
                      workMinutes: active.recommendedMinutes,
                      subject: active.subject.title,
                    );
                    if (context.mounted) {
                      openFeaturePage(context, ref, 'studyTimer');
                    }
                  },
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: Text(
                    e
                        ? '${active.subject.titleEn} · ${_fmtMinutes(active.recommendedMinutes, true)}'
                        : 'شروع · ${active.subject.title} (${faDigits(active.recommendedMinutes)} د)',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('compass-cycle-btn'),
                  onTap: () => setState(() => _suggestionOffset++),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 3,
                    ),
                    child: Text(
                      e ? 'Another' : 'پیشنهاد دیگر',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('compass-reason-btn'),
                  onTap: () => _showReasonDialog(active, check),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    child: Text(
                      e ? 'Why?' : 'دلیل',
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                  ),
                ),
                InkWell(
                  key: const Key('compass-snooze-btn'),
                  onTap: () => saveCompassState(
                    db,
                    CompassFeedbackState(
                      snoozedUntilMs: now
                          .add(const Duration(hours: 2))
                          .millisecondsSinceEpoch,
                      likedSubjectIds: feedback.likedSubjectIds,
                      dislikedSubjectIds: feedback.dislikedSubjectIds,
                    ),
                  ),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 3,
                    ),
                    child: Text(
                      e ? 'Later' : 'فعلاً نه',
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (_expanded || check.isUnrealistic) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(
                  check.isGoalMet
                      ? Icons.verified_rounded
                      : check.isUnrealistic
                      ? Icons.warning_amber_rounded
                      : Icons.schedule_rounded,
                  size: 14,
                  color: check.isGoalMet
                      ? okColor
                      : check.isUnrealistic
                      ? warnColor
                      : muted,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    check.isGoalMet
                        ? (e
                              ? 'Goal reached (${_fmtMinutes(studiedToday, true)}).'
                              : 'هدف امروز کامل شد (${_fmtMinutes(studiedToday, false)}).')
                        : check.isUnrealistic
                        ? (e
                              ? '${_fmtMinutes(check.remainingGoalMinutes, true)} left, ${_fmtMinutes(check.minutesUntilMidnight, true)} till midnight.'
                              : 'هدف امروز: ${_fmtMinutes(check.remainingGoalMinutes, false)} باقی‌مانده · فرصت تا شب: ${_fmtMinutes(check.minutesUntilMidnight, false)}.')
                        : (e
                              ? 'Left: ${_fmtMinutes(check.remainingGoalMinutes, true)} (free: ${_fmtMinutes(check.minutesUntilMidnight, true)})'
                              : 'باقی‌مانده هدف: ${_fmtMinutes(check.remainingGoalMinutes, false)} · وقت آزاد: ${_fmtMinutes(check.minutesUntilMidnight, false)}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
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
                InkWell(
                  key: const Key('compass-edit-goal'),
                  onTap: () => _editDailyGoal(goal),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      e ? 'Goal' : 'هدف',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],

          if (_expanded) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: () => _editMainGoal(mit),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: theme.dividerColor),
                ),
                child: Row(
                  children: [
                    if (mit != null)
                      SizedBox(
                        width: 22,
                        height: 22,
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
                      Icon(Icons.flag_outlined, size: 15, color: scheme.primary),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        mit?.title ??
                            (e
                                ? 'Tap to pin today\'s main priority'
                                : 'برای ثبت «مهم‌ترین هدف امروز» لمس کن'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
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
                    Icon(Icons.edit_outlined, size: 14, color: muted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.upcoming_rounded, size: 13, color: muted),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    e
                        ? 'Next 6h: $nextSixHoursCount due · Today: $todayDone/${todayTasks.length} done'
                        : '۶ ساعت آینده: ${faDigits(nextSixHoursCount)} کار · امروز: ${faDigits(todayDone)}/${faDigits(todayTasks.length)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, color: muted),
                  ),
                ),
                if (active != null) ...[
                  IconButton(
                    key: const Key('compass-like-btn'),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(3),
                    iconSize: 15,
                    color: feedback.likedSubjectIds.contains(active.subject.id)
                        ? scheme.primary
                        : muted,
                    onPressed: () => _recordFeedback(
                      current: feedback,
                      subjectId: active.subject.id,
                      liked: true,
                    ),
                    icon: Icon(
                      feedback.likedSubjectIds.contains(active.subject.id)
                          ? Icons.thumb_up_rounded
                          : Icons.thumb_up_outlined,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    key: const Key('compass-dislike-btn'),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(),
                    padding: const EdgeInsets.all(3),
                    iconSize: 15,
                    color: feedback.dislikedSubjectIds
                            .contains(active.subject.id)
                        ? warnColor
                        : muted,
                    onPressed: () => _recordFeedback(
                      current: feedback,
                      subjectId: active.subject.id,
                      liked: false,
                    ),
                    icon: Icon(
                      feedback.dislikedSubjectIds.contains(active.subject.id)
                          ? Icons.thumb_down_rounded
                          : Icons.thumb_down_outlined,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
