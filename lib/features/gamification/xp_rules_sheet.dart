// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/gamification/xp_pet_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/animated_capsule.dart';
import '../feature_pages.dart';

/// Opens a read-only modal sheet explaining Rahyar's single fixed scoring rule
/// table, the user's current XP breakdown, and the challenging 8-level ladder.
///
/// Displays only neutral numeric labels (`سطح ۱..۸` / `Level 1..8`) with zero
/// invented rank titles.
Future<void> showXpRulesSheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (_) => const _XpRulesSheet(),
  );
}

class _XpRulesSheet extends ConsumerWidget {
  const _XpRulesSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final snapshot = ref.watch(unifiedXpSnapshotProvider);
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final primary = scheme.primary;
    final amber = AppColors.amberOf(context);
    final muted = AppColors.mutedOf(context);
    final solidSurface =
        Theme.of(context).bottomSheetTheme.backgroundColor ?? scheme.surface;
    final breakdown = snapshot.breakdown;
    final streak = snapshot.streakStats;

    String fmtNum(int n) => english ? '$n' : faDigits(n);

    final ruleItems = <({IconData icon, String title, String value})>[
      (
        icon: Icons.login_rounded,
        title: english ? 'Daily check-in' : 'ورود روزانه به برنامه',
        value: '+${fmtNum(XpRules.dailyLogin)} XP',
      ),
      (
        icon: Icons.local_fire_department_rounded,
        title: english
            ? 'Daily streak bonus (day 2+ / 7+ / 14+ / 30+)'
            : 'پاداش استریک روزانه (روز ۲ / ۷ / ۱۴ / ۳۰+)',
        value: english
            ? '+10 / +20 / +30 / +40 XP'
            : '+۱۰ / +۲۰ / +۳۰ / +۴۰ XP',
      ),
      (
        icon: Icons.military_tech_rounded,
        title: english
            ? 'Streak milestones (3 / 7 / 14 / 30 / 60 / 100d)'
            : 'نقاط عطف استریک (۳ / ۷ / ۱۴ / ۳۰ / ۶۰ / ۱۰۰ روز)',
        value: english
            ? '+75 .. +4500 XP'
            : '+۷۵ تا +۴۵۰۰ XP',
      ),
      (
        icon: Icons.task_alt_rounded,
        title: english ? 'Completed task' : 'تکمیل هر کار',
        value: '+${fmtNum(XpRules.taskCompleted)} XP',
      ),
      (
        icon: Icons.timer_rounded,
        title: english
            ? 'Study time (+${XpRules.fullHourBonus} per full hour)'
            : 'هر دقیقه مطالعه (+${faDigits(XpRules.fullHourBonus)} هر ساعت کامل)',
        value: '+${fmtNum(XpRules.studyMinute)} XP/min',
      ),
      (
        icon: Icons.repeat_rounded,
        title: english
            ? 'Daily habit check-in (+${XpRules.habitWeekStreakBonus} per 7d run)'
            : 'ثبت عادت روزانه (+${faDigits(XpRules.habitWeekStreakBonus)} هر زنجیره ۷ روزه)',
        value: '+${fmtNum(XpRules.habitCheckIn)} XP',
      ),
      (
        icon: Icons.bolt_rounded,
        title: english
            ? 'Daily system quests (tasks / study / habits)'
            : 'مأموریت‌های روزانه (کار / مطالعه / عادت)',
        value: english
            ? '+45 / +50 / +30 XP'
            : '+۴۵ / +۵۰ / +۳۰ XP',
      ),
      (
        icon: Icons.calendar_view_week_rounded,
        title: english
            ? 'Weekly system quests (tasks / study / notes)'
            : 'مأموریت‌های هفتگی (کار / مطالعه / یادداشت)',
        value: english
            ? '+120 / +150 / +60 XP'
            : '+۱۲۰ / +۱۵۰ / +۶۰ XP',
      ),
      (
        icon: Icons.star_rounded,
        title: english
            ? 'Personal quest (fixed, max ${XpRules.maxPersonalQuestsPerDay}/day)'
            : 'مأموریت شخصی (ثابت، حداکثر ${faDigits(XpRules.maxPersonalQuestsPerDay)} در روز)',
        value: '+${fmtNum(XpRules.personalQuestCompleted)} XP',
      ),
      (
        icon: Icons.flag_rounded,
        title: english
            ? 'Project milestone (+${XpRules.projectCompletedBonus} on completion)'
            : 'مایل‌استون پروژه (+${faDigits(XpRules.projectCompletedBonus)} تکمیل پروژه)',
        value: '+${fmtNum(XpRules.projectMilestone)} XP',
      ),
      (
        icon: Icons.view_week_rounded,
        title: english ? 'Weekly planner completed block' : 'تکمیل بلوک جدول هفتگی',
        value: '+${fmtNum(XpRules.plannerBlockCompleted)} XP',
      ),
      (
        icon: Icons.edit_note_rounded,
        title: english
            ? 'Active non-empty note (max ${XpRules.maxNotesCount})'
            : 'یادداشت فعال غیرخالی (تا ${faDigits(XpRules.maxNotesCount)} مورد)',
        value: '+${fmtNum(XpRules.noteActive)} XP',
      ),
      (
        icon: Icons.alarm_on_rounded,
        title: english
            ? 'Smart alarm challenge solved (max ${XpRules.maxAlarmsPerDay}/day)'
            : 'حل چالش آلارم واقعی (حداکثر ${faDigits(XpRules.maxAlarmsPerDay)} در روز)',
        value: '+${fmtNum(XpRules.alarmChallengeSolved)} XP',
      ),
      (
        icon: Icons.emoji_events_rounded,
        title: english
            ? 'Leaderboard Top 10 (per board / week)'
            : '۱۰ نفر برتر هر لیدربورد (در هر هفته)',
        value: english ? '#1 +250 .. #10 +50 XP' : '#۱ +۲۵۰ تا #۱۰ +۵۰ XP',
      ),
    ];

