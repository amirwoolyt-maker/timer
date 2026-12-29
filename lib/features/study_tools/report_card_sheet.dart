// ignore_for_file: deprecated_member_use
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/gamification/xp_pet_service.dart';
import '../../core/state/app_state.dart';
import '../../core/utils/formatters.dart';
import '../../data/local/app_database.dart';
import '../../data/repositories/providers.dart';
import '../feature_pages.dart';
import 'study_tools_store.dart';

const _platformChannel = MethodChannel('rahyar/platform');

Future<void> showReportCardSheet(
  BuildContext context,
  WidgetRef ref, {
  required List<StudySession> sessions,
  required List<Task> tasks,
}) async {
  final english = ref.read(languageProvider);
  final prefs = ref.read(preferencesProvider).asData?.value ?? const [];
  final dday = loadDDay(prefs);
  final testLogs = loadTestLogs(prefs);
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final weekStart = todayStart.subtract(const Duration(days: 6));

  final todayMinutes = sessions
      .where((s) => !s.startedAt.isBefore(todayStart))
      .fold<int>(0, (sum, s) => sum + s.durationMinutes);
  final weekMinutes = sessions
      .where((s) => !s.startedAt.isBefore(weekStart))
      .fold<int>(0, (sum, s) => sum + s.durationMinutes);
  final weekTests = sumTestLogsInWindow(
    testLogs,
    start: weekStart,
    end: todayStart,
  );
  final completedTasks = tasks.where((t) => t.completed).length;

  final bySubject = <String, int>{};
  for (final s in sessions.where((s) => !s.startedAt.isBefore(weekStart))) {
    final name = s.subject.trim().isEmpty
        ? (english ? 'Free study' : 'مطالعه آزاد')
        : s.subject.trim();
    bySubject[name] = (bySubject[name] ?? 0) + s.durationMinutes;
  }
  final topSubjects = bySubject.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  String prefValue(String key) =>
      prefs.where((p) => p.key == key).firstOrNull?.value.trim() ?? '';
  final userName = prefValue('profile.name');
  final grade = prefValue('profile.grade');
  final gradeLabel = switch (grade) {
    'elementary' => english ? 'Elementary' : 'ابتدایی',
    '7' => english ? 'Grade 7' : 'پایه هفتم',
    '8' => english ? 'Grade 8' : 'پایه هشتم',
    '9' => english ? 'Grade 9' : 'پایه نهم',
    '10' => english ? 'Grade 10' : 'پایه دهم',
    '11' => english ? 'Grade 11' : 'پایه یازدهم',
    '12' => english ? 'Grade 12' : 'پایه دوازدهم',
    'graduate' => english ? 'Graduate' : 'فارغ‌التحصیل',
    'student' => english ? 'University' : 'دانشجو',
    _ => grade,
  };
  final track = prefValue('profile.subject');

  final xp = ref.read(unifiedXpSnapshotProvider);

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _ReportCardSheetContent(
      english: english,
      userName: userName.isEmpty
          ? (english ? 'Rahyar Student' : 'کاربر راهیار')
          : userName,
      subtitle: [
        if (gradeLabel.isNotEmpty) gradeLabel,
        if (track.isNotEmpty) track,
      ].join(' · '),
      dateLabel: formatJalali(now, english: english),
      dday: dday,
      todayMinutes: todayMinutes,
      weekMinutes: weekMinutes,
      weekTests: weekTests,
      completedTasks: completedTasks,
      level: xp.level,
      totalXp: xp.totalXp,
      streakDays: xp.streakStats.currentStreak,
      topSubjects: topSubjects.take(4).toList(),
    ),
  );
}

class _ReportCardSheetContent extends StatefulWidget {
  const _ReportCardSheetContent({
    required this.english,
    required this.userName,
    required this.subtitle,
    required this.dateLabel,
    required this.dday,
    required this.todayMinutes,
    required this.weekMinutes,
    required this.weekTests,
    required this.completedTasks,
    required this.level,
    required this.totalXp,
    required this.streakDays,
    required this.topSubjects,
  });

  final bool english;
  final String userName;
  final String subtitle;
  final String dateLabel;
  final DDayGoal? dday;
  final int todayMinutes;
  final int weekMinutes;
  final int weekTests;
  final int completedTasks;
  final int level;
  final int totalXp;
  final int streakDays;
  final List<MapEntry<String, int>> topSubjects;

  @override
  State<_ReportCardSheetContent> createState() =>
      _ReportCardSheetContentState();
}

class _ReportCardSheetContentState extends State<_ReportCardSheetContent> {
  final GlobalKey _boundaryKey = GlobalKey();
  bool _busy = false;

  Future<Uint8List?> _capturePng() async {
    final boundary =
        _boundaryKey.currentContext?.findRenderObject()
            as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return byteData?.buffer.asUint8List();
  }

