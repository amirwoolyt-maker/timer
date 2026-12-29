import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shamsi_date/shamsi_date.dart';

import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/animated_capsule.dart';
import '../../data/catalog/iran_curriculum.dart';
import '../../data/local/app_database.dart';
import '../../data/online/leaderboard_repository.dart';
import '../../data/online/online_backend.dart';
import '../../data/repositories/providers.dart';
import '../study_tools/report_card_sheet.dart';
import '../study_tools/study_log_sheets.dart';
import '../study_tools/study_tools_store.dart';

enum AnalyticsPeriod { daily, weekly, monthly }

class _ChartBucket {
  const _ChartBucket({
    required this.axisLabel,
    required this.captionLabel,
    required this.minutes,
    required this.peerAvgMinutes,
  });

  final String axisLabel;
  final String captionLabel;
  final int minutes;
  final int peerAvgMinutes;
}

/// Smooth curved area line chart + per-subject breakdown + peer comparison,
/// inspired by the user's uploaded reference study stats screen.
class StudyAnalyticsWidget extends ConsumerStatefulWidget {
  const StudyAnalyticsWidget({
    required this.sessions,
    required this.tasks,
    super.key,
  });

  final List<StudySession> sessions;
  final List<Task> tasks;

  @override
  ConsumerState<StudyAnalyticsWidget> createState() =>
      _StudyAnalyticsWidgetState();
}

class _StudyAnalyticsWidgetState extends ConsumerState<StudyAnalyticsWidget> {
  AnalyticsPeriod _period = AnalyticsPeriod.weekly;
  String _selectedSubject = 'all';
  bool _comparePeers = true;
  int? _selectedIndex;
  List<LeaderboardEntry> _peerEntries = const [];
  String _loadedBoardId = '';

  static const _weekDayShortFa = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
  static const _weekDayShortEn = ['Sa', 'Su', 'Mo', 'Tu', 'We', 'Th', 'Fr'];
  static const _weekDayFullFa = [
    'شنبه',
    'یکشنبه',
    'دوشنبه',
    'سه‌شنبه',
    'چهارشنبه',
    'پنجشنبه',
    'جمعه',
  ];

  Future<void> _ensurePeersLoaded(String boardId) async {
    if (_loadedBoardId == boardId) return;
    _loadedBoardId = boardId;
    final repo = ref.read(leaderboardRepositoryProvider);
    final user = ref.read(cloudUserProvider).asData?.value;
    final rows = await repo.fetchTop10(boardId, currentUserId: user?.id);
    if (mounted && _loadedBoardId == boardId) {
      setState(() => _peerEntries = rows);
    }
  }

  List<String> _availableSubjects(List<StudySession> sessions) {
    final set = <String>{};
    for (final s in sessions) {
      final name = s.subject.trim();
      if (name.isNotEmpty) set.add(name);
    }
    return set.toList()..sort();
  }