    final breakdownItems = <({String label, int xp})>[
      (label: english ? 'Daily check-ins' : 'ورود روزانه', xp: breakdown.loginXp),
      (
        label: english ? 'Streak bonus & milestones' : 'پاداش و نقاط عطف استریک',
        xp: breakdown.streakTotalXp,
      ),
      (label: english ? 'Completed tasks' : 'کارهای تکمیل‌شده', xp: breakdown.tasksXp),
      (
        label: english ? 'Study time & full hours' : 'مطالعه و ساعت‌های کامل',
        xp: breakdown.studyTotalXp,
      ),
      (
        label: english ? 'Habits & 7-day runs' : 'عادت‌ها و زنجیره ۷ روزه',
        xp: breakdown.habitsTotalXp,
      ),
      (
        label: english ? 'System quests (daily/weekly)' : 'مأموریت‌های روزانه و هفتگی',
        xp: breakdown.systemQuestsXp,
      ),
      (
        label: english ? 'Personal quests' : 'مأموریت‌های شخصی',
        xp: breakdown.personalQuestsXp,
      ),
      (
        label: english ? 'Projects & milestones' : 'پروژه‌ها و مایل‌استون‌ها',
        xp: breakdown.projectsTotalXp,
      ),
      (
        label: english ? 'Weekly planner blocks' : 'بلوک‌های جدول هفتگی',
        xp: breakdown.plannerBlocksXp,
      ),
      (label: english ? 'Notes' : 'یادداشت‌ها', xp: breakdown.notesXp),
      (
        label: english ? 'Alarm challenges' : 'چالش‌های آلارم',
        xp: breakdown.alarmsXp,
      ),
      (
        label: english ? 'Leaderboard Top-10 bonuses' : 'پاداش ۱۰ نفر برتر لیدربورد',
        xp: breakdown.leaderboardXp,
      ),
    ];