  Future<void> _export({required bool asPdf}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final png = await _capturePng();
      if (png == null) throw StateError('Render failed');
      final stamp = DateTime.now().millisecondsSinceEpoch;
      await _platformChannel.invokeMethod(
        asPdf ? 'exportReportPdf' : 'shareReportImage',
        {
          'pngBytes': png,
          'fileName': asPdf
              ? 'rahyar-report-$stamp.pdf'
              : 'rahyar-report-$stamp.png',
          'title': widget.english ? 'Rahyar Study Report' : 'گزارش‌کار راهیار',
        },
      );
    } on MissingPluginException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.english
                  ? 'Sharing is available on Android device builds.'
                  : 'اشتراک‌گذاری و خروجی PDF روی نسخه اندروید فعال است.',
            ),
          ),
        );
      }
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.english
                  ? 'Export failed: $err'
                  : 'خطا در تهیه خروجی گزارش‌کار',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final solidSurface =
        theme.bottomSheetTheme.backgroundColor ?? scheme.surface;
    final e = widget.english;

    return Container(
      key: const Key('report-card-sheet'),
      decoration: BoxDecoration(
        color: solidSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.dividerColor,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      e ? 'Rahyar study report' : 'کارنامه مطالعه راهیار',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              RepaintBoundary(
                key: _boundaryKey,
                child: DailyReportCard(
                  english: e,
                  userName: widget.userName,
                  subtitle: widget.subtitle,
                  dateLabel: widget.dateLabel,
                  dday: widget.dday,
                  todayMinutes: widget.todayMinutes,
                  weekMinutes: widget.weekMinutes,
                  weekTests: widget.weekTests,
                  completedTasks: widget.completedTasks,
                  level: widget.level,
                  totalXp: widget.totalXp,
                  streakDays: widget.streakDays,
                  topSubjects: widget.topSubjects,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('report-share-png'),
                      onPressed: _busy ? null : () => _export(asPdf: false),
                      icon: const Icon(Icons.image_outlined, size: 18),
                      label: Text(e ? 'Share image' : 'اشتراک تصویر'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('report-export-pdf'),
                      onPressed: _busy ? null : () => _export(asPdf: true),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: scheme.surface,
                      ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: Text(e ? 'Export PDF' : 'خروجی PDF'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DailyReportCard extends StatelessWidget {
  const DailyReportCard({
    required this.english,
    required this.userName,
    required this.subtitle,
    required this.dateLabel,
    required this.dday,
    required this.todayMinutes,
    required this.weekMinutes,
    required this.weekTests,
    required this.completedTasks,
    required this.level,
    required this.totalXp,
    required this.streakDays,
    required this.topSubjects,
    super.key,
  });

  final bool english;
  final String userName;
  final String subtitle;
  final String dateLabel;
  final DDayGoal? dday;
  final int todayMinutes;
  final int weekMinutes;
  final int weekTests;
  final int completedTasks;
  final int level;
  final int totalXp;
  final int streakDays;
  final List<MapEntry<String, int>> topSubjects;

  String _hm(int mins) {
    final h = mins ~/ 60;
    final m = mins % 60;
    final raw = '$h:${m.toString().padLeft(2, '0')}';
    return english ? raw : faDigits(raw);
  }

  @override
  Widget build(BuildContext context) {
    final d = english ? (int n) => '$n' : (int n) => faDigits(n);
    final ddayDays = dday?.daysRemaining();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1F2442), Color(0xFF14182D), Color(0xFF281F44)],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .16)),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Colors.white,
          fontFamily: 'Vazirmatn',
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.auto_stories_rounded,
                    color: Color(0xFFE7C7FF),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        subtitle.isEmpty ? dateLabel : '$subtitle · $dateLabel',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: .74),
                        ),
                      ),
                    ],
                  ),
                ),
                if (dday != null && ddayDays != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5B759).withValues(alpha: .2),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: const Color(0xFFF5B759).withValues(alpha: .45),
                      ),
                    ),
                    child: Text(
                      ddayDays >= 0
                          ? '${dday!.title} · ${d(ddayDays)} ${english ? 'd' : 'روز'}'
                          : dday!.title,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFFD892),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: english ? 'Today' : 'مطالعه امروز',
                    value: _hm(todayMinutes),
                    accent: const Color(0xFF9DE2C8),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MetricTile(
                    label: english ? 'Last 7 days' : '۷ روز اخیر',
                    value: _hm(weekMinutes),
                    accent: const Color(0xFFCBB2FF),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _MetricTile(
                    label: english ? 'Tests (7d)' : 'تست ۷ روز اخیر',
                    value: d(weekTests),
                    accent: const Color(0xFFFFCF7D),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MetricTile(
                    label: english ? 'Tasks done' : 'کار انجام‌شده',
                    value: d(completedTasks),
                    accent: const Color(0xFF98C8FF),
                  ),
                ),
              ],
            ),
            if (topSubjects.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                english ? 'Top subjects (7d)' : 'دروس برتر ۷ روز اخیر',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: .8),
                ),
              ),
              const SizedBox(height: 6),
              for (final entry in topSubjects)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      Text(
                        _hm(entry.value),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE7C7FF),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      english
                          ? 'Level $level · ${formatXpNumber(totalXp, english: true)} pts · Streak ${streakDays}d'
                          : 'سطح ${faDigits(level)} · ${formatXpNumber(totalXp)} امتیاز · پیوستگی ${faDigits(streakDays)} روز',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    english ? 'Rahyar' : 'راهیار',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFCBB2FF),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: accent.withValues(alpha: .32)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            color: Colors.white.withValues(alpha: .72),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: accent,
          ),
        ),
      ],
    ),
  );
}