  String _formatHoursMinutes(int totalMinutes, bool english) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    final txt = '$h:${m.toString().padLeft(2, '0')}';
    return english ? txt : faDigits(txt);
  }

  String _formatReadableDuration(int totalMinutes, bool english) {
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (english) {
      if (h == 0) return '$m min';
      if (m == 0) return '$h hr';
      return '$h hr $m min';
    }
    if (h == 0) return '${faDigits(m)} دقیقه';
    if (m == 0) return '${faDigits(h)} ساعت';
    return '${faDigits(h)} ساعت و ${faDigits(m)} دقیقه';
  }

  List<_ChartBucket> _buildBuckets({
    required List<StudySession> filtered,
    required bool english,
    required int peerDailyMinutes,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (_period == AnalyticsPeriod.daily) {
      // 6 blocks of 4 hours across today
      final blocks = [
        (0, 4, english ? '0–4' : '۰-۴', english ? 'Night (00–04)' : 'بامداد (۰۰ تا ۰۴)'),
        (4, 8, english ? '4–8' : '۴-۸', english ? 'Early (04–08)' : 'صبح زود (۰۴ تا ۰۸)'),
        (8, 12, english ? '8–12' : '۸-۱۲', english ? 'Morning (08–12)' : 'صبح (۰۸ تا ۱۲)'),
        (12, 16, english ? '12–16' : '۱۲-۱۶', english ? 'Afternoon (12–16)' : 'ظهر و عصر (۱۲ تا ۱۶)'),
        (16, 20, english ? '16–20' : '۱۶-۲۰', english ? 'Evening (16–20)' : 'عصر (۱۶ تا ۲۰)'),
        (20, 24, english ? '20–24' : '۲۰-۲۴', english ? 'Night (20–24)' : 'شب (۲۰ تا ۲۴)'),
      ];
      return blocks.map((b) {
        final mins = filtered
            .where(
              (s) =>
                  s.startedAt.year == today.year &&
                  s.startedAt.month == today.month &&
                  s.startedAt.day == today.day &&
                  s.startedAt.hour >= b.$1 &&
                  s.startedAt.hour < b.$2,
            )
            .fold<int>(0, (sum, s) => sum + s.durationMinutes);
        final peerWeight = switch (b.$1) {
          8 || 16 => 0.28,
          12 || 20 => 0.18,
          4 => 0.06,
          _ => 0.02,
        };
        return _ChartBucket(
          axisLabel: b.$3,
          captionLabel: b.$4,
          minutes: mins,
          peerAvgMinutes: (peerDailyMinutes * peerWeight).round(),
        );
      }).toList();
    }

    if (_period == AnalyticsPeriod.monthly) {
      // Last 4 weeks (weekly totals)
      return List.generate(4, (i) {
        final weekEnd = today.subtract(Duration(days: (3 - i) * 7));
        final weekStart = weekEnd.subtract(const Duration(days: 6));
        final mins = filtered
            .where((s) {
              final d = DateTime(
                s.startedAt.year,
                s.startedAt.month,
                s.startedAt.day,
              );
              return !d.isBefore(weekStart) && !d.isAfter(weekEnd);
            })
            .fold<int>(0, (sum, s) => sum + s.durationMinutes);
        return _ChartBucket(
          axisLabel: english ? 'W${i + 1}' : 'هـ ${faDigits(i + 1)}',
          captionLabel: english
              ? 'Week ${i + 1} (${formatJalali(weekStart, english: true)} – ${formatJalali(weekEnd, english: true)})'
              : 'هفته ${faDigits(i + 1)} (${formatJalali(weekStart)} تا ${formatJalali(weekEnd)})',
          minutes: mins,
          peerAvgMinutes: peerDailyMinutes * 7,
        );
      });
    }

    // Weekly (last 7 days) matching the uploaded screenshot RTL order!
    return List.generate(7, (i) {
      final day = today.subtract(Duration(days: 6 - i));
      final jalali = Jalali.fromDateTime(day);
      final dayIdx = jalali.weekDay - 1; // 0 = Saturday .. 6 = Friday
      final mins = filtered
          .where(
            (s) =>
                s.startedAt.year == day.year &&
                s.startedAt.month == day.month &&
                s.startedAt.day == day.day,
          )
          .fold<int>(0, (sum, s) => sum + s.durationMinutes);
      return _ChartBucket(
        axisLabel: english ? _weekDayShortEn[dayIdx] : _weekDayShortFa[dayIdx],
        captionLabel: english
            ? formatJalali(day, english: true)
            : '${_weekDayFullFa[dayIdx]} ${faDigits(jalali.day)} ${jalali.formatter.mN}',
        minutes: mins,
        peerAvgMinutes: peerDailyMinutes,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final primary = scheme.primary;
    final muted = AppColors.mutedOf(context);
    final secondary = AppColors.blueOf(context);

    // Determine matching leaderboard board for peer comparison.
    final matchedSubject = _selectedSubject == 'all'
        ? null
        : iranCurriculumCatalog
              .where((s) => s.title == _selectedSubject)
              .firstOrNull;
    final boardId = matchedSubject != null
        ? boardForCurriculumSubject(matchedSubject).id
        : 'pomodoro';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensurePeersLoaded(boardId);
    });

    final subjects = _availableSubjects(widget.sessions);
    if (_selectedSubject != 'all' && !subjects.contains(_selectedSubject)) {
      _selectedSubject = 'all';
    }

    final filtered = _selectedSubject == 'all'
        ? widget.sessions
        : widget.sessions
              .where((s) => s.subject.trim() == _selectedSubject)
              .toList();

    // Calculate peer daily average minutes from online Top-10 leaderboard if available.
    // Fallback transparent benchmark: 180 min/day (overall) or 60 min/day (single subject).
    final hasOnlinePeers = _peerEntries.isNotEmpty;
    final peerDailyMinutes = hasOnlinePeers
        ? ((_peerEntries.fold<int>(0, (s, e) => s + e.hours) /
                      _peerEntries.length) *
                  60 /
                  7)
              .round()
              .clamp(15, 720)
        : (_selectedSubject == 'all' ? 180 : 60);

    final buckets = _buildBuckets(
      filtered: filtered,
      english: english,
      peerDailyMinutes: peerDailyMinutes,
    );

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final windowStart = switch (_period) {
      AnalyticsPeriod.daily => todayStart,
      AnalyticsPeriod.weekly => todayStart.subtract(const Duration(days: 6)),
      AnalyticsPeriod.monthly => todayStart.subtract(const Duration(days: 27)),
    };
    final totalMinutes = buckets.fold<int>(0, (s, b) => s + b.minutes);
    final periodSessionsCount = filtered.where((s) {
      final d = DateTime(s.startedAt.year, s.startedAt.month, s.startedAt.day);
      return !d.isBefore(windowStart) && !d.isAfter(todayStart);
    }).length;
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? const <AppPreference>[];
    final periodTestsCount = sumTestLogsInWindow(
      loadTestLogs(prefs),
      start: windowStart,
      end: todayStart,
      subject: _selectedSubject,
    );

    final activeIdx = (_selectedIndex != null && _selectedIndex! < buckets.length)
        ? _selectedIndex!
        : (buckets.isEmpty ? 0 : buckets.length - 1);
    final activeBucket = buckets.isNotEmpty ? buckets[activeIdx] : null;

    // Goal adherence aligned with selected period window.
    final periodTasks = widget.tasks.where((t) {
      final refDate = t.completed ? (t.completedAt ?? t.dueAt) : t.dueAt;
      if (refDate == null) return false;
      final d = DateTime(refDate.year, refDate.month, refDate.day);
      return !d.isBefore(windowStart) && !d.isAfter(todayStart);
    }).toList();
    final dueTasks = periodTasks.where((t) => t.completed).length;
    final totalTasks = periodTasks.length;
    final adherencePct = totalTasks == 0
        ? (totalMinutes > 0 ? 100 : 0)
        : ((dueTasks / totalTasks) * 100).round().clamp(0, 100);

    // Per-subject breakdown.
    final bySubject = <String, int>{};
    for (final s in widget.sessions) {
      final key = s.subject.trim().isEmpty
          ? (english ? 'Free study' : 'مطالعه آزاد')
          : s.subject.trim();
      bySubject.update(
        key,
        (v) => v + s.durationMinutes,
        ifAbsent: () => s.durationMinutes,
      );
    }
    final subjectEntries = bySubject.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxSubj = subjectEntries.isEmpty ? 1 : subjectEntries.first.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter pill bar (matching reference screenshot!)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: AnimatedCapsuleSegmented<AnalyticsPeriod>(
                  selected: _period,
                  onChanged: (p) => setState(() {
                    _period = p;
                    _selectedIndex = null;
                  }),
                  segments: [
                    CapsuleSegment(
                      value: AnalyticsPeriod.daily,
                      label: english ? 'Day' : 'روزانه',
                    ),
                    CapsuleSegment(
                      value: AnalyticsPeriod.weekly,
                      label: english ? 'Week' : 'هفتگی',
                    ),
                    CapsuleSegment(
                      value: AnalyticsPeriod.monthly,
                      label: english ? 'Month' : 'ماهانه',
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    menuMaxHeight: 280,
                    value: _selectedSubject,
                    items: [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text(
                          english ? 'All subjects' : 'همه دروس',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                      ...subjects.map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(
                            s,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() {
                          _selectedSubject = v;
                          _selectedIndex = null;
                        });
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Side-by-side KPI cards backed by high-opacity surface scrim
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    primary.withValues(alpha: dark ? .18 : .12),
                    theme.bottomSheetTheme.backgroundColor ?? scheme.surface,
                  ).withValues(alpha: dark ? .92 : .94),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: primary.withValues(alpha: dark ? .36 : .26),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 17, color: primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            english ? 'Study time' : 'زمان مطالعه',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatHoursMinutes(totalMinutes, english),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      english ? 'hours : min' : 'ساعت : دقیقه',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    AppColors.amberOf(
                      context,
                    ).withValues(alpha: dark ? .18 : .12),
                    theme.bottomSheetTheme.backgroundColor ?? scheme.surface,
                  ).withValues(alpha: dark ? .92 : .94),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: AppColors.amberOf(
                      context,
                    ).withValues(alpha: dark ? .36 : .26),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.layers_outlined,
                          size: 17,
                          color: AppColors.amberOf(context),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            english ? 'Solved tests' : 'تعداد تست',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      english
                          ? '$periodTestsCount'
                          : faDigits(periodTestsCount),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      english
                          ? 'tests · $periodSessionsCount sessions'
                          : 'تست · ${faDigits(periodSessionsCount)} جلسه',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('analytics-bulk-log'),
              onPressed: () => showBulkDailyLogSheet(
                context,
                ref,
                suggestedSubjects: subjects,
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: scheme.surface,
                foregroundColor: primary,
                side: BorderSide(
                  color: primary.withValues(alpha: dark ? .45 : .32),
                ),
              ),
              icon: const Icon(Icons.playlist_add_rounded, size: 18),
              label: Text(
                english
                    ? 'Daily log'
                    : 'ثبت گزارش روزانه',
              ),
            ),
            OutlinedButton.icon(
              key: const Key('analytics-report-card'),
              onPressed: () => showReportCardSheet(
                context,
                ref,
                sessions: widget.sessions,
                tasks: widget.tasks,
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: scheme.surface,
                foregroundColor: AppColors.amberOf(context),
                side: BorderSide(
                  color: AppColors.amberOf(context).withValues(
                    alpha: dark ? .45 : .32,
                  ),
                ),
              ),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: Text(english ? 'Study report' : 'کارنامه و فایل چاپی'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Smooth curved area chart card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      switch (_period) {
                        AnalyticsPeriod.daily =>
                          english ? 'Today study trend' : 'نمودار مطالعهٔ امروز',
                        AnalyticsPeriod.weekly =>
                          english ? 'Last 7 days study' : 'مطالعهٔ ۷ روز اخیر',
                        AnalyticsPeriod.monthly =>
                          english ? 'Last 4 weeks study' : 'مطالعهٔ ۴ هفتهٔ اخیر',
                      },
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  AnimatedCapsule(
                    label: english ? 'Compare' : 'مقایسه با بقیه',
                    icon: Icons.people_outline_rounded,
                    selected: _comparePeers,
                    onTap: () => setState(() => _comparePeers = !_comparePeers),
                  ),
                ],
              ),
              if (_comparePeers)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      _LegendDot(
                        color: secondary,
                        label: english ? 'You' : 'عملکرد تو',
                      ),
                      const SizedBox(width: 14),
                      _LegendDot(
                        color: AppColors.amberOf(context),
                        dashed: true,
                        label: hasOnlinePeers
                            ? (english ? 'Top-10 avg' : 'میانگین ۱۰ نفر برتر')
                            : (english ? 'Suggested avg' : 'میانگین معیار'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),
              SizedBox(
                height: 185,
                child: _CurvedStudyChart(
                  buckets: buckets,
                  selectedIndex: activeIdx,
                  lineColor: secondary,
                  peerColor: AppColors.amberOf(context),
                  showPeer: _comparePeers,
                  dark: dark,
                  english: english,
                  onSelect: (idx) => setState(() => _selectedIndex = idx),
                ),
              ),
              const SizedBox(height: 10),
              if (activeBucket != null)
                Text(
                  '${activeBucket.captionLabel} · ${_formatReadableDuration(activeBucket.minutes, english)}'
                  '${_comparePeers ? (english ? '  (avg: ${_formatReadableDuration(activeBucket.peerAvgMinutes, true)})' : '  (میانگین: ${_formatReadableDuration(activeBucket.peerAvgMinutes, false)})') : ''}',
                  style: TextStyle(color: muted, fontSize: 12),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Goal adherence card (matching reference screenshot!)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                english ? 'Study consistency' : 'پایبندی به مطالعه',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    english ? '$adherencePct%' : '${faDigits(adherencePct)}٪',
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(
                        english
                            ? '$dueTasks of $totalTasks tasks completed'
                            : '${faDigits(dueTasks)} از ${faDigits(totalTasks)} کار انجام‌شده',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: adherencePct / 100.0,
                  minHeight: 8,
                  color: primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Per-subject breakdown bars (tap to filter main chart)
        if (subjectEntries.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: theme.dividerColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  english ? 'Breakdown by subject' : 'نمودار به تفکیک هر درس',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  english
                      ? 'Tap a subject to view its dedicated chart above.'
                      : 'برای دیدن نمودار اختصاصی هر درس، روی نام آن بزن.',
                  style: TextStyle(color: muted, fontSize: 11.5),
                ),
                const SizedBox(height: 10),
                ...subjectEntries.map((entry) {
                  final ratio = maxSubj == 0 ? 0.0 : entry.value / maxSubj;
                  final selected = _selectedSubject == entry.key;
                  return InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() {
                      _selectedSubject = selected ? 'all' : entry.key;
                      _selectedIndex = null;
                    }),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 104,
                            child: Text(
                              entry.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: selected ? primary : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(999),
                              child: LinearProgressIndicator(
                                value: ratio.clamp(0.0, 1.0),
                                minHeight: 9,
                                color: selected ? primary : secondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SizedBox(
                            width: 52,
                            child: Text(
                              _formatHoursMinutes(entry.value, english),
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
    this.dashed = false,
  });

  final Color color;
  final String label;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: dashed ? 16 : 9,
          height: dashed ? 3 : 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(99),
          ),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}

class _CurvedStudyChart extends StatelessWidget {
  const _CurvedStudyChart({
    required this.buckets,
    required this.selectedIndex,
    required this.lineColor,
    required this.peerColor,
    required this.showPeer,
    required this.dark,
    required this.english,
    required this.onSelect,
  });

  final List<_ChartBucket> buckets;
  final int selectedIndex;
  final Color lineColor;
  final Color peerColor;
  final bool showPeer;
  final bool dark;
  final bool english;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final selected = buckets.isNotEmpty
        ? buckets[selectedIndex.clamp(0, buckets.length - 1)]
        : null;
    final muted = AppColors.mutedOf(context);

    return Column(
      children: [
        if (selected != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: AnimatedSwitcher(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              child: Container(
                key: ValueKey('${selected.axisLabel}-${selected.minutes}'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: lineColor.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: lineColor.withValues(alpha: .28)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.insights_rounded, size: 13, color: lineColor),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        english
                            ? '${selected.axisLabel}: ${selected.minutes} min'
                            : '${selected.captionLabel.split(' ').first}: ${faDigits(selected.minutes)} دقیقه',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: lineColor,
                        ),
                      ),
                    ),
                    if (showPeer) ...[
                      Flexible(
                        child: Text(
                          english
                              ? ' · Avg ${selected.peerAvgMinutes} min'
                              : ' · میانگین: ${faDigits(selected.peerAvgMinutes)} دقیقه',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: muted),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: reduceMotion ? 1.0 : 0.0, end: 1.0),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 650),
            curve: Curves.easeOutCubic,
            builder: (context, animValue, _) => LayoutBuilder(
              builder: (context, constraints) {
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: GestureDetector(
                    onTapDown: (details) {
                      if (buckets.isEmpty) return;
                      const chartLeft = 36.0;
                      const chartRight = 12.0;
                      final w = math.max(
                        1.0,
                        constraints.maxWidth - chartLeft - chartRight,
                      );
                      final localX = (details.localPosition.dx - chartLeft)
                          .clamp(0.0, w);
                      final idx = buckets.length == 1
                          ? 0
                          : (localX / (w / (buckets.length - 1))).round().clamp(
                              0,
                              buckets.length - 1,
                            );
                      onSelect(idx);
                    },
                    child: CustomPaint(
                      size: Size(constraints.maxWidth, constraints.maxHeight),
                      painter: _AreaLinePainter(
                        buckets: buckets,
                        selectedIndex: selectedIndex,
                        lineColor: lineColor,
                        peerColor: peerColor,
                        showPeer: showPeer,
                        dark: dark,
                        english: english,
                        animationProgress: animValue,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 6),
        Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const chartLeft = 36.0;
              const chartRight = 12.0;
              final chartW = math.max(
                1.0,
                constraints.maxWidth - chartLeft - chartRight,
              );
              final slotCount = buckets.length;
              final slotW = slotCount <= 1
                  ? math.min(120.0, chartW)
                  : math.max(24.0, math.min(72.0, chartW / (slotCount - 1)));
              final primary = Theme.of(context).colorScheme.primary;
              return SizedBox(
                height: 26,
                width: constraints.maxWidth,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: List.generate(slotCount, (i) {
                    final pointX = slotCount == 1
                        ? chartLeft + chartW / 2
                        : chartLeft + chartW * (i / (slotCount - 1));
                    final isEdgeRight = slotCount > 1 && i == slotCount - 1;
                    final effectiveSlotW = isEdgeRight
                        ? math.min(
                            slotW,
                            math.max(24.0, (constraints.maxWidth - pointX) * 2),
                          )
                        : slotW;
                    final left = (pointX - effectiveSlotW / 2)
                        .clamp(
                          0.0,
                          math.max(0.0, constraints.maxWidth - effectiveSlotW),
                        )
                        .toDouble();
                    final selected = i == selectedIndex;
                    return Positioned(
                      left: left,
                      top: 0,
                      bottom: 0,
                      width: effectiveSlotW,
                      child: Center(
                        child: InkWell(
                          key: ValueKey('chart-axis-label-$i'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => onSelect(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            padding: EdgeInsets.symmetric(
                              horizontal: isEdgeRight ? 4 : 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? primary.withValues(alpha: .16)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                buckets[i].axisLabel,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: selected
                                      ? primary
                                      : AppColors.mutedOf(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AreaLinePainter extends CustomPainter {
  const _AreaLinePainter({
    required this.buckets,
    required this.selectedIndex,
    required this.lineColor,
    required this.peerColor,
    required this.showPeer,
    required this.dark,
    required this.english,
    this.animationProgress = 1.0,
  });

  final List<_ChartBucket> buckets;
  final int selectedIndex;
  final Color lineColor;
  final Color peerColor;
  final bool showPeer;
  final bool dark;
  final bool english;
  final double animationProgress;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty) return;
    const leftPad = 36.0;
    const rightPad = 12.0;
    const topPad = 10.0;
    const bottomPad = 8.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;

    var maxMin = 120;
    for (final b in buckets) {
      if (b.minutes > maxMin) maxMin = b.minutes;
      if (showPeer && b.peerAvgMinutes > maxMin) maxMin = b.peerAvgMinutes;
    }
    // Round up to clean hour grid steps.
    final maxHours = ((maxMin + 59) ~/ 60).clamp(2, 24);
    final stepHours = math.max(1, (maxHours / 4).ceil());
    final gridTopHours = stepHours * 4;
    final scaleMax = gridTopHours * 60.0;

    final gridPaint = Paint()
      ..color = (dark ? Colors.white : Colors.black).withValues(alpha: .10)
      ..strokeWidth = 1;

    final textPainter = TextPainter(textDirection: TextDirection.ltr);

    for (var i = 0; i <= 4; i++) {
      final y = topPad + chartH * (1 - i / 4);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);
      final h = stepHours * i;
      final raw = h == 0 ? '0' : '$h:00';
      final label = english ? raw : faDigits(raw);
      textPainter.text = TextSpan(
        text: label,
        style: TextStyle(
          color: (dark ? Colors.white70 : Colors.black54),
          fontSize: 10,
          fontFamily: 'Vazirmatn',
        ),
      );
      textPainter.layout();
      textPainter.paint(canvas, Offset(2, y - textPainter.height / 2));
    }

    List<Offset> toPoints(List<int> values) {
      final t = animationProgress.clamp(0.0, 1.0);
      return List.generate(values.length, (i) {
        final x = values.length == 1
            ? leftPad + chartW / 2
            : leftPad + chartW * (i / (values.length - 1));
        final ratio = (values[i] / scaleMax).clamp(0.0, 1.0) * t;
        final y = topPad + chartH * (1 - ratio);
        return Offset(x, y);
      });
    }

    Path smoothPath(List<Offset> pts) {
      final p = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 0; i < pts.length - 1; i++) {
        final cur = pts[i];
        final next = pts[i + 1];
        final cx = (cur.dx + next.dx) / 2;
        p.cubicTo(cx, cur.dy, cx, next.dy, next.dx, next.dy);
      }
      return p;
    }

    // Peer comparison curve (dashed).
    if (showPeer && buckets.length > 1) {
      final peerPts = toPoints(buckets.map((b) => b.peerAvgMinutes).toList());
      final peerPath = smoothPath(peerPts);
      final dashPaint = Paint()
        ..color = peerColor.withValues(alpha: .85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;
      for (final metric in peerPath.computeMetrics()) {
        var dist = 0.0;
        while (dist < metric.length) {
          final next = math.min(dist + 6, metric.length);
          canvas.drawPath(metric.extractPath(dist, next), dashPaint);
          dist += 11;
        }
      }
    }

    // User main smooth area + line.
    final pts = toPoints(buckets.map((b) => b.minutes).toList());
    final linePath = smoothPath(pts);
    final fillPath = Path.from(linePath)
      ..lineTo(pts.last.dx, topPad + chartH)
      ..lineTo(pts.first.dx, topPad + chartH)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: dark ? .36 : .24),
            lineColor.withValues(alpha: .02),
          ],
        ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );

    for (var i = 0; i < pts.length; i++) {
      final isSel = i == selectedIndex;
      canvas.drawCircle(
        pts[i],
        isSel ? 6.0 : 3.8,
        Paint()..color = isSel ? lineColor : lineColor.withValues(alpha: .9),
      );
      canvas.drawCircle(
        pts[i],
        isSel ? 2.8 : 1.7,
        Paint()..color = dark ? const Color(0xFF12121A) : Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AreaLinePainter oldDelegate) {
    if (oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.peerColor != peerColor ||
        oldDelegate.showPeer != showPeer ||
        oldDelegate.dark != dark ||
        oldDelegate.english != english ||
        oldDelegate.animationProgress != animationProgress ||
        oldDelegate.buckets.length != buckets.length) {
      return true;
    }
    for (var i = 0; i < buckets.length; i++) {
      final a = oldDelegate.buckets[i];
      final b = buckets[i];
      if (a.axisLabel != b.axisLabel ||
          a.minutes != b.minutes ||
          a.peerAvgMinutes != b.peerAvgMinutes) {
        return true;
      }
    }
    return false;
  }
}

@visibleForTesting
Widget buildStudyChartForTest({
  required List<({String axisLabel, String captionLabel, int minutes, int peerAvgMinutes})>
  buckets,
  required int selectedIndex,
  required Color lineColor,
  required Color peerColor,
  bool showPeer = false,
  bool dark = true,
  bool english = false,
  ValueChanged<int>? onSelect,
}) => _CurvedStudyChart(
  buckets: buckets
      .map(
        (b) => _ChartBucket(
          axisLabel: b.axisLabel,
          captionLabel: b.captionLabel,
          minutes: b.minutes,
          peerAvgMinutes: b.peerAvgMinutes,
        ),
      )
      .toList(),
  selectedIndex: selectedIndex,
  lineColor: lineColor,
  peerColor: peerColor,
  showPeer: showPeer,
  dark: dark,
  english: english,
  onSelect: onSelect ?? (_) {},
);

@visibleForTesting
bool studyChartShouldRepaintForTest({
  required List<({String axisLabel, int minutes, int peerAvgMinutes})> oldBuckets,
  required List<({String axisLabel, int minutes, int peerAvgMinutes})> newBuckets,
  int oldSelectedIndex = 0,
  int newSelectedIndex = 0,
  Color oldLineColor = Colors.teal,
  Color newLineColor = Colors.teal,
  bool oldShowPeer = true,
  bool newShowPeer = true,
  double oldAnim = 1.0,
  double newAnim = 1.0,
}) {
  final oldPainter = _AreaLinePainter(
    buckets: oldBuckets
        .map(
          (b) => _ChartBucket(
            axisLabel: b.axisLabel,
            captionLabel: b.axisLabel,
            minutes: b.minutes,
            peerAvgMinutes: b.peerAvgMinutes,
          ),
        )
        .toList(),
    selectedIndex: oldSelectedIndex,
    lineColor: oldLineColor,
    peerColor: Colors.blue,
    showPeer: oldShowPeer,
    dark: true,
    english: false,
    animationProgress: oldAnim,
  );
  final newPainter = _AreaLinePainter(
    buckets: newBuckets
        .map(
          (b) => _ChartBucket(
            axisLabel: b.axisLabel,
            captionLabel: b.axisLabel,
            minutes: b.minutes,
            peerAvgMinutes: b.peerAvgMinutes,
          ),
        )
        .toList(),
    selectedIndex: newSelectedIndex,
    lineColor: newLineColor,
    peerColor: Colors.blue,
    showPeer: newShowPeer,
    dark: true,
    english: false,
    animationProgress: newAnim,
  );
  return newPainter.shouldRepaint(oldPainter);
}