    return Container(
      key: const Key('xp-rules-sheet'),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
      decoration: BoxDecoration(
        color: solidSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.all(color: primary.withValues(alpha: dark ? .35 : .22)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english
                              ? 'Fixed XP rules & 8 levels'
                              : 'قوانین ثابت امتیازدهی و ۸ سطح',
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          english
                              ? 'Scoring is fixed for everyone and cannot be edited manually.'
                              : 'قانون امتیازدهی برای همه ثابت و غیرقابل تنظیم دستی است.',
                          style: TextStyle(color: muted, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Summary card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Color.alphaBlend(
                          primary.withValues(alpha: dark ? .18 : .09),
                          solidSurface,
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: primary.withValues(alpha: .32)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  snapshot.isMaxLevel
                                      ? (english
                                            ? '${snapshot.levelTitle(english: true)} · Max'
                                            : '${snapshot.levelTitle()} · حداکثر')
                                      : snapshot.levelTitle(english: english),
                                  style: TextStyle(
                                    color: primary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: MiniCapsuleBadge(
                                  label: '${fmtNum(snapshot.totalXp)} XP',
                                  color: amber,
                                  icon: Icons.bolt_rounded,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: snapshot.levelProgress,
                              minHeight: 7,
                              color: primary,
                              backgroundColor: primary.withValues(alpha: .16),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            snapshot.isMaxLevel
                                ? (english
                                      ? 'You reached the highest level (Level 8).'
                                      : 'به بالاترین سطح (سطح ۸) رسیده‌ای.')
                                : (english
                                      ? '${fmtNum(snapshot.currentLevelXp)} / ${fmtNum(snapshot.nextLevelXp)} XP (${fmtNum(snapshot.levelPercent)}%) · ${fmtNum(snapshot.xpToNextLevel)} XP left'
                                      : '${faDigits(snapshot.currentLevelXp)} / ${faDigits(snapshot.nextLevelXp)} امتیاز (${faDigits(snapshot.levelPercent)}٪) · ${faDigits(snapshot.xpToNextLevel)} تا سطح بعدی'),
                            style: TextStyle(color: muted, fontSize: 11.5),
                          ),
                          if (streak.nextMilestoneDays != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              english
                                  ? 'Longest streak: ${streak.longestStreak}d · Next milestone: ${streak.nextMilestoneDays}d (+${streak.nextMilestoneXp} XP)'
                                  : 'طولانی‌ترین استریک: ${faDigits(streak.longestStreak)} روز · نقطه عطف بعدی: ${faDigits(streak.nextMilestoneDays!)} روز (\u2066+${faDigits(streak.nextMilestoneXp!)} XP\u2069)',
                              style: TextStyle(color: amber, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      english ? '8-level progression' : 'ساختار ۸ سطح',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (var lvl = 1; lvl <= kMaxXpLevel; lvl++) ...[
                      Builder(
                        builder: (ctx) {
                          final isCurrent = snapshot.level == lvl;
                          final isUnlocked = snapshot.level >= lvl;
                          final reqTotal = cumulativeXpForLevel(lvl);
                          final step = lvl < kMaxXpLevel
                              ? xpRequiredForNextLevel(lvl)
                              : 0;
                          return Container(
                            key: Key('xp-level-row-$lvl'),
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? Color.alphaBlend(
                                      primary.withValues(alpha: dark ? .20 : .10),
                                      solidSurface,
                                    )
                                  : solidSurface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isCurrent
                                    ? primary
                                    : Theme.of(ctx).dividerColor,
                                width: isCurrent ? 1.5 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 13,
                                  backgroundColor: isUnlocked
                                      ? primary.withValues(alpha: .18)
                                      : Theme.of(ctx).dividerColor.withValues(alpha: .4),
                                  child: Text(
                                    fmtNum(lvl),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: isUnlocked ? primary : muted,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        english ? 'Level $lvl' : 'سطح ${faDigits(lvl)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                          color: isCurrent ? primary : null,
                                        ),
                                      ),
                                      if (step > 0)
                                        Text(
                                          english
                                              ? 'Next step: +$step XP'
                                              : 'گام بعدی: +${faDigits(step)} XP',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: muted,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Directionality(
                                  textDirection: TextDirection.ltr,
                                  child: Text(
                                    '${fmtNum(reqTotal)} XP',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: isUnlocked ? amber : muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 14),
                    Text(
                      english ? 'Your earned XP breakdown' : 'تفکیک امتیازهای کسب‌شده',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final item in breakdownItems)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.label,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                '+${fmtNum(item.xp)} XP',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: item.xp > 0 ? primary : muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 14),
                    Text(
                      english ? 'Fixed scoring rules' : 'جدول ثابت امتیازدهی',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final rule in ruleItems)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(rule.icon, size: 17, color: primary),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rule.title,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  const SizedBox(height: 3),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: amber.withValues(
                                          alpha: dark ? .18 : .11,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        rule.value,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: amber,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text(
                      english
                          ? 'Health cycle tracking and test alarm challenges are intentionally excluded from scoring.'
                          : 'بخش چرخه سلامت و آزمایش چالش آلارم عمداً وارد سیستم امتیازدهی نمی‌شوند.',
                      style: TextStyle(color: muted, fontSize: 11, height: 1.5),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
