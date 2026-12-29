part of '../../feature_pages.dart';

class MoreGrid extends ConsumerWidget {
  const MoreGrid({required this.onSelect, super.key});
  final ValueChanged<String> onSelect;
  static const items = [
    ('dashboard', 'داشبورد آمار', 'آمار و پیشرفت', Icons.bar_chart_rounded),
    ('calendar', 'تقویم', 'تقویم جلالی', Icons.calendar_month_rounded),
    ('studyTimer', 'تایمر درس', 'ثبت زمان مطالعه', Icons.school_rounded),
    (
      'league',
      'مطالعهٔ همراهان',
      'پیشرفت و رقابت شخصی',
      Icons.emoji_events_rounded,
    ),
    ('projects', 'پروژه‌ها', 'مدیریت پروژه', Icons.folder_copy_rounded),
    ('studyRoom', 'اتاق مطالعه', 'فضای مطالعه و گفت‌وگو', Icons.groups_rounded),
    ('templates', 'الگوها', 'قالب کار', Icons.dashboard_customize_rounded),
    ('trash', 'سطل زباله', 'بازیابی آیتم‌ها', Icons.delete_sweep_rounded),
    ('resources', 'منابع و دروس', 'برنامه درسی و سایت‌ها', Icons.menu_book_rounded),
    (
      'uniRanking',
      'شناخت دانشگاه‌ها',
      'فهرست و علاقه‌مندی‌ها',
      Icons.account_balance_rounded,
    ),
    ('chat', 'تالار گفت‌وگو', 'گروه‌ها و هم‌مسیرها', Icons.forum_rounded),
    ('focus', 'حالت تمرکز', 'تمرکز کامل', Icons.psychology_rounded),
    ('location', 'یادآور مکان', 'یادآوری مکان', Icons.location_on_rounded),
    ('smartAlarm', 'بیدار شو!', 'آلارم هوشمند', Icons.wb_sunny_rounded),
    ('period', 'چرخه سلامت', 'پایش چرخه شخصی', Icons.spa_rounded),
    ('profile', 'پروفایل', '', Icons.person_rounded),
    ('syllabus', 'مسیر کتاب‌ها', 'فصل‌ها و پیشرفت', Icons.auto_stories_rounded),
  ];
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    const englishNames = [
      'Statistics dashboard',
      'Calendar',
      'Study timer',
      'Study league',
      'Projects',
      'Study rooms',
      'Templates',
      'Trash',
      'Curriculum & resources',
      'University directory',
      'Discussion forum',
      'Focus mode',
      'Place reminders',
      'Smart alarm',
      'Cycle tracker',
      'Profile',
      'Books & chapters',
    ];
    const englishDescriptions = [
      'Stats and progress',
      'Jalali dates',
      'Record study time',
      'Study progress',
      'Project planning',
      'Group study',
      'Task templates',
      'Restore deleted items',
      'Iranian books & portals',
      'Directory and favorites',
      'Chat and groups',
      'Full focus',
      'Location reminders',
      'Math challenge alarm',
      'Cycle tracking',
      '',
      'Chapters & progress',
    ];
    final showCycle = isCycleTrackerAllowed(
      profilePreference(ref, 'profile.gender'),
    );
    final groups = <({String fa, String en, Color color, List<int> indices})>[
      (
        fa: 'مطالعه و برنامه‌ریزی',
        en: 'Study & planning',
        color: primary,
        indices: const [0, 1, 2, 4, 6, 16],
      ),
      (
        fa: 'منابع و دانشگاه',
        en: 'Curriculum & universities',
        color: dark ? AppColors.blue : const Color(0xFF1D4ED8),
        indices: const [8, 9],
      ),
      (
        fa: 'همراهان و رقابت',
        en: 'Community & league',
        color: dark ? AppColors.purple : const Color(0xFF6D28D9),
        indices: const [3, 5, 10],
      ),
      (
        fa: 'ابزارهای هوشمند و شخصی',
        en: 'Smart & personal tools',
        color: dark ? AppColors.amber : const Color(0xFFB45309),
        indices: showCycle
            ? const [11, 13, 12, 14, 15, 7]
            : const [11, 13, 12, 15, 7],
      ),
    ];
    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            english ? 'All your tools, together' : 'همه ابزارها، یک‌جا',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 5),
          Text(
            english
                ? 'Everything for a better day.'
                : 'هر چیزی که برای ساختن یک روز بهتر لازم داری.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          InkWell(
            key: const Key('more-quests-card'),
            onTap: () => onSelect('quests'),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color.alphaBlend(
                      primary.withValues(alpha: dark ? .24 : .12),
                      Theme.of(context).bottomSheetTheme.backgroundColor ??
                          Theme.of(context).colorScheme.surface,
                    ).withValues(alpha: dark ? .92 : .95),
                    Color.alphaBlend(
                      AppColors.purpleOf(
                        context,
                      ).withValues(alpha: dark ? .24 : .10),
                      Theme.of(context).bottomSheetTheme.backgroundColor ??
                          Theme.of(context).colorScheme.surface,
                    ).withValues(alpha: dark ? .92 : .95),
                  ],
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.purpleOf(context).withValues(alpha: .36),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.purpleOf(context).withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.emoji_events_rounded,
                      color: AppColors.purpleOf(context),
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english
                              ? 'Quests & daily habits'
                              : 'مأموریت‌ها و عادت‌های روزانه',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          english
                              ? 'Daily & weekly goals, XP rewards and 7-day streaks'
                              : 'اهداف روزانه و هفتگی، امتیاز تجربه و زنجیره ۷ روزه',
                          style: TextStyle(color: muted, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: muted, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          for (final group in groups) ...[
            SectionTitle(english ? group.en : group.fa),
            LayoutBuilder(
              builder: (context, constraints) {
                final count = group.indices.length;
                final maxCols = constraints.maxWidth >= 1100 && count == 5
                    ? 5
                    : (constraints.maxWidth >= 900
                          ? 4
                          : (constraints.maxWidth >= 600 ? 3 : 2));
                final cols = count < maxCols ? count : maxCols;
                final textExtra =
                    (MediaQuery.textScalerOf(context).scale(12) - 12).clamp(
                      0.0,
                      20.0,
                    );
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: group.indices.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 9,
                    mainAxisSpacing: 9,
                    mainAxisExtent: 124 + textExtra * 3.2,
                  ),
                  itemBuilder: (context, pos) {
                    final index = group.indices[pos];
                    final item = items[index];
                    return InkWell(
                      onTap: () => onSelect(item.$1),
                      borderRadius: BorderRadius.circular(18),
                      child: Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: group.color.withValues(alpha: .14),
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: group.color.withValues(alpha: .22),
                                ),
                              ),
                              child: Icon(
                                item.$4,
                                color: group.color,
                                size: 19,
                              ),
                            ),
                            const Spacer(),
                            Tooltip(
                              message: english ? englishNames[index] : item.$2,
                              child: Text(
                                english ? englishNames[index] : item.$2,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            if ((english
                                    ? englishDescriptions[index]
                                    : item.$3)
                                .isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                english
                                    ? englishDescriptions[index]
                                    : item.$3,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: muted, fontSize: 10.5),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class FeaturePage extends ConsumerWidget {
  const FeaturePage({required this.feature, super.key});
  final String feature;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(onlineBackendProvider) != null) {
      final collection = {
        'league': 'scores',
        'studyRoom': 'rooms',
        'chat': 'messages',
      }[feature];
      if (collection != null) return CloudHubPage(mode: collection);
    }
    return switch (feature) {
      'dashboard' => const DashboardPage(),
      'quests' => const QuestsAndHabitsPage(),
      'calendar' => const JalaliCalendarPage(),
      'weeklyMap' => const WeeklyMapPage(),
      'syllabus' => const SyllabusPage(),
      'projects' => const ProjectsPage(),
      'trash' => const TrashPage(),
      'smartAlarm' => const AlarmsPage(),
      'focus' => const FocusModePage(),
      'profile' => const ProfilePage(),
      'account' => const AccountPage(),
      'studyTimer' => const StudyTimerPage(),
      'league' => const LeaguePage(),
      'studyRoom' => const StudyRoomsPage(),
      'templates' => const TemplatesPage(),
      'resources' => const ResourcesPage(),
      'uniRanking' => const UniversityDirectoryPage(),
      'chat' => const LocalChatPage(),
      'location' => const PlaceRemindersPage(),
      'period' => const CycleTrackerPage(),
      _ => const SizedBox.shrink(),
    };
  }
}

final _allStudySessionsProvider = StreamProvider<List<StudySession>>((ref) {
  final db = ref.watch(databaseProvider);
  return (db.select(
    db.studySessions,
  )..orderBy([(row) => OrderingTerm.desc(row.startedAt)])).watch();
});

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final sessions = ref.watch(_allStudySessionsProvider);
    final english = ref.watch(languageProvider);
    final cloudUser = ref.watch(cloudUserProvider).asData?.value;
    final userName = profilePreference(
      ref,
      'profile.name',
      cloudUser?.name.isNotEmpty == true
          ? cloudUser!.name
          : (english ? 'Rahyar Learner' : 'کاربر راهیار'),
    );
    final userGrade = profilePreference(ref, 'profile.grade');
    final userSubject = profilePreference(ref, 'profile.subject');
    final userAvatar = profilePreference(ref, 'profile.avatar');
    final userPhoto = profilePreference(ref, 'profile.photoPath');

    return PageFrame(
      child: tasks.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            const Text('خواندن آمار ممکن نشد. دوباره تلاش کن.'),
        data: (items) => sessions.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => const Text('خواندن جلسه‌های مطالعه ممکن نشد.'),
          data: (history) {
            final done = items.where((task) => task.completed).length;
            final minutes = history.fold<int>(
              0,
              (sum, item) => sum + item.durationMinutes,
            );
            final snapshot = ref.watch(unifiedXpSnapshotProvider);
            final xp = snapshot.totalXp;
            final level = snapshot.level;
            final levelTitle = snapshot.levelTitle(english: english);
            final primary = Theme.of(context).colorScheme.primary;
            final purple = AppColors.purpleOf(context);
            final muted = AppColors.mutedOf(context);
            final streak = snapshot.streakStats.currentStreak;
            final streakStats = snapshot.streakStats;
            final peak = <int, int>{};
            for (final session in history) {
              peak.update(
                session.startedAt.hour,
                (v) => v + session.durationMinutes,
                ifAbsent: () => session.durationMinutes,
              );
            }
            final hours = peak.keys.toList()
              ..sort((a, b) => peak[b]!.compareTo(peak[a]!));
            final dark = Theme.of(context).brightness == Brightness.dark;
            final heroBase =
                Theme.of(context).bottomSheetTheme.backgroundColor ??
                Theme.of(context).colorScheme.surface;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  key: const Key('dashboard-profile-hero'),
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color.alphaBlend(
                          primary.withValues(alpha: dark ? .24 : .12),
                          heroBase,
                        ).withValues(alpha: dark ? .94 : .96),
                        Color.alphaBlend(
                          purple.withValues(alpha: dark ? .20 : .10),
                          heroBase,
                        ).withValues(alpha: dark ? .94 : .96),
                      ],
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                    ),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: primary.withValues(alpha: .36)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ProfileAvatar(
                            avatar: userAvatar,
                            photoPath: userPhoto,
                            radius: 26,
                          ),
                          const SizedBox(width: 12),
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
                                const SizedBox(height: 3),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (userGrade.isNotEmpty ||
                                        userSubject.isNotEmpty)
                                      MiniCapsuleBadge(
                                        label: [
                                          if (userGrade.isNotEmpty)
                                            educationGradeLabel(
                                              userGrade,
                                              english: english,
                                            ),
                                          if (userSubject.isNotEmpty)
                                            userSubject,
                                        ].join(' · '),
                                        color: primary,
                                        icon: Icons.school_rounded,
                                      ),
                                    MiniCapsuleBadge(
                                      label:
                                          '${snapshot.pet.displayName(english: english)} · ${snapshot.pet.stage.label(english: english)}',
                                      color: purple,
                                      icon: Icons.pets_rounded,
                                    ),
                                    const DDayBadge(),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              snapshot.isMaxLevel
                                  ? (english
                                        ? '$levelTitle · Max'
                                        : '$levelTitle · حداکثر')
                                  : levelTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                                color: primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              snapshot.isMaxLevel
                                  ? (english ? '100%' : '۱۰۰٪')
                                  : (english
                                        ? '${formatXpNumber(snapshot.currentLevelXp, english: true)}/${formatXpNumber(snapshot.nextLevelXp, english: true)} XP (${snapshot.levelPercent}%)'
                                        : '${formatXpNumber(snapshot.currentLevelXp)}/${formatXpNumber(snapshot.nextLevelXp)} امتیاز (${faDigits(snapshot.levelPercent)}٪)'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: snapshot.levelProgress,
                          minHeight: 7,
                          color: primary,
                          backgroundColor: primary.withValues(alpha: .16),
                        ),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        key: const Key('dashboard-open-xp-rules'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => showXpRulesSheet(context, ref),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: dark ? .14 : .08),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: primary.withValues(alpha: .26),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.rule_rounded, size: 15, color: primary),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Fixed XP rules & 8-level ladder'
                                      : 'قوانین ثابت امتیازدهی و ۸ سطح',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: primary,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 17,
                                color: primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  english ? 'Your progress' : 'رشدت را ببین',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.textScrimOf(context),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    english
                        ? 'Calculated from your saved activity.'
                        : 'همه آمار از کارها و جلسه‌های واقعی تو محاسبه می‌شود.',
                    style: TextStyle(
                      color: AppColors.mutedOf(context),
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    StatCard(
                      label: english ? 'Experience' : 'امتیاز تجربه',
                      value: faDigits(xp),
                      countValue: xp,
                      countFormatter: (v) => english ? '$v' : faDigits(v),
                      icon: Icons.bolt_rounded,
                      color: AppColors.amberOf(context),
                    ),
                    const SizedBox(width: 8),
                    StatCard(
                      label: english
                          ? 'Level (1–$kMaxXpLevel)'
                          : 'سطح (از ${faDigits(kMaxXpLevel)})',
                      value: faDigits(level),
                      countValue: level,
                      countFormatter: (v) => english ? '$v' : faDigits(v),
                      icon: Icons.military_tech_rounded,
                      color: AppColors.purpleOf(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    StatCard(
                      label: english ? 'Completed tasks' : 'کار تکمیل‌شده',
                      value: faDigits(done),
                      countValue: done,
                      countFormatter: (v) => english ? '$v' : faDigits(v),
                      icon: Icons.check_circle_outline,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    StatCard(
                      label: english ? 'Study minutes' : 'دقیقه مطالعه',
                      value: faDigits(minutes),
                      countValue: minutes,
                      countFormatter: (v) => english ? '$v' : faDigits(v),
                      icon: Icons.schedule,
                      color: AppColors.blueOf(context),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                InfoTile(
                  icon: Icons.local_fire_department_outlined,
                  title: english
                      ? '$streak day streak'
                      : '${faDigits(streak)} روز پیوستگی',
                  subtitle: english
                      ? (streakStats.nextMilestoneDays != null
                            ? 'Streak bonus: +${streakStats.totalStreakXp} XP · Next milestone: ${streakStats.nextMilestoneDays}d (+${streakStats.nextMilestoneXp} XP)'
                            : 'All streak milestones unlocked (+${streakStats.totalStreakXp} XP).')
                      : (streakStats.nextMilestoneDays != null
                            ? 'پاداش استریک: ${faDigits(streakStats.totalStreakXp)} امتیاز · نقطه عطف بعدی: ${faDigits(streakStats.nextMilestoneDays!)} روز (${faDigits(streakStats.nextMilestoneXp!)} امتیاز)'
                            : 'همه نقاط عطف استریک فعال شده‌اند (${faDigits(streakStats.totalStreakXp)} امتیاز).'),
                  color: AppColors.amberOf(context),
                ),
                const SizedBox(height: 12),
                StudyAnalyticsWidget(sessions: history, tasks: items),
                const SizedBox(height: 12),
                InfoTile(
                  icon: Icons.wb_sunny_outlined,
                  title: english ? 'Peak study hour' : 'ساعت اوج مطالعه',
                  subtitle: hours.isEmpty
                      ? (english
                            ? 'Save a study session to see this insight.'
                            : 'بعد از اولین جلسهٔ مطالعه نمایش داده می‌شود.')
                      : english
                      ? '${hours.first.toString().padLeft(2, '0')}:00 · ${peak[hours.first]!} min'
                      : '${faDigits(hours.first.toString().padLeft(2, '0'))}:۰۰ · ${faDigits(peak[hours.first]!)} دقیقه',
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => openFeaturePage(context, ref, 'quests'),
                  borderRadius: BorderRadius.circular(18),
                  child: InfoTile(
                    icon: Icons.emoji_events_rounded,
                    title: english
                        ? 'Daily & weekly quests'
                        : 'مأموریت‌های روزانه و هفتگی',
                    subtitle: english
                        ? 'Tap to view quest progress, XP rewards and habit streaks.'
                        : 'برای دیدن پیشرفت مأموریت‌ها، پاداش امتیاز و زنجیره عادت‌ها ضربه بزن.',
                    color: AppColors.purpleOf(context),
                  ),
                ),
                InkWell(
                  key: const Key('dashboard-open-weekly-map'),
                  onTap: () => openFeaturePage(context, ref, 'weeklyMap'),
                  borderRadius: BorderRadius.circular(18),
                  child: InfoTile(
                    icon: Icons.view_week_rounded,
                    title: english ? 'Weekly study map' : 'نقشه هفتگی مطالعه',
                    subtitle: english
                        ? 'View your recurring weekly schedule and day exceptions.'
                        : 'مشاهده جدول هفتگی، برنامه‌های تکرارشونده و استثناهای روزانه.',
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                SectionTitle(english ? 'Daily habits' : 'عادت‌های روزانه'),
                const _HabitsPanel(),
                const SizedBox(height: 84),
              ],
            );
          },
        ),
      ),
    );
  }
}

typedef QuestItem = ({
  String id,
  String title,
  String subtitle,
  int current,
  int target,
  int xp,
  IconData icon,
  Color color,
  bool completed,
});

List<Map<String, dynamic>> _parseHabitRows(List<AppPreference> prefs) {
  for (final pref in prefs) {
    if (pref.key == 'tools.habits') {
      try {
        return (jsonDecode(pref.value) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {
        return const [];
      }
    }
  }
  return const [];
}

List<QuestItem> computeDailyQuests({
  required List<Task> tasks,
  required List<StudySession> sessions,
  required List<AppPreference> prefs,
  bool english = false,
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final todayIso =
      '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

  final completedToday = tasks.where((t) {
    final c = t.completedAt;
    return t.completed &&
        c != null &&
        c.year == today.year &&
        c.month == today.month &&
        c.day == today.day;
  }).length;

  final studyMinutesToday = sessions
      .where(
        (s) =>
            s.startedAt.year == today.year &&
            s.startedAt.month == today.month &&
            s.startedAt.day == today.day,
      )
      .fold<int>(0, (sum, s) => sum + s.durationMinutes);

  final habits = _parseHabitRows(prefs);
  final habitsDoneToday = habits.where((row) {
    final days = (row['days'] as List? ?? []).map((d) => d.toString()).toSet();
    return days.contains(todayIso);
  }).length;
  final habitTarget = habits.length >= 3 ? 3 : 1;

  return [
    (
      id: 'daily_tasks',
      title: english ? 'Task finisher' : 'پیشروی روزانه',
      subtitle: english
          ? 'Complete 3 tasks today'
          : 'امروز ۳ کار را تکمیل کن',
      current: completedToday,
      target: 3,
      xp: XpRules.dailyTasksQuest,
      icon: Icons.task_alt_rounded,
      color: const Color(0xFF10B981),
      completed: completedToday >= 3,
    ),
    (
      id: 'daily_study',
      title: english ? 'Deep focus' : 'تمرکز مطالعه',
      subtitle: english
          ? 'Log 45 study minutes today'
          : 'امروز ۴۵ دقیقه مطالعه ثبت کن',
      current: studyMinutesToday,
      target: 45,
      xp: XpRules.dailyStudyQuest,
      icon: Icons.school_rounded,
      color: const Color(0xFF3B82F6),
      completed: studyMinutesToday >= 45,
    ),
    (
      id: 'daily_habits',
      title: english ? 'Habit keeper' : 'پایداری عادت',
      subtitle: english
          ? 'Complete $habitTarget daily habit${habitTarget > 1 ? 's' : ''}'
          : 'امروز ${faDigits(habitTarget)} عادت روزانه را انجام بده',
      current: habitsDoneToday,
      target: habitTarget,
      xp: XpRules.dailyHabitsQuest,
      icon: Icons.local_fire_department_rounded,
      color: const Color(0xFFF59E0B),
      completed: habitsDoneToday >= habitTarget,
    ),
  ];
}

List<QuestItem> computeWeeklyQuests({
  required List<Task> tasks,
  required List<StudySession> sessions,
  required List<Note> notes,
  bool english = false,
  DateTime? nowOverride,
}) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final weekStart = today.subtract(const Duration(days: 6));

  final completedWeek = tasks.where((t) {
    final c = t.completedAt;
    if (!t.completed || c == null) return false;
    final day = DateTime(c.year, c.month, c.day);
    return !day.isBefore(weekStart) && !day.isAfter(today);
  }).length;

  final studyMinutesWeek = sessions
      .where((s) {
        final day = DateTime(
          s.startedAt.year,
          s.startedAt.month,
          s.startedAt.day,
        );
        return !day.isBefore(weekStart) && !day.isAfter(today);
      })
      .fold<int>(0, (sum, s) => sum + s.durationMinutes);

  final notesWeek = notes.where((n) {
    final day = DateTime(n.updatedAt.year, n.updatedAt.month, n.updatedAt.day);
    return !day.isBefore(weekStart) && !day.isAfter(today);
  }).length;

  return [
    (
      id: 'weekly_tasks',
      title: english ? 'Weekly momentum' : 'شتاب هفتگی',
      subtitle: english
          ? 'Complete 12 tasks in 7 days'
          : 'در ۷ روز اخیر ۱۲ کار را تکمیل کن',
      current: completedWeek,
      target: 12,
      xp: XpRules.weeklyTasksQuest,
      icon: Icons.bolt_rounded,
      color: const Color(0xFF8B5CF6),
      completed: completedWeek >= 12,
    ),
    (
      id: 'weekly_study',
      title: english ? 'Study marathon' : 'ماراتن مطالعه',
      subtitle: english
          ? 'Log 300 study minutes this week'
          : 'این هفته ۳۰۰ دقیقه مطالعه ثبت کن',
      current: studyMinutesWeek,
      target: 300,
      xp: XpRules.weeklyStudyQuest,
      icon: Icons.timer_rounded,
      color: const Color(0xFF06B6D4),
      completed: studyMinutesWeek >= 300,
    ),
    (
      id: 'weekly_notes',
      title: english ? 'Knowledge builder' : 'یادداشت‌برداری فعال',
      subtitle: english
          ? 'Write or update 2 notes this week'
          : 'این هفته ۲ یادداشت بنویس یا ویرایش کن',
      current: notesWeek,
      target: 2,
      xp: XpRules.weeklyNotesQuest,
      icon: Icons.edit_note_rounded,
      color: const Color(0xFFEC4899),
      completed: notesWeek >= 2,
    ),
  ];
}

class QuestsAndHabitsPage extends ConsumerWidget {
  const QuestsAndHabitsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final tasks = ref.watch(tasksProvider).asData?.value ?? const <Task>[];
    final sessions =
        ref.watch(_allStudySessionsProvider).asData?.value ??
        const <StudySession>[];
    final notes = ref.watch(notesProvider).asData?.value ?? const <Note>[];
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? const <AppPreference>[];

    final daily = computeDailyQuests(
      tasks: tasks,
      sessions: sessions,
      prefs: prefs,
      english: english,
    );
    final weekly = computeWeeklyQuests(
      tasks: tasks,
      sessions: sessions,
      notes: notes,
      english: english,
    );
    final completedDailyIds = [
      for (final q in daily)
        if (q.completed) q.id,
    ];
    final completedWeeklyIds = [
      for (final q in weekly)
        if (q.completed) q.id,
    ];
    if (completedDailyIds.isNotEmpty || completedWeeklyIds.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(
          recordCompletedSystemQuests(
            ref.read(databaseProvider),
            dailyCompletedIds: completedDailyIds,
            weeklyCompletedIds: completedWeeklyIds,
          ),
        );
      });
    }
    final customRows = _toolRecords(ref, 'tools.customQuests');
    final customQuests = customRows.map((row) {
      final target = ((row['target'] as num?)?.toInt() ?? 1).clamp(1, 999);
      final current = ((row['current'] as num?)?.toInt() ?? 0).clamp(0, 999);
      // Fixed unified reward — legacy manual `row['xp']` is intentionally ignored.
      final completed = current >= target || row['completed'] == true;
      return (
        raw: row,
        quest: (
          id: '${row['id'] ?? ''}',
          title: '${row['title'] ?? ''}',
          subtitle: '${row['subtitle'] ?? ''}'.isNotEmpty
              ? '${row['subtitle']}'
              : (english ? 'Custom personal quest' : 'مأموریت شخصی'),
          current: current,
          target: target,
          xp: XpRules.personalQuestCompleted,
          icon: resolveIconByKey(row['icon'] as String?, fallback: Icons.star_rounded),
          color: resolveColorByHex(row['color'] as String?),
          completed: completed,
        ),
      );
    }).toList();

    final allQuests = [
      ...daily,
      ...weekly,
      ...customQuests.map((e) => e.quest),
    ];
    final doneCount = allQuests.where((q) => q.completed).length;
    final earnedXp = allQuests
        .where((q) => q.completed)
        .fold<int>(0, (sum, q) => sum + q.xp);
    final purple = AppColors.purpleOf(context);
    final muted = AppColors.mutedOf(context);
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;

    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color.alphaBlend(
                    purple.withValues(alpha: dark ? .24 : .14),
                    scheme.surface,
                  ),
                  Color.alphaBlend(
                    scheme.primary.withValues(alpha: dark ? .16 : .08),
                    scheme.surface,
                  ),
                ],
                begin: AlignmentDirectional.topStart,
                end: AlignmentDirectional.bottomEnd,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: purple.withValues(alpha: dark ? .40 : .28),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: purple.withValues(alpha: .18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.emoji_events_rounded,
                    color: purple,
                    size: 25,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        english
                            ? 'Quests & daily habits'
                            : 'مأموریت‌ها و عادت‌های روزانه',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        english
                            ? '$doneCount of ${allQuests.length} quests completed'
                            : '${faDigits(doneCount)} از ${faDigits(allQuests.length)} مأموریت تکمیل شد',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: MiniCapsuleBadge(
                    label: english ? '+$earnedXp XP' : '+${faDigits(earnedXp)} XP',
                    color: AppColors.amberOf(context),
                    icon: Icons.bolt_rounded,
                  ),
                ),
              ],
            ),
          ),
          SectionTitle(
            english ? 'Personal quests' : 'مأموریت‌های شخصی',
          ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('add-custom-quest'),
              onPressed: () => _openCustomQuestSheet(context, ref, customRows),
              style: OutlinedButton.styleFrom(
                backgroundColor: scheme.surface,
                foregroundColor: scheme.primary,
                side: BorderSide(
                  color: scheme.primary.withValues(alpha: dark ? .55 : .42),
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                english ? 'Create personal quest' : 'ساخت مأموریت شخصی',
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('quests-open-xp-rules'),
              onPressed: () => showXpRulesSheet(context, ref),
              style: OutlinedButton.styleFrom(
                backgroundColor: scheme.surface,
                foregroundColor: scheme.primary,
                side: BorderSide(
                  color: scheme.primary.withValues(alpha: dark ? .50 : .38),
                ),
              ),
              icon: const Icon(Icons.rule_rounded, size: 17),
              label: Text(
                english
                    ? 'View fixed XP rules & 8 levels'
                    : 'مشاهده قوانین ثابت امتیازدهی و ۸ سطح',
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (customQuests.isEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.textScrimOf(context),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                english
                    ? 'Create your own quests with custom icons and colors. Every completed quest grants a fixed +${XpRules.personalQuestCompleted} XP.'
                    : 'مأموریت‌های شخصی خودت را با نماد و رنگ دلخواه بساز. پاداش هر مأموریت ثابت و ${faDigits(XpRules.personalQuestCompleted)} امتیاز است.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            )
          else
            for (final entry in customQuests)
              _CustomQuestCard(
                quest: entry.quest,
                english: english,
                onIncrement: () async {
                  final next = (entry.quest.current + 1).clamp(
                    0,
                    entry.quest.target,
                  );
                  final isDone = next >= entry.quest.target;
                  await _saveToolRecords(
                    ref,
                    'tools.customQuests',
                    customRows.map((r) {
                      if (r['id'] != entry.quest.id) return r;
                      final updated = Map<String, dynamic>.from(r)
                        ..remove('xp')
                        ..['current'] = next
                        ..['completed'] = isDone;
                      if (isDone) {
                        updated['completedAt'] ??= isoDateKey(DateTime.now());
                      }
                      return updated;
                    }).toList(),
                  );
                },
                onEdit: () => _openCustomQuestSheet(
                  context,
                  ref,
                  customRows,
                  existing: entry.raw,
                ),
                onDelete: () async {
                  await _saveToolRecords(
                    ref,
                    'tools.customQuests',
                    customRows
                        .where((r) => r['id'] != entry.quest.id)
                        .toList(),
                  );
                },
              ),
          SectionTitle(english ? 'Daily quests' : 'مأموریت‌های امروز'),
          for (final quest in daily)
            _QuestCard(quest: quest, english: english),
          SectionTitle(english ? 'Weekly quests' : 'مأموریت‌های هفته'),
          for (final quest in weekly)
            _QuestCard(quest: quest, english: english),
          SectionTitle(english ? 'Daily habits' : 'عادت‌های روزانه'),
          const _HabitsPanel(),
        ],
      ),
    );
  }

  static Future<void> _openCustomQuestSheet(
    BuildContext context,
    WidgetRef ref,
    List<Map<String, dynamic>> rows, {
    Map<String, dynamic>? existing,
  }) async {
    final english = ref.read(languageProvider);
    final titleCtrl = TextEditingController(
      text: '${existing?['title'] ?? ''}',
    );
    final subCtrl = TextEditingController(
      text: '${existing?['subtitle'] ?? ''}',
    );
    final targetCtrl = TextEditingController(
      text: '${existing?['target'] ?? 3}',
    );
    var iconKey = '${existing?['icon'] ?? 'rocket'}';
    var colorHex = '${existing?['color'] ?? '#6366F1'}';
    final formKey = GlobalKey<FormState>();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _DialogControllers(
        controllers: [titleCtrl, subCtrl, targetCtrl],
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
              ),
              decoration: BoxDecoration(
                color:
                    Theme.of(ctx).bottomSheetTheme.backgroundColor ??
                    Theme.of(ctx).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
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
                        color: Theme.of(ctx).dividerColor,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              existing == null
                                  ? (english
                                        ? 'New personal quest'
                                        : 'مأموریت شخصی جدید')
                                  : (english
                                        ? 'Edit personal quest'
                                        : 'ویرایش مأموریت شخصی'),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx, false),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                        child: Form(
                          key: formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextFormField(
                                key: const Key('custom-quest-title'),
                                controller: titleCtrl,
                                maxLength: 60,
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Quest title'
                                      : 'عنوان مأموریت',
                                ),
                                validator: (v) =>
                                    v == null || v.trim().isEmpty
                                    ? (english
                                          ? 'Enter a title'
                                          : 'عنوان را وارد کن')
                                    : null,
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: subCtrl,
                                maxLength: 100,
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Description (optional)'
                                      : 'توضیح کوتاه (اختیاری)',
                                ),
                              ),
                              const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        key: const Key('custom-quest-target'),
                                        controller: targetCtrl,
                                        keyboardType: TextInputType.number,
                                        decoration: InputDecoration(
                                          labelText: english
                                              ? 'Target count'
                                              : 'تعداد هدف',
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Container(
                                        key: const Key('custom-quest-fixed-xp'),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 14,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.amberOf(
                                            ctx,
                                          ).withValues(alpha: .12),
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(
                                            color: AppColors.amberOf(
                                              ctx,
                                            ).withValues(alpha: .35),
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.lock_outline_rounded,
                                              size: 16,
                                              color: AppColors.amberOf(ctx),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Directionality(
                                                textDirection: TextDirection.ltr,
                                                child: Text(
                                                  english
                                                      ? '+${XpRules.personalQuestCompleted} XP'
                                                      : '+${faDigits(XpRules.personalQuestCompleted)} XP',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 12.5,
                                                    color: AppColors.amberOf(ctx),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  english
                                      ? 'XP reward is fixed by Rahyar rules (max ${XpRules.maxPersonalQuestsPerDay}/day).'
                                      : 'پاداش مأموریت طبق قانون واحد راهیار ثابت است (حداکثر ${faDigits(XpRules.maxPersonalQuestsPerDay)} مورد در روز).',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.mutedOf(ctx),
                                  ),
                                ),
                              const SizedBox(height: 14),
                              IconColorPickerInline(
                                selectedIconKey: iconKey,
                                selectedColorHex: colorHex,
                                english: english,
                                onIconSelected: (k) =>
                                    setSheet(() => iconKey = k),
                                onColorSelected: (c) =>
                                    setSheet(() => colorHex = c),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('custom-quest-save'),
                          onPressed: () {
                            if (!formKey.currentState!.validate()) return;
                            Navigator.pop(sheetCtx, true);
                          },
                          child: Text(english ? 'Save quest' : 'ذخیره مأموریت'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (saved != true) return;
    final target =
        (int.tryParse(normalizeEmailCode(targetCtrl.text.trim())) ?? 3).clamp(
          1,
          999,
        );
    final current = ((existing?['current'] as num?)?.toInt() ?? 0).clamp(
      0,
      target,
    );
    final completed = current >= target;
    final payload = {
      'id': existing?['id'] ?? const Uuid().v4(),
      'title': titleCtrl.text.trim(),
      'subtitle': subCtrl.text.trim(),
      'target': target,
      'current': current,
      'icon': iconKey,
      'color': colorHex,
      'completed': completed,
      if (completed)
        'completedAt': existing?['completedAt'] ?? isoDateKey(DateTime.now()),
    };

    final nextRows = existing == null
        ? [...rows, payload]
        : rows.map((r) => r['id'] == existing['id'] ? payload : r).toList();
    await _saveToolRecords(ref, 'tools.customQuests', nextRows);
  }
}

class _CustomQuestCard extends StatelessWidget {
  const _CustomQuestCard({
    required this.quest,
    required this.english,
    required this.onIncrement,
    required this.onEdit,
    required this.onDelete,
  });

  final QuestItem quest;
  final bool english;
  final VoidCallback onIncrement;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final progress = (quest.current / quest.target).clamp(0.0, 1.0);
    final muted = AppColors.mutedOf(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: quest.completed
              ? quest.color.withValues(alpha: .5)
              : Theme.of(context).dividerColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: quest.color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(quest.icon, color: quest.color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quest.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      quest.subtitle,
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Directionality(
                textDirection: quest.completed
                    ? Directionality.of(context)
                    : TextDirection.ltr,
                child: MiniCapsuleBadge(
                  label: quest.completed
                      ? (english ? 'Done' : 'تکمیل شد')
                      : '+${english ? quest.xp : faDigits(quest.xp)} XP',
                  color: quest.completed
                      ? quest.color
                      : AppColors.amberOf(context),
                  icon: quest.completed
                      ? Icons.check_circle_rounded
                      : Icons.bolt_rounded,
                ),
              ),
              IconButton(
                tooltip: english ? 'Edit' : 'ویرایش',
                onPressed: onEdit,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.edit_outlined, size: 17, color: muted),
              ),
              IconButton(
                tooltip: english ? 'Delete' : 'حذف',
                onPressed: onDelete,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline, size: 17, color: muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    color: quest.color,
                    backgroundColor: quest.color.withValues(alpha: .14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                english
                    ? '${quest.current}/${quest.target}'
                    : '${faDigits(quest.current)}/${faDigits(quest.target)}',
                style: TextStyle(
                  color: quest.completed ? quest.color : muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              if (!quest.completed)
                FilledButton.tonal(
                  key: Key('custom-quest-inc-${quest.id}'),
                  onPressed: onIncrement,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: const Text('+1'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuestCard extends StatelessWidget {
  const _QuestCard({required this.quest, required this.english});
  final QuestItem quest;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final progress = (quest.current / quest.target).clamp(0.0, 1.0);
    final muted = AppColors.mutedOf(context);
    final clampedCurrent = quest.current > quest.target
        ? quest.target
        : quest.current;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: quest.completed
              ? quest.color.withValues(alpha: .45)
              : Theme.of(context).dividerColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: quest.color.withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(quest.icon, color: quest.color, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      quest.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      quest.subtitle,
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Directionality(
                textDirection: quest.completed
                    ? Directionality.of(context)
                    : TextDirection.ltr,
                child: MiniCapsuleBadge(
                  label: quest.completed
                      ? (english ? 'Done' : 'تکمیل شد')
                      : '+${english ? quest.xp : faDigits(quest.xp)} XP',
                  color: quest.completed
                      ? quest.color
                      : AppColors.amberOf(context),
                  icon: quest.completed
                      ? Icons.check_circle_rounded
                      : Icons.bolt_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    color: quest.color,
                    backgroundColor: quest.color.withValues(alpha: .14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                english
                    ? '$clampedCurrent/${quest.target}'
                    : '${faDigits(clampedCurrent)}/${faDigits(quest.target)}',
                style: TextStyle(
                  color: quest.completed ? quest.color : muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class JalaliCalendarPage extends ConsumerStatefulWidget {
  const JalaliCalendarPage({super.key});
  @override
  ConsumerState<JalaliCalendarPage> createState() => _JalaliCalendarPageState();
}

class _JalaliCalendarPageState extends ConsumerState<JalaliCalendarPage> {
  Jalali month = Jalali.now(), selected = Jalali.now();

  DailySchedule? _resolveHiveSchedule({
    required DateTime date,
    required String dateIso,
    required List<DailySchedule> allSchedules,
  }) {
    for (final schedule in allSchedules) {
      if (schedule.id == dateIso) return schedule;
    }
    return findRecurringScheduleTemplate(
      allSchedules,
      date,
      jalaliDayIndex(date),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    final red = AppColors.redOf(context);
    final muted = AppColors.mutedOf(context);
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? const <AppPreference>[];
    final weeklySlots = parseWeeklySlots(prefs);
    final weeklyExceptions = parseWeeklyExceptions(prefs);
    final hiveRepo = ref.watch(konkoorRepositoryProvider).asData?.value;
    final hiveSchedules =
        ref.watch(allSchedulesProvider).asData?.value ??
        const <DailySchedule>[];
    final hiveBlockExceptions =
        ref.watch(plannerBlockExceptionsProvider).asData?.value ??
        const <String, Map<String, String>>{};

    final first = month.copy(day: 1).toDateTime(),
        offset = (first.weekday + 1) % 7,
        length = month.monthLength;
    final selectedDate = DailySchedule.normalizeDate(selected.toDateTime());
    final selectedIso = weeklyDateIso(selectedDate);
    final selectedDayIdx = jalaliDayIndex(selectedDate);
    final hiveSelectedSchedule = hiveRepo == null
        ? null
        : _resolveHiveSchedule(
            date: selectedDate,
            dateIso: selectedIso,
            allSchedules: hiveSchedules,
          );
    final useHiveForSelected =
        hiveSelectedSchedule != null &&
        (hiveSelectedSchedule.id == selectedIso ||
            hiveSelectedSchedule.blocks.isNotEmpty);
    final hiveDayException =
        hiveSelectedSchedule != null &&
            hiveSelectedSchedule.id == selectedIso &&
            hiveSelectedSchedule.isHoliday
        ? hiveSelectedSchedule.exceptionReason
        : null;
    final daySlots = weeklySlots
        .where((s) => s.dayIndex == selectedDayIdx)
        .toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
    final legacyDayException = weeklyExceptions
        .where((e) => e.date == selectedIso && e.slotId == null)
        .firstOrNull;
    final activeDayExceptionReason =
        hiveDayException ?? legacyDayException?.reason;
    final hasDayException =
        hiveDayException != null || legacyDayException != null;

    final selectedHiveBlocks = hiveSelectedSchedule?.blocks.toList() ?? [];
    selectedHiveBlocks.sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    final selectedBlockExceptions =
        hiveBlockExceptions[selectedIso] ?? const <String, String>{};

    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            key: const Key('calendar-open-weekly-map'),
            onTap: () => openFeaturePage(context, ref, 'weeklyMap'),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: primary.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: primary.withValues(alpha: .28)),
              ),
              child: Row(
                children: [
                  Icon(Icons.view_week_rounded, color: primary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      english
                          ? 'Open Weekly Study Map'
                          : 'باز کردن نقشه هفتگی برنامه',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: primary),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              IconButton(
                tooltip: english ? 'Previous month' : 'ماه قبل',
                onPressed: () => setState(() => month = month.addMonths(-1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  formatJalaliMonthYear(month, english: english),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              IconButton(
                tooltip: english ? 'Next month' : 'ماه بعد',
                onPressed: () => setState(() => month = month.addMonths(1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: Theme.of(context).dividerColor),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: (english
                          ? ['Sa', 'Su', 'Mo', 'Tu', 'We', 'Th', 'Fr']
                          : ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'])
                      .map(
                        (value) => Text(
                          value,
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: length + offset,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisExtent: 46,
                  ),
                  itemBuilder: (context, index) {
                    if (index < offset) return const SizedBox.shrink();
                    final day = index - offset + 1,
                        value = month.copy(day: day),
                        active =
                            value.year == selected.year &&
                            value.month == selected.month &&
                            value.day == selected.day;
                    final dayDate = DailySchedule.normalizeDate(
                      value.toDateTime(),
                    );
                    final dayIso = weeklyDateIso(dayDate);
                    final hiveScheduleForDay = hiveRepo == null
                        ? null
                        : hiveSchedules
                              .where((s) => s.id == dayIso)
                              .firstOrNull;
                    final hasHiveEx =
                        (hiveScheduleForDay?.isHoliday ?? false) ||
                        (hiveBlockExceptions[dayIso]?.isNotEmpty ?? false);
                    final hasEx =
                        hasHiveEx ||
                        weeklyExceptions.any((e) => e.date == dayIso);
                    return InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => setState(() => selected = value),
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active ? primary : null,
                            shape: BoxShape.circle,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                english ? '$day' : faDigits(day),
                                style: TextStyle(
                                  fontWeight: active
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: active
                                      ? onPrimary
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              if (hasEx)
                                Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.only(top: 1),
                                  decoration: BoxDecoration(
                                    color: active ? onPrimary : red,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          SectionTitle(
            english ? 'Weekly schedule' : 'برنامه نقشه هفتگی این روز',
            action: hasDayException
                ? (english ? 'Remove exception' : 'حذف استثنا')
                : (english ? '+ Exception' : '+ ثبت استثنا'),
            onTap: () async {
              final reason = english
                  ? 'Day off / exception'
                  : 'کلاس تعطیل است / استثنا';
              if (hiveRepo != null) {
                final existing = hiveRepo.getSchedule(selectedIso);
                final base =
                    existing ??
                    (hiveSelectedSchedule != null
                        ? DailySchedule(
                            id: selectedIso,
                            date: selectedDate,
                            dynamicColumns: hiveSelectedSchedule.dynamicColumns
                                .isNotEmpty
                                ? hiveSelectedSchedule.dynamicColumns
                                : hiveRepo.getEffectiveDefaultColumns(),
                            blocks: hiveSelectedSchedule.blocks
                                .map((b) => b.copyWith(isCompleted: false))
                                .toList(),
                            repeatWeekly: false,
                          )
                        : DailySchedule(
                            id: selectedIso,
                            date: selectedDate,
                            dynamicColumns:
                                hiveRepo.getEffectiveDefaultColumns(),
                          ));
                await hiveRepo.upsertSchedule(
                  base.copyWith(
                    isHoliday: !hasDayException,
                    exceptionReason: hasDayException ? '' : reason,
                  ),
                );
              }
              if (!mounted) return;
              if (hasDayException) {
                await saveWeeklyExceptions(
                  ref,
                  weeklyExceptions
                      .where(
                        (e) => !(e.date == selectedIso && e.slotId == null),
                      )
                      .toList(),
                );
              } else {
                await saveWeeklyExceptions(ref, [
                  ...weeklyExceptions,
                  WeeklyException(
                    id: const Uuid().v4(),
                    date: selectedIso,
                    reason: reason,
                  ),
                ]);
              }
            },
          ),
          if (hasDayException)
            InfoTile(
              icon: Icons.event_busy_rounded,
              title: english
                  ? 'Day exception active'
                  : 'استثنا برای این روز فعال است',
              subtitle: (activeDayExceptionReason ?? '').isEmpty
                  ? (english ? 'Day off / exception' : 'استثنای روز')
                  : activeDayExceptionReason!,
              color: red,
            ),
          if (useHiveForSelected && selectedHiveBlocks.isNotEmpty)
            Column(
              children: selectedHiveBlocks.map((block) {
                final blockExReason = selectedBlockExceptions[block.id];
                final blockEx = hasDayException || blockExReason != null;
                final blockColor = blockEx
                    ? red
                    : resolveColorByHex(block.colorHex);
                final blockIcon = resolveIconByKey(block.iconKey);
                final isFullDay =
                    block.startMinutes == 0 && block.endMinutes >= 1440;
                final timeLabel = isFullDay
                    ? (english ? 'Full day' : 'تمام روز')
                    : (english
                          ? '${block.startTime}–${block.endTime}'
                          : '${faDigits(block.startTime)}–${faDigits(block.endTime)}');
                return InfoTile(
                  icon: blockIcon,
                  title: blockEx
                      ? '${block.subjectTitle} (${english ? 'Exception' : 'استثنا'})'
                      : block.subjectTitle,
                  subtitle: blockExReason != null && blockExReason.isNotEmpty
                      ? '$timeLabel · $blockExReason'
                      : timeLabel,
                  color: blockColor,
                );
              }).toList(),
            )
          else if (daySlots.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                english
                    ? 'No weekly map slots for this weekday.'
                    : 'برنامه ثابتی در نقشه هفتگی برای این روز ثبت نشده.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            )
          else
            Column(
              children: daySlots.map((slot) {
                final slotEx =
                    hasDayException ||
                    weeklyExceptions.any(
                      (e) => e.date == selectedIso && e.slotId == slot.id,
                    );
                final slotColor = slotEx ? red : resolveColorByHex(slot.color);
                final slotIcon = resolveIconByKey(slot.icon);
                return InfoTile(
                  icon: slotIcon,
                  title: slotEx
                      ? '${slot.title} (${english ? 'Exception' : 'استثنا'})'
                      : slot.title,
                  subtitle: slot.slotType == 'fullDay'
                      ? (english ? 'Full day' : 'تمام روز')
                      : slot.slotType == 'routine'
                      ? (english ? 'Daily routine' : 'روتین روزانه')
                      : (english
                            ? '${slot.startTime}–${slot.endTime}'
                            : '${faDigits(slot.startTime)}–${faDigits(slot.endTime)}'),
                  color: slotColor,
                );
              }).toList(),
            ),
          SectionTitle(
            english ? 'Tasks for selected day' : 'برنامه انتخاب‌شده',
            action: english ? '+ New task' : '+ کار جدید',
            onTap: () => _calendarTask(context),
          ),
          ref
              .watch(tasksProvider)
              .when(
                data: (tasks) {
                  final day = selected.toDateTime();
                  final list = tasks
                      .where(
                        (task) =>
                            task.dueAt != null &&
                            task.dueAt!.year == day.year &&
                            task.dueAt!.month == day.month &&
                            task.dueAt!.day == day.day,
                      )
                      .toList();
                  return list.isEmpty
                      ? Text(
                          english
                              ? 'No tasks scheduled for this day.'
                              : 'برای این روز کاری ثبت نشده.',
                          style: TextStyle(
                            color: AppColors.mutedOf(context),
                            fontSize: 12,
                          ),
                        )
                      : Column(
                          children: list
                              .map(
                                (task) => InfoTile(
                                  icon: Icons.check_circle_outline_rounded,
                                  title: task.title,
                                  subtitle: task.completed
                                      ? (english ? 'Completed' : 'تکمیل‌شده')
                                      : formatClock(task.dueAt!),
                                  color: primary,
                                ),
                              )
                              .toList(),
                        );
                },
                error: (error, _) => Text('$error'),
                loading: () => LinearProgressIndicator(color: primary),
              ),
        ],
      ),
    );
  }

  Future<void> _calendarTask(BuildContext context) async {
    final english = ref.read(languageProvider);
    final values = await _toolForm(
      context,
      title: english
          ? 'New task for ${formatJalali(selected.toDateTime())}'
          : 'کار جدید برای ${formatJalali(selected.toDateTime())}',
      fields: english
          ? [('title', 'Task title'), ('description', 'Notes')]
          : [('title', 'عنوان کار'), ('description', 'توضیحات')],
    );
    if (values == null || !mounted) return;
    final db = ref.read(databaseProvider);
    final id = const Uuid().v4();
    await db
        .into(db.tasks)
        .insert(
          TasksCompanion.insert(
            id: id,
            title: values['title']!,
            description: Value(values['description']!),
            dueAt: Value(selected.toDateTime().add(const Duration(hours: 9))),
            createdAt: DateTime.now(),
          ),
        );
    final task = await (db.select(
      db.tasks,
    )..where((t) => t.id.equals(id))).getSingle();
    final reminder = await TaskReminders.sync(task, requestPermission: true);
    if (context.mounted &&
        {
          ReminderResult.failed,
          ReminderResult.permissionDenied,
        }.contains(reminder)) {
      _toolNotice(
        context,
        'کار ثبت شد، اما مجوز یا زمان‌بندی یادآوری فعال نیست.',
      );
    }
  }
}

const _projectColorPresets = <String>[
  '#10B981',
  '#3B82F6',
  '#8B5CF6',
  '#F59E0B',
  '#EF4444',
  '#EC4899',
  '#06B6D4',
];

Color _parseProjectColor(String hex, Color fallback) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    if (value != null) return Color(value);
  } else if (cleaned.length == 8) {
    final value = int.tryParse(cleaned, radix: 16);
    if (value != null) return Color(value);
  }
  return fallback;
}

typedef _ProjectMilestone = ({String id, String title, bool done});
typedef _ProjectMeta = ({String status, List<_ProjectMilestone> milestones});

_ProjectMeta _parseProjectMeta(List<AppPreference> prefs, String projectId) {
  final key = 'project.meta:$projectId';
  for (final pref in prefs) {
    if (pref.key == key && pref.value.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(pref.value) as Map<String, dynamic>;
        final status = '${decoded['status'] ?? 'planning'}';
        final rawList = decoded['milestones'] as List? ?? const [];
        final milestones = rawList
            .whereType<Map>()
            .map(
              (m) => (
                id: '${m['id'] ?? ''}',
                title: '${m['title'] ?? ''}',
                done: m['done'] == true,
              ),
            )
            .where((m) => m.title.trim().isNotEmpty)
            .toList();
        return (status: status, milestones: milestones);
      } catch (_) {
        return (status: 'planning', milestones: const <_ProjectMilestone>[]);
      }
    }
  }
  return (status: 'planning', milestones: const <_ProjectMilestone>[]);
}

Future<void> _saveProjectMeta(
  WidgetRef ref,
  String projectId,
  _ProjectMeta meta,
) async {
  await ref
      .read(databaseProvider)
      .savePreference(
        'project.meta:$projectId',
        jsonEncode({
          'status': meta.status,
          'milestones': meta.milestones
              .map((m) => {'id': m.id, 'title': m.title, 'done': m.done})
              .toList(),
        }),
      );
}

String _projectStatusLabel(String status, {bool english = false}) => switch (status) {
  'in_progress' => english ? 'In progress' : 'در حال انجام',
  'completed' => english ? 'Completed' : 'تکمیل‌شده',
  _ => english ? 'Planning' : 'برنامه‌ریزی',
};

class ProjectsPage extends ConsumerWidget {
  const ProjectsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final tasks = ref.watch(tasksProvider).asData?.value ?? const <Task>[];
    final sessions =
        ref.watch(_allStudySessionsProvider).asData?.value ??
        const <StudySession>[];
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? const <AppPreference>[];
    final taskConfigs = <String, TaskConfigData>{
      for (final t in tasks) t.id: parseTaskConfig(prefs, t.id),
    };
    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            english ? 'Your projects' : 'پروژه‌های تو',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
          ),
          const SizedBox(height: 5),
          Text(
            english
                ? 'Break big goals into trackable milestones.'
                : 'کارهای بزرگ را به مسیرهای کوچک و قابل پیگیری تبدیل کن.',
            style: TextStyle(color: AppColors.mutedOf(context), fontSize: 12),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('add-project'),
              onPressed: () => _edit(context, ref),
              icon: const Icon(Icons.add),
              label: Text(english ? 'New project' : 'پروژه جدید'),
            ),
          ),
          const SizedBox(height: 12),
          ref
              .watch(projectsProvider)
              .when(
                data: (items) => items.isEmpty
                    ? EmptyState(
                        icon: Icons.folder_open,
                        title: english
                            ? 'No projects yet'
                            : 'پروژه‌ای نساخته‌ای',
                        subtitle: english
                            ? 'Create a project for each goal.'
                            : 'برای هر هدفی یک پروژه بساز.',
                        action: english ? 'New project' : 'پروژه جدید',
                        onTap: () => _edit(context, ref),
                      )
                    : Column(
                        children: items.map((item) {
                          final linked = tasks.where((t) {
                            final cfg = taskConfigs[t.id];
                            if (cfg?.projectId != null) {
                              return cfg!.projectId == item.id;
                            }
                            return t.category == item.name;
                          }).toList();
                          final completedCount = linked
                              .where((t) => t.completed)
                              .length;
                          final meta = _parseProjectMeta(prefs, item.id);
                          final nameLower = item.name.trim().toLowerCase();
                          final linkedCats = linked
                              .map((t) => t.category.trim().toLowerCase())
                              .toSet();
                          final studyMinutes = sessions
                              .where((s) {
                                final sub = s.subject.trim().toLowerCase();
                                return sub == nameLower ||
                                    linkedCats.contains(sub);
                              })
                              .fold<int>(0, (sum, s) => sum + s.durationMinutes);

                          return _ProjectTile(
                            project: item,
                            totalTasks: linked.length,
                            completedTasks: completedCount,
                            status: meta.status,
                            totalMilestones: meta.milestones.length,
                            completedMilestones: meta.milestones
                                .where((m) => m.done)
                                .length,
                            studyMinutes: studyMinutes,
                            english: english,
                            onTap: () => _openDetail(
                              context,
                              ref,
                              item,
                              linkedTasks: linked,
                              studyMinutes: studyMinutes,
                            ),
                            onDelete: () => ref
                                .read(databaseProvider)
                                .softDeleteProject(item.id),
                          );
                        }).toList(),
                      ),
                error: (error, _) => Text('$error'),
                loading: () => CircularProgressIndicator(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
        ],
      ),
    );
  }

  static Future<void> _openDetail(
    BuildContext context,
    WidgetRef ref,
    Project project, {
    required List<Task> linkedTasks,
    required int studyMinutes,
  }) async {
    final milestoneCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _DialogControllers(
        controllers: [milestoneCtrl],
        child: Consumer(
          builder: (ctx, modalRef, _) {
            final english = modalRef.watch(languageProvider);
            final prefs =
                modalRef.watch(preferencesProvider).asData?.value ??
                const <AppPreference>[];
            final meta = _parseProjectMeta(prefs, project.id);
            final accent = _parseProjectColor(
              project.color,
              Theme.of(ctx).colorScheme.primary,
            );
            final muted = AppColors.mutedOf(ctx);
            final doneMilestones = meta.milestones.where((m) => m.done).length;
            final progress = meta.milestones.isEmpty
                ? 0.0
                : doneMilestones / meta.milestones.length;

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
                ),
                child: Material(
                  color: Theme.of(ctx).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(26),
                  ),
                  clipBehavior: Clip.antiAlias,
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
                          color: Theme.of(ctx).dividerColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: .15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.folder_copy_rounded,
                                color: accent,
                                size: 19,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                project.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              key: const Key('project-detail-edit'),
                              tooltip: english ? 'Edit project' : 'ویرایش پروژه',
                              onPressed: () {
                                Navigator.pop(sheetCtx);
                                _edit(context, ref, project);
                              },
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetCtx),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (project.description.trim().isNotEmpty) ...[
                                Text(
                                  project.description,
                                  style: TextStyle(color: muted, fontSize: 12.5),
                                ),
                                const SizedBox(height: 12),
                              ],
                              Text(
                                english ? 'Status' : 'وضعیت پروژه',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final st in const [
                                    'planning',
                                    'in_progress',
                                    'completed',
                                  ])
                                    ChoiceChip(
                                      key: Key('project-status-$st'),
                                      label: Text(
                                        _projectStatusLabel(
                                          st,
                                          english: english,
                                        ),
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                      selected: meta.status == st,
                                      onSelected: (_) => _saveProjectMeta(
                                        modalRef,
                                        project.id,
                                        (
                                          status: st,
                                          milestones: meta.milestones,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: InfoTile(
                                      icon: Icons.schedule_rounded,
                                      title: english
                                          ? '$studyMinutes min'
                                          : '${faDigits(studyMinutes)} دقیقه',
                                      subtitle: english
                                          ? 'Linked study time'
                                          : 'زمان مطالعه مرتبط',
                                      color: accent,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: InfoTile(
                                      icon: Icons.checklist_rounded,
                                      title: english
                                          ? '${linkedTasks.where((t) => t.completed).length}/${linkedTasks.length}'
                                          : '${faDigits(linkedTasks.where((t) => t.completed).length)}/${faDigits(linkedTasks.length)}',
                                      subtitle: english
                                          ? 'Linked tasks'
                                          : 'کارهای مرتبط',
                                      color: AppColors.blueOf(ctx),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text(
                                    english
                                        ? 'Milestones'
                                        : 'گام‌ها و زیرکارهای پروژه',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    english
                                        ? '$doneMilestones/${meta.milestones.length}'
                                        : '${faDigits(doneMilestones)}/${faDigits(meta.milestones.length)}',
                                    style: TextStyle(
                                      color: accent,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 6,
                                  color: accent,
                                  backgroundColor: accent.withValues(alpha: .14),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      key: const Key('project-milestone-input'),
                                      controller: milestoneCtrl,
                                      decoration: InputDecoration(
                                        isDense: true,
                                        hintText: english
                                            ? 'Add milestone...'
                                            : 'افزودن گام جدید...',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    key: const Key('project-milestone-add'),
                                    onPressed: () async {
                                      final title = milestoneCtrl.text.trim();
                                      if (title.isEmpty) return;
                                      milestoneCtrl.clear();
                                      await _saveProjectMeta(
                                        modalRef,
                                        project.id,
                                        (
                                          status: meta.status,
                                          milestones: [
                                            ...meta.milestones,
                                            (
                                              id: const Uuid().v4(),
                                              title: title,
                                              done: false,
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                    child: Text(english ? 'Add' : 'افزودن'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              if (meta.milestones.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  child: Text(
                                    english
                                        ? 'No milestones yet. Add one above!'
                                        : 'هنوز گامی ثبت نشده؛ از بالا اضافه کن.',
                                    style: TextStyle(color: muted, fontSize: 12),
                                  ),
                                )
                              else
                                for (final m in meta.milestones)
                                  CheckboxListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    value: m.done,
                                    activeColor: accent,
                                    title: Text(
                                      m.title,
                                      style: TextStyle(
                                        fontSize: 13,
                                        decoration: m.done
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: m.done ? muted : null,
                                      ),
                                    ),
                                    secondary: IconButton(
                                      tooltip: english
                                          ? 'Delete milestone'
                                          : 'حذف گام',
                                      onPressed: () async {
                                        final confirmed = await _toolConfirm(
                                          ctx,
                                          english
                                              ? 'Delete this milestone?'
                                              : 'این گام حذف شود؟',
                                          english: english,
                                        );
                                        if (!confirmed || !ctx.mounted) return;
                                        await _saveProjectMeta(
                                          modalRef,
                                          project.id,
                                          (
                                            status: meta.status,
                                            milestones: meta.milestones
                                                .where((item) => item.id != m.id)
                                                .toList(),
                                          ),
                                        );
                                      },
                                      icon: Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                        color: muted,
                                      ),
                                    ),
                                    onChanged: (val) => _saveProjectMeta(
                                      modalRef,
                                      project.id,
                                      (
                                        status: meta.status,
                                        milestones: meta.milestones
                                            .map(
                                              (item) => item.id == m.id
                                                  ? (
                                                      id: item.id,
                                                      title: item.title,
                                                      done: val == true,
                                                    )
                                                  : item,
                                            )
                                            .toList(),
                                      ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ),
            );
          },
        ),
      ),
    );
  }

  static Future<void> _edit(
    BuildContext context,
    WidgetRef ref, [
    Project? existing,
  ]) async {
    final english = ref.read(languageProvider);
    final name = TextEditingController(text: existing?.name ?? ''),
        description = TextEditingController(text: existing?.description ?? '');
    var selectedColor = existing?.color ?? _projectColorPresets.first;
    DateTime? deadline = existing?.deadline;
    var templateMilestones = const <String>[];
    final formKey = GlobalKey<FormState>();
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _DialogControllers(
        controllers: [name, description],
        child: StatefulBuilder(
          builder: (context, setSheet) {
            final muted = AppColors.mutedOf(context);
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.85,
                ),
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(26),
                  ),
                  clipBehavior: Clip.antiAlias,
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
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                existing == null
                                    ? (english ? 'New project' : 'پروژه جدید')
                                    : (english
                                          ? 'Edit project'
                                          : 'ویرایش پروژه'),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  Navigator.pop(sheetContext, false),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                          child: Form(
                            key: formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (existing == null) ...[
                                  Text(
                                    english ? 'Quick templates' : 'الگوهای آماده',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: muted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      for (final tpl in [
                                        (
                                          key: 'exam',
                                          label: english
                                              ? 'Exam Review'
                                              : 'جمع‌بندی آزمون',
                                          desc: english
                                              ? 'Review summaries, timed tests, and error analysis.'
                                              : 'مرور خلاصه‌ها، تست زمان‌دار و تحلیل آزمون.',
                                          color: '#6366F1',
                                          milestones: english
                                              ? [
                                                  'Review key notes',
                                                  'Timed practice test',
                                                  'Analyze mistakes',
                                                ]
                                              : [
                                                  'مرور خلاصه‌ها',
                                                  'تست زمان‌دار',
                                                  'تحلیل آزمون',
                                                ],
                                        ),
                                        (
                                          key: 'course',
                                          label: english
                                              ? 'Course Project'
                                              : 'پروژه درسی',
                                          desc: english
                                              ? 'Research, build, and finalize deliverable.'
                                              : 'جمع‌آوری منابع، اجرا و بازبینی نهایی.',
                                          color: '#10B981',
                                          milestones: english
                                              ? [
                                                  'Gather references',
                                                  'Draft & build',
                                                  'Final review',
                                                ]
                                              : [
                                                  'جمع‌آوری منابع',
                                                  'اجرا و تدوین',
                                                  'بازبینی نهایی',
                                                ],
                                        ),
                                        (
                                          key: 'book',
                                          label: english
                                              ? 'Book Study'
                                              : 'مطالعه کتاب',
                                          desc: english
                                              ? 'Read chapters and summarize key takeaways.'
                                              : 'مطالعه فصل‌ها و خلاصه‌نویسی نکات مهم.',
                                          color: '#F59E0B',
                                          milestones: english
                                              ? [
                                                  'First chapters',
                                                  'Summarize highlights',
                                                  'Final recap',
                                                ]
                                              : [
                                                  'فصل‌های اول تا سوم',
                                                  'خلاصه‌نویسی نکات',
                                                  'مرور پایانی',
                                                ],
                                        ),
                                      ])
                                        ActionChip(
                                          key: Key('project-template-${tpl.key}'),
                                          avatar: const Icon(
                                            Icons.auto_awesome_rounded,
                                            size: 15,
                                          ),
                                          label: Text(
                                            tpl.label,
                                            style: const TextStyle(fontSize: 11.5),
                                          ),
                                          onPressed: () => setSheet(() {
                                            name.text = tpl.label;
                                            description.text = tpl.desc;
                                            selectedColor = tpl.color;
                                            templateMilestones = tpl.milestones;
                                          }),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                TextFormField(
                                  key: const Key('project-name'),
                                  controller: name,
                                  maxLength: 80,
                                  decoration: InputDecoration(
                                    labelText: english
                                        ? 'Project name'
                                        : 'نام پروژه',
                                  ),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                      ? (english
                                            ? 'Enter a project name.'
                                            : 'نام پروژه را وارد کن.')
                                      : null,
                                ),
                                const SizedBox(height: 10),
                                TextFormField(
                                  key: const Key('project-description'),
                                  controller: description,
                                  minLines: 2,
                                  maxLines: 4,
                                  maxLength: 500,
                                  decoration: InputDecoration(
                                    labelText: english
                                        ? 'Description'
                                        : 'توضیحات',
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  english ? 'Color' : 'رنگ پروژه',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: _projectColorPresets.map((hex) {
                                    final color = _parseProjectColor(
                                      hex,
                                      Theme.of(context).colorScheme.primary,
                                    );
                                    final selected = selectedColor == hex;
                                    return InkWell(
                                      onTap: () => setSheet(
                                        () => selectedColor = hex,
                                      ),
                                      borderRadius: BorderRadius.circular(20),
                                      child: Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: color,
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: selected
                                                ? Theme.of(
                                                    context,
                                                  ).colorScheme.onSurface
                                                : Colors.transparent,
                                            width: 2.5,
                                          ),
                                        ),
                                        child: selected
                                            ? Icon(
                                                Icons.check_rounded,
                                                size: 17,
                                                color: AppColors.onColor(color),
                                              )
                                            : null,
                                      ),
                                    );
                                  }).toList(),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  english ? 'Deadline (Jalali)' : 'مهلت پروژه',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    OutlinedButton.icon(
                                      key: const Key('project-deadline-picker'),
                                      onPressed: () async {
                                        final picked = await pickJalaliTaskDate(
                                          context,
                                          initial: deadline,
                                          english: english,
                                        );
                                        if (picked != null && context.mounted) {
                                          setSheet(() => deadline = picked);
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.calendar_month_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        deadline == null
                                            ? (english
                                                  ? 'Choose Jalali deadline'
                                                  : 'انتخاب تاریخ شمسی')
                                            : formatJalali(deadline!),
                                      ),
                                    ),
                                    if (deadline != null)
                                      IconButton(
                                        tooltip: english
                                            ? 'Clear deadline'
                                            : 'حذف مهلت',
                                        onPressed: () =>
                                            setSheet(() => deadline = null),
                                        icon: const Icon(Icons.close_rounded),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                        child: Row(
                          children: [
                            TextButton(
                              onPressed: () =>
                                  Navigator.pop(sheetContext, false),
                              child: Text(english ? 'Cancel' : 'انصراف'),
                            ),
                            const Spacer(),
                            FilledButton.icon(
                              key: const Key('save-project'),
                              onPressed: () {
                                if (formKey.currentState!.validate()) {
                                  Navigator.pop(sheetContext, true);
                                }
                              },
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: Text(english ? 'Save' : 'ذخیره'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ),
            );
          },
        ),
      ),
    );
    final nameText = name.text.trim();
    final descriptionText = description.text.trim();
    if (saved == true) {
      final db = ref.read(databaseProvider);
      if (existing == null) {
        final newId = const Uuid().v4();
        await db
            .into(db.projects)
            .insert(
              ProjectsCompanion.insert(
                id: newId,
                name: nameText,
                description: Value(descriptionText),
                color: Value(selectedColor),
                deadline: Value(deadline),
              ),
            );
        if (templateMilestones.isNotEmpty) {
          await _saveProjectMeta(
            ref,
            newId,
            (
              status: 'planning',
              milestones: [
                for (final m in templateMilestones)
                  (id: const Uuid().v4(), title: m, done: false),
              ],
            ),
          );
        }
      } else {
        await (db.update(
          db.projects,
        )..where((p) => p.id.equals(existing.id))).write(
          ProjectsCompanion(
            name: Value(nameText),
            description: Value(descriptionText),
            color: Value(selectedColor),
            deadline: Value(deadline),
          ),
        );
      }
    }
  }
}

class TrashPage extends ConsumerWidget {
  const TrashPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageFrame(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'سطل زباله',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        Text(
          'آیتم‌های حذف‌شده را بازیابی کن.',
          style: TextStyle(color: AppColors.mutedOf(context), fontSize: 12),
        ),
        const SizedBox(height: 13),
        ref
            .watch(trashedTasksProvider)
            .when(
              data: (items) => Column(
                children: items
                    .map(
                      (item) => _TrashTile(
                        title: item.title,
                        type: 'کار',
                        onRestore: () async {
                          await ref.read(databaseProvider).restoreTask(item.id);
                          final result = await TaskReminders.sync(
                            item.copyWith(deletedAt: const Value(null)),
                            requestPermission: true,
                          );
                          if (context.mounted &&
                              {
                                ReminderResult.failed,
                                ReminderResult.permissionDenied,
                              }.contains(result)) {
                            _toolNotice(
                              context,
                              'کار بازیابی شد، اما یادآوری فعال نشد.',
                            );
                          }
                        },
                        onDelete: () => ref
                            .read(databaseProvider)
                            .deleteTaskPermanently(item.id),
                      ),
                    )
                    .toList(),
              ),
              error: (error, _) => Text('$error'),
              loading: () => const LinearProgressIndicator(),
            ),
        ref
            .watch(trashedNotesProvider)
            .when(
              data: (items) => Column(
                children: items
                    .map(
                      (item) => _TrashTile(
                        title: item.title,
                        type: 'یادداشت',
                        onRestore: () => _restoreNote(context, ref, item.id),
                        onDelete: () => ref
                            .read(databaseProvider)
                            .deleteNotePermanently(item.id),
                      ),
                    )
                    .toList(),
              ),
              error: (error, _) => Text('$error'),
              loading: () => const SizedBox.shrink(),
            ),
        ref
            .watch(trashedProjectsProvider)
            .when(
              data: (items) => Column(
                children: items
                    .map(
                      (item) => _TrashTile(
                        title: item.name,
                        type: 'پروژه',
                        onRestore: () =>
                            ref.read(databaseProvider).restoreProject(item.id),
                        onDelete: () => ref
                            .read(databaseProvider)
                            .deleteProjectPermanently(item.id),
                      ),
                    )
                    .toList(),
              ),
              error: (error, _) => Text('$error'),
              loading: () => const SizedBox.shrink(),
            ),
        const _ToolTrashPanel(),
      ],
    ),
  );
}

class _TrashTile extends StatelessWidget {
  const _TrashTile({
    required this.title,
    required this.type,
    required this.onRestore,
    required this.onDelete,
  });
  final String title, type;
  final VoidCallback onRestore, onDelete;
  @override
  Widget build(BuildContext context) {
    final muted = AppColors.mutedOf(context);
    final red = AppColors.redOf(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsetsDirectional.fromSTEB(13, 10, 6, 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: muted.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.delete_outline, color: muted, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? 'بدون عنوان' : title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(type, style: TextStyle(fontSize: 10.5, color: muted)),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(onPressed: onRestore, child: const Text('بازیابی')),
              IconButton(
                onPressed: onDelete,
                tooltip: 'حذف دائمی',
                icon: Icon(
                  Icons.delete_forever_outlined,
                  color: red,
                  size: 19,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProjectTile extends StatelessWidget {
  const _ProjectTile({
    required this.project,
    required this.onDelete,
    this.onTap,
    this.totalTasks = 0,
    this.completedTasks = 0,
    this.status = 'planning',
    this.totalMilestones = 0,
    this.completedMilestones = 0,
    this.studyMinutes = 0,
    this.english = false,
  });
  final Project project;
  final VoidCallback onDelete;
  final VoidCallback? onTap;
  final int totalTasks;
  final int completedTasks;
  final String status;
  final int totalMilestones;
  final int completedMilestones;
  final int studyMinutes;
  final bool english;

  String _deadlineLabel(DateTime deadline) {
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final target = DateTime.utc(deadline.year, deadline.month, deadline.day);
    final diff = target.difference(today).inDays;
    final dateStr = formatJalali(deadline, withYear: false);
    if (diff == 0) {
      return english ? '$dateStr · Today' : '$dateStr · امروز';
    }
    if (diff > 0) {
      return english
          ? '$dateStr · ${diff}d left'
          : '$dateStr · ${faDigits(diff)} روز مانده';
    }
    final overdueDays = -diff;
    return english
        ? '$dateStr · ${overdueDays}d overdue'
        : '$dateStr · ${faDigits(overdueDays)} روز گذشته';
  }

  @override
  Widget build(BuildContext context) {
    final accent = _parseProjectColor(
      project.color,
      Theme.of(context).colorScheme.primary,
    );
    final muted = AppColors.mutedOf(context);
    final progress = totalTasks == 0 ? 0.0 : completedTasks / totalTasks;
    final overdue =
        project.deadline != null &&
        DateTime(
          project.deadline!.year,
          project.deadline!.month,
          project.deadline!.day,
        ).isBefore(
          DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          ),
        );
    final combinedTotal = totalTasks + totalMilestones;
    final combinedDone = completedTasks + completedMilestones;
    final combinedRatio = combinedTotal == 0
        ? (status == 'completed' ? 1.0 : 0.0)
        : combinedDone / combinedTotal;
    final daysLeft = project.deadline == null
        ? null
        : DateTime.utc(
            project.deadline!.year,
            project.deadline!.month,
            project.deadline!.day,
          ).difference(
            DateTime.utc(
              DateTime.now().year,
              DateTime.now().month,
              DateTime.now().day,
            ),
          ).inDays;
    final (String healthLabel, Color healthColor, IconData healthIcon) =
        (overdue && status != 'completed')
        ? (
            english ? 'Overdue' : 'عقب‌افتاده',
            AppColors.redOf(context),
            Icons.warning_amber_rounded,
          )
        : (daysLeft != null &&
              daysLeft <= 3 &&
              combinedRatio < 0.7 &&
              status != 'completed')
        ? (
            english ? 'Needs focus' : 'نیازمند توجه',
            AppColors.amberOf(context),
            Icons.bolt_rounded,
          )
        : (
            english ? 'On track' : 'عالی',
            const Color(0xFF10B981),
            Icons.verified_rounded,
          );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: .32)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 5, color: accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: .15),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.folder_copy_rounded,
                                color: accent,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    project.name,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    project.description.isEmpty
                                        ? (english
                                              ? 'No description'
                                              : 'بدون توضیح')
                                        : project.description,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: muted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: onDelete,
                              tooltip: english
                                  ? 'Move to trash'
                                  : 'انتقال به سطل زباله',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: muted,
                                size: 19,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            MiniCapsuleBadge(
                              label: _projectStatusLabel(
                                status,
                                english: english,
                              ),
                              color: status == 'completed'
                                  ? Theme.of(context).colorScheme.primary
                                  : status == 'in_progress'
                                  ? AppColors.blueOf(context)
                                  : muted,
                              icon: Icons.flag_rounded,
                            ),
                            MiniCapsuleBadge(
                              label: healthLabel,
                              color: healthColor,
                              icon: healthIcon,
                            ),
                            MiniCapsuleBadge(
                              label: english
                                  ? '$completedTasks/$totalTasks tasks'
                                  : '${faDigits(completedTasks)}/${faDigits(totalTasks)} کار',
                              color: accent,
                              icon: Icons.checklist_rounded,
                            ),
                            if (totalMilestones > 0)
                              MiniCapsuleBadge(
                                label: english
                                    ? '$completedMilestones/$totalMilestones steps · +${completedMilestones * 50} XP'
                                    : '${faDigits(completedMilestones)}/${faDigits(totalMilestones)} گام · +${faDigits(completedMilestones * 50)} XP',
                                color: AppColors.purpleOf(context),
                                icon: Icons.linear_scale_rounded,
                              ),
                            if (studyMinutes > 0)
                              MiniCapsuleBadge(
                                label: english
                                    ? '${studyMinutes}m study'
                                    : '${faDigits(studyMinutes)} دقیقه مطالعه',
                                color: AppColors.blueOf(context),
                                icon: Icons.schedule_rounded,
                              ),
                            if (project.deadline != null)
                              MiniCapsuleBadge(
                                label: _deadlineLabel(project.deadline!),
                                color: overdue
                                    ? AppColors.redOf(context)
                                    : AppColors.amberOf(context),
                                icon: Icons.event_rounded,
                              ),
                          ],
                        ),
                        if (totalTasks > 0) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: progress,
                              minHeight: 5,
                              color: accent,
                              backgroundColor: accent.withValues(alpha: .15),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AlarmsPage extends ConsumerStatefulWidget {
  const AlarmsPage({super.key});
  @override
  ConsumerState<AlarmsPage> createState() => _AlarmsPageState();
}

class _AlarmsPageState extends ConsumerState<AlarmsPage> {
  static final Set<String> _handledInSession = <String>{};
  Timer? _alarmTimer;
  Timer? _challengeSoundLoop, _challengePlaybackCheck, _challengeCooldownTicker;
  bool _prompting = false, _checking = false;
  @override
  void initState() {
    super.initState();
    _alarmTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _checkAlarms(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAlarms());
  }

  @override
  void dispose() {
    _alarmTimer?.cancel();
    _challengeSoundLoop?.cancel();
    _challengePlaybackCheck?.cancel();
    _challengeCooldownTicker?.cancel();
    super.dispose();
  }

  Future<void> _checkAlarms() async {
    if (!mounted || _prompting || _checking) return;
    _checking = true;
    try {
      final pending = await PlatformServices.pendingAlarmId();
      final pendingIsTest =
          pending != null && await PlatformServices.isPendingAlarmTest();
      if (!mounted) return;
      final now = DateTime.now();
      final rows = ref
          .read(alarmsProvider)
          .maybeWhen(data: (rows) => rows, orElse: () => const <Alarm>[]);
      for (final alarm in rows) {
        final minuteKey =
            '${alarm.id}:${now.year}-${now.month}-${now.day}:${alarm.hour}:${alarm.minute}';
        if ((alarm.id == pending && !pendingIsTest) ||
            (alarm.enabled &&
                (alarm.hour == now.hour &&
                    alarm.minute == now.minute &&
                    !_handledInSession.contains(minuteKey)))) {
          _handledInSession.add(minuteKey);
          await _challenge(alarm);
          break;
        }
      }
    } finally {
      _checking = false;
    }
  }

  bool _easyOnly() {
    final user = ref.read(cloudUserProvider).asData?.value;
    var grade = (user?.profile.grade ?? '').trim();
    if (grade.isEmpty) {
      final prefs = ref
          .read(preferencesProvider)
          .maybeWhen(
            data: (rows) => rows,
            orElse: () => const <AppPreference>[],
          );
      final scopedKey = user == null
          ? 'profile.grade'
          : 'profile.grade:${user.id}';
      grade =
          prefs.where((r) => r.key == scopedKey).firstOrNull?.value.trim() ??
          '';
      if (grade.isEmpty && user == null) {
        grade =
            prefs
                .where((r) => r.key == 'profile.grade')
                .firstOrNull
                ?.value
                .trim() ??
            '';
      }
    }
    if (grade.isEmpty) grade = 'elementary';
    return {
      'elementary',
      '7',
      '8',
      '9',
      'ابتدایی',
      'هفتم',
      'هشتم',
      'نهم',
    }.contains(grade);
  }

  Future<void> _schedule(Alarm alarm, bool enabled) async {
    final db = ref.read(databaseProvider);
    try {
      final meta = await AlarmMeta.load(db, alarm.id);
      if (enabled) {
        if (PlatformServices.supportsBackgroundAlarms) {
          final permissions = await PlatformServices.requestAlarmPermissions();
          if (!permissions) {
            throw StateError('Alarm permissions were not granted.');
          }
          final scheduled = await PlatformServices.scheduleAlarm(
            alarm.id,
            alarm.hour,
            alarm.minute,
            alarm.label,
            vibrate: meta.vibrate,
            deleteAfterFiring: meta.deleteAfterFiring,
          );
          if (!scheduled) throw StateError('The alarm could not be scheduled.');
        }
      } else {
        if (PlatformServices.supportsBackgroundAlarms) {
          await PlatformServices.unscheduleAlarm(alarm.id);
        }
      }
      await (db.update(db.alarms)..where((r) => r.id.equals(alarm.id))).write(
        AlarmsCompanion(enabled: Value(enabled)),
      );
      _handledInSession.removeWhere((k) => k.startsWith('${alarm.id}:'));
    } catch (_) {
      if (mounted) {
        _toolNotice(
          context,
          'آلارم تغییر نکرد؛ مجوز اعلان و آلارم دقیق را بررسی کن و دوباره تلاش کن.',
        );
      }
    }
  }

  Future<void> _add() async {
    final db = ref.read(databaseProvider);
    final rows = await db.select(db.alarms).get();
    if (!mounted) return;
    if (rows.length >= 5) {
      _toolNotice(context, 'حداکثر پنج آلارم می‌توانی داشته باشی.');
      return;
    }
    final english = ref.read(languageProvider);
    final easyOnly = _easyOnly();
    final draftId = const Uuid().v4();
    final result = await showAlarmEditorSheet(
      context: context,
      alarmId: draftId,
      isNew: true,
      initialHour: 7,
      initialMinute: 0,
      initialLabel: english ? 'Morning alarm' : 'آلارم صبحگاهی',
      initialLevel: 'آسان',
      enabled: true,
      easyOnly: easyOnly,
      initialMeta: const AlarmMeta(),
      english: english,
    );
    if (result == null || !mounted) return;
    var inserted = false;
    try {
      if (PlatformServices.supportsBackgroundAlarms &&
          !await PlatformServices.requestAlarmPermissions()) {
        if (!mounted) return;
        await PlatformServices.resetAlarmSound(draftId);
        if (!mounted) return;
        _toolNotice(
          context,
          'مجوز اعلان، آلارم دقیق و نمایش تمام‌صفحه لازم است تا زنگ در پس‌زمینه اجرا شود.',
        );
        return;
      }
      await db.transaction(() async {
        await db
            .into(db.alarms)
            .insert(
              AlarmsCompanion.insert(
                id: draftId,
                label: result.label,
                hour: result.hour,
                minute: result.minute,
                challengeLevel: Value(result.challengeLevel),
              ),
            );
        await AlarmMeta.save(db, draftId, result.meta);
      });
      inserted = true;
      if (PlatformServices.supportsBackgroundAlarms) {
        final scheduled = await PlatformServices.scheduleAlarm(
          draftId,
          result.hour,
          result.minute,
          result.label,
          vibrate: result.meta.vibrate,
          deleteAfterFiring: result.meta.deleteAfterFiring,
        );
        if (!scheduled) throw StateError('The alarm could not be scheduled.');
      }
      if (mounted) {
        _toolNotice(
          context,
          PlatformServices.supportsBackgroundAlarms
              ? (result.meta.deleteAfterFiring
                    ? 'آلارم یکبار مصرف ذخیره و زمان‌بندی شد (پس از حل ریاضی حذف می‌شود).'
                    : 'آلارم روزانه ذخیره و زمان‌بندی شد.')
              : 'آلارم ذخیره شد؛ در این دستگاه فقط هنگام باز بودن برنامه بررسی می‌شود.',
        );
      }
    } catch (_) {
      if (inserted) {
        await db.transaction(() async {
          await (db.delete(db.alarms)..where((r) => r.id.equals(draftId))).go();
          await AlarmMeta.remove(db, draftId);
        });
      }
      await PlatformServices.cancelAlarm(draftId);
      if (mounted) {
        _toolNotice(
          context,
          'ذخیره یا زمان‌بندی آلارم ممکن نشد؛ مجوزهای دستگاه را بررسی کن.',
        );
      }
    }
  }

  Future<void> _edit(Alarm alarm, AlarmMeta currentMeta) async {
    final english = ref.read(languageProvider);
    final easyOnly = _easyOnly();
    final result = await showAlarmEditorSheet(
      context: context,
      alarmId: alarm.id,
      isNew: false,
      initialHour: alarm.hour,
      initialMinute: alarm.minute,
      initialLabel: alarm.label,
      initialLevel: alarm.challengeLevel,
      enabled: alarm.enabled,
      easyOnly: easyOnly,
      initialMeta: currentMeta,
      english: english,
    );
    if (result == null || !mounted) return;
    final db = ref.read(databaseProvider);
    try {
      await db.transaction(() async {
        await (db.update(db.alarms)..where((r) => r.id.equals(alarm.id))).write(
          AlarmsCompanion(
            label: Value(result.label),
            hour: Value(result.hour),
            minute: Value(result.minute),
            challengeLevel: Value(result.challengeLevel),
          ),
        );
        await AlarmMeta.save(db, alarm.id, result.meta);
      });
      _handledInSession.removeWhere((k) => k.startsWith('${alarm.id}:'));
      if (alarm.enabled && PlatformServices.supportsBackgroundAlarms) {
        final scheduled = await PlatformServices.scheduleAlarm(
          alarm.id,
          result.hour,
          result.minute,
          result.label,
          vibrate: result.meta.vibrate,
          deleteAfterFiring: result.meta.deleteAfterFiring,
        );
        if (!scheduled && mounted) {
          _toolNotice(
            context,
            'تغییرات ذخیره شد؛ برای زمان‌بندی مجدد مجوز آلارم دقیق را بررسی کن.',
          );
          return;
        }
      }
      if (mounted) {
        _toolNotice(context, 'تنظیمات آلارم به‌روزرسانی شد.');
      }
    } catch (_) {
      if (mounted) {
        _toolNotice(context, 'ذخیرهٔ تغییرات آلارم ممکن نشد.');
      }
    }
  }

  Future<void> _challenge(Alarm alarm, {bool test = false}) async {
    if (_prompting || !mounted) return;
    _prompting = true;
    final cooldownKey = 'alarmCooldown:${alarm.id}';
    String? cooldownDeadline;
    try {
      final db = ref.read(databaseProvider);
      final preference = await (db.select(
        db.appPreferences,
      )..where((p) => p.key.equals(cooldownKey))).getSingleOrNull();
      cooldownDeadline = preference?.value;
    } catch (_) {
      _prompting = false;
      if (mounted) {
        _toolNotice(context, 'خواندن وضعیت چالش ممکن نشد؛ دوباره تلاش کن.');
      }
      return;
    }
    if (!mounted) {
      _prompting = false;
      return;
    }
    final input = TextEditingController();
    final seed = DateTime.now().microsecondsSinceEpoch;
    final level = _easyOnly() ? 'آسان' : alarm.challengeLevel;
    final challenge = createAlarmChallenge(level, seed);
    final question = challenge.question;
    final answer = challenge.answer;
    var failures = alarm.wrongAttempts;
    var cooldown = remainingAlarmCooldown(cooldownDeadline, DateTime.now());
    String? error;
    String? playbackError;
    StateSetter? updateDialog;
    Future<void> ring() async {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }

    if (PlatformServices.supportsBackgroundAlarms) {
      if (!await PlatformServices.startAlarmChallenge(
        alarm.id,
        isTest: test,
      )) {
        playbackError =
            'زنگ آزمایشی شروع نشد؛ اگر زنگ دیگری در حال پخش است، اول آن را حل کن.';
      }
    } else {
      await ring();
    }
    final soundLoop = PlatformServices.supportsBackgroundAlarms
        ? null
        : Timer.periodic(const Duration(seconds: 30), (_) => ring());
    _challengeSoundLoop = soundLoop;
    final playbackCheck = PlatformServices.supportsBackgroundAlarms
        ? Timer.periodic(const Duration(seconds: 2), (_) async {
            final message = await PlatformServices.pendingAlarmError();
            if (message != null &&
                message.isNotEmpty &&
                message != playbackError) {
              playbackError = message;
              if (mounted) updateDialog?.call(() {});
            }
          })
        : null;
    _challengePlaybackCheck = playbackCheck;
    final cooldownTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (cooldown > 0) {
        final remaining = remainingAlarmCooldown(
          cooldownDeadline,
          DateTime.now(),
        );
        updateDialog?.call(
          () => cooldown = remaining < cooldown ? remaining : cooldown - 1,
        );
      }
    });
    _challengeCooldownTicker = cooldownTicker;
    bool? solved;
    try {
      if (!mounted) return;
      solved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _DialogControllers(
          controllers: [input],
          child: StatefulBuilder(
            builder: (ctx, update) {
              updateDialog = update;
              return PopScope(
              canPop: false,
              child: AlertDialog(
                title: Text(test ? 'آزمایش چالش بیداری' : 'وقت بیدار شدن است!'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.wb_sunny_outlined,
                        color: AppColors.amberOf(ctx),
                        size: 40,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        question,
                        key: const Key('alarm-question'),
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 23,
                          height: 1.7,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (playbackError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          'صدای زنگ: $playbackError',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.redOf(ctx),
                            fontSize: 12,
                          ),
                        ),
                      ],
                      if (level == 'آسان')
                        Text(
                          'راهنما: ضرب یعنی جمع چندباره؛ تقسیم، عکس ضرب است.',
                          style: TextStyle(
                            color: AppColors.mutedOf(ctx),
                            fontSize: 11,
                          ),
                        ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('alarm-answer'),
                        controller: input,
                        enabled: cooldown == 0,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'پاسخ',
                          errorText: error,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        cooldown > 0
                            ? 'پس از شش خطا، ${faDigits(cooldown)} ثانیه صبر کن؛ زنگ خاموش نشده است.'
                            : '${faDigits(failures)} پاسخ نادرست',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.mutedOf(ctx),
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                ),
                actions: [
                  FilledButton(
                    onPressed: cooldown > 0
                        ? null
                        : () async {
                            if (int.tryParse(_toolAscii(input.text.trim())) ==
                                answer) {
                              Navigator.pop(ctx, true);
                              return;
                            }
                            failures++;
                            update(() {
                              error = 'پاسخ درست نیست؛ دوباره تلاش کن.';
                              input.clear();
                              if (failures % 6 == 0) {
                                cooldown = 30;
                                cooldownDeadline = DateTime.now()
                                    .add(const Duration(seconds: 30))
                                    .toIso8601String();
                              }
                            });
                            final db = ref.read(databaseProvider);
                            try {
                              await db.transaction(() async {
                                await (db.update(
                                  db.alarms,
                                )..where((r) => r.id.equals(alarm.id))).write(
                                  AlarmsCompanion(
                                    wrongAttempts: Value(failures),
                                  ),
                                );
                                if (failures % 6 == 0) {
                                  await db.savePreference(
                                    cooldownKey,
                                    cooldownDeadline!,
                                  );
                                }
                              });
                            } catch (_) {
                              if (mounted) {
                                _toolNotice(
                                  context,
                                  'ثبت تعداد خطا ممکن نشد؛ چالش همچنان فعال است.',
                                );
                              }
                            }
                          },
                    key: const Key('alarm-answer-submit'),
                    child: const Text('بررسی پاسخ'),
                  ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    } finally {
      updateDialog = null;
      soundLoop?.cancel();
      playbackCheck?.cancel();
      cooldownTicker.cancel();
      _prompting = false;
    }
    if (solved == true) {
      final db = ref.read(databaseProvider);
      await db.savePreference(cooldownKey, '');
      if (!test) {
        await recordAlarmChallengeSolved(db, alarm.id);
      }
      final meta = await AlarmMeta.load(db, alarm.id);
      if (!test && meta.deleteAfterFiring) {
        await PlatformServices.cancelAlarm(alarm.id);
        _handledInSession.removeWhere((k) => k.startsWith('${alarm.id}:'));
        await db.transaction(() async {
          await (db.delete(db.alarms)..where((r) => r.id.equals(alarm.id))).go();
          await AlarmMeta.remove(db, alarm.id);
          await CloudSyncService.recordTombstone(db, 'alarms', alarm.id);
        });
        if (mounted) {
          _toolNotice(
            context,
            'آفرین! چالش حل شد و آلارم طبق تنظیمات حذف شد.',
          );
        }
      } else {
        await (db.update(db.alarms)..where((r) => r.id.equals(alarm.id))).write(
          const AlarmsCompanion(wrongAttempts: Value(0)),
        );
        await PlatformServices.stopAlarm(alarm.id);
        if (mounted) {
          _toolNotice(
            context,
            test ? 'آزمایش موفق بود.' : 'آفرین! زنگ خاموش شد.',
          );
        }
      }
    }
  }

  Future<void> _openAlarmSoundPicker(Alarm alarm, AlarmMeta meta) async {
    final english = ref.read(languageProvider);
    final selection = await showAlarmSoundPickerSheet(
      context: context,
      alarmId: alarm.id,
      currentMeta: meta,
      english: english,
    );
    if (selection == null || !mounted) return;
    final updated = selection.applyTo(meta);
    final db = ref.read(databaseProvider);
    await AlarmMeta.save(db, alarm.id, updated);
    if (mounted) {
      _toolNotice(
        context,
        updated.hasCustomTrim
            ? 'بازهٔ ${formatAlarmClipTime(updated.soundStartMs)} تا ${formatAlarmClipTime(updated.soundEndMs)} ذخیره شد.'
            : 'صدای «${updated.displaySoundTitle(english: english)}» ذخیره شد.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Watch account and preferences so _easyOnly() stays reactive when session resolves.
    ref.watch(cloudUserProvider);
    final prefsState = ref.watch(preferencesProvider);
    ref.listen<AsyncValue<List<Alarm>>>(alarmsProvider, (_, next) {
      if (next.hasValue) Future.microtask(_checkAlarms);
    });
    return PageFrame(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ToolHeading(
          _toolText(ref, 'بیدار شو!', 'Smart alarm'),
          _toolText(
            ref,
            'آلارم روزانه با چالش ریاضی و حداکثر پنج زنگ.',
            'Daily math-challenge alarms, up to five alarms.',
          ),
        ),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: prefsState.hasValue ? _add : null,
            icon: const Icon(Icons.add),
            label: const Text('آلارم جدید'),
          ),
        ),
        const SizedBox(height: 12),
        ref
            .watch(alarmsProvider)
            .when(
              loading: () => const CircularProgressIndicator(),
              error: (_, _) => const Text('خواندن آلارم‌ها ممکن نشد.'),
              data: (rows) => Column(
                children: [
                  if (rows.isEmpty)
                    InfoTile(
                      icon: Icons.alarm_add_outlined,
                      title: 'اولین آلارمت را بساز',
                      subtitle: 'دکمهٔ بالا را بزن و زمان و چالش را انتخاب کن.',
                      color: AppColors.amberOf(context),
                    ),
                  ...rows.map((alarm) {
                    final prefsList = prefsState.maybeWhen(
                      data: (p) => p,
                      orElse: () => const <AppPreference>[],
                    );
                    final meta = AlarmMeta.fromPreferences(prefsList, alarm.id);
                    final english = ref.read(languageProvider);
                    return _ToolPanel(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _edit(alarm, meta),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.alarm,
                                  color: AppColors.amberOf(context),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          '${faDigits(alarm.hour.toString().padLeft(2, '0'))}:${faDigits(alarm.minute.toString().padLeft(2, '0'))}',
                                          style: const TextStyle(
                                            fontSize: 25,
                                            fontWeight: FontWeight.bold,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                      Text(
                                        alarm.label,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch.adaptive(
                                  value: alarm.enabled,
                                  onChanged: (enabled) =>
                                      _schedule(alarm, enabled),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Text(
                                  '${meta.deleteAfterFiring ? 'یکبار · حذف پس از حل' : 'هر روز'} · چالش ${_easyOnly() ? 'آسان' : alarm.challengeLevel}',
                                  style: TextStyle(
                                    color: AppColors.mutedOf(context),
                                    fontSize: 11,
                                  ),
                                ),
                                Text(
                                  '· ${meta.vibrate ? 'لرزش فعال' : 'بی‌لرزش'}',
                                  style: TextStyle(
                                    color: AppColors.mutedOf(context),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'صدا: ${meta.displaySoundTitle(english: english)}${meta.hasCustomTrim ? ' (${formatAlarmClipTime(meta.soundStartMs)}–${formatAlarmClipTime(meta.soundEndMs)})' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.mutedOf(context),
                                fontSize: 11,
                              ),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: TextButton.icon(
                                      onPressed: () =>
                                          _challenge(alarm, test: true),
                                      style: TextButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                        ),
                                        minimumSize: const Size(0, 36),
                                      ),
                                      icon: const Icon(
                                        Icons.play_arrow,
                                        size: 17,
                                      ),
                                      label: const Text(
                                        'آزمایش چالش',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'ویرایش آلارم',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  onPressed: () => _edit(alarm, meta),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 19,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'صدای زنگ و برش',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  onPressed: () =>
                                      _openAlarmSoundPicker(alarm, meta),
                                  icon: const Icon(
                                    Icons.music_note_outlined,
                                    size: 19,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'حذف آلارم',
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 34,
                                    minHeight: 34,
                                  ),
                                  onPressed: () async {
                                    if (!await _toolConfirm(
                                      context,
                                      'این آلارم حذف شود؟',
                                    )) {
                                      return;
                                    }
                                    await PlatformServices.cancelAlarm(
                                      alarm.id,
                                    );
                                    _handledInSession.removeWhere(
                                      (k) => k.startsWith('${alarm.id}:'),
                                    );
                                    final db = ref.read(databaseProvider);
                                    await db.transaction(() async {
                                      await (db.delete(db.alarms)
                                            ..where((r) => r.id.equals(alarm.id)))
                                          .go();
                                      await AlarmMeta.remove(db, alarm.id);
                                      await CloudSyncService.recordTombstone(
                                        db,
                                        'alarms',
                                        alarm.id,
                                      );
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 19,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
        InfoTile(
          icon: Icons.info_outline,
          title: 'مجوزهای آلارم',
          subtitle:
              'در اندروید، مجوز اعلان، آلارم دقیق و نمایش تمام‌صفحه را فعال کن. محدودیت باتری یا توقف اجباری سیستم ممکن است بر اجرای پس‌زمینه اثر بگذارد.',
          color: AppColors.blueOf(context),
        ),
      ],
    ),
  );
  }
}

List<Map<String, dynamic>> _toolRecords(
  WidgetRef ref,
  String key, {
  List<Map<String, dynamic>> defaults = const [],
  bool listen = true,
}) {
  final prefs =
      (listen ? ref.watch(preferencesProvider) : ref.read(preferencesProvider))
          .maybeWhen(
            data: (rows) => rows,
            orElse: () => const <AppPreference>[],
          );
  final found = prefs.where((row) => row.key == key);
  if (found.isEmpty) {
    return defaults.map((row) => Map<String, dynamic>.from(row)).toList();
  }
  try {
    final decoded = jsonDecode(found.first.value);
    if (decoded is! List) return [];
    return decoded
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  } catch (_) {
    return [];
  }
}

Future<void> _saveToolRecords(
  WidgetRef ref,
  String key,
  List<Map<String, dynamic>> rows,
) => ref.read(databaseProvider).savePreference(key, jsonEncode(rows));

String _toolText(WidgetRef ref, String fa, String en) =>
    ref.watch(languageProvider) ? en : fa;

class _ToolPanel extends StatelessWidget {
  const _ToolPanel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(15),
    margin: const EdgeInsets.only(bottom: 10),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(17),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: child,
  );
}

class _ToolHeading extends StatelessWidget {
  const _ToolHeading(this.title, this.description);
  final String title, description;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 7),
        Text(
          description,
          style: TextStyle(
            color: AppColors.mutedOf(context),
            fontSize: 12,
            height: 1.8,
          ),
        ),
      ],
    ),
  );
}

class _ToolLoading extends ConsumerWidget {
  const _ToolLoading({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(preferencesProvider)
      .when(
        data: (_) => child,
        error: (_, _) => const Padding(
          padding: EdgeInsets.all(24),
          child: Text('ذخیره‌سازی در دسترس نیست. برنامه را دوباره باز کن.'),
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
      );
}

Future<Map<String, String>?> _toolForm(
  BuildContext context, {
  required String title,
  required List<(String, String)> fields,
  Map<String, String> initial = const {},
  Set<String> optional = const {'description', 'notes'},
  Set<String> multiline = const {'description', 'notes', 'tasks'},
  String submit = 'ذخیره',
  bool english = false,
}) async {
  final controllers = {
    for (final field in fields)
      field.$1: TextEditingController(text: initial[field.$1] ?? ''),
  };
  final key = GlobalKey<FormState>();
  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => _DialogControllers(
      controllers: controllers.values.toList(),
      child: AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: key,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: fields
                    .map(
                      (field) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextFormField(
                          key: Key('tool-field-${field.$1}'),
                          controller: controllers[field.$1],
                          minLines: multiline.contains(field.$1) ? 3 : 1,
                          maxLines: multiline.contains(field.$1) ? 6 : 1,
                          maxLength: field.$1 == 'tasks' ? 5000 : 1000,
                          decoration: InputDecoration(
                            labelText: field.$2,
                            counterText: '',
                          ),
                          validator: (value) =>
                              !optional.contains(field.$1) &&
                                  (value == null || value.trim().isEmpty)
                              ? (english
                                    ? 'Please fill this field.'
                                    : 'این قسمت را کامل کن.')
                              : null,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(english ? 'Cancel' : 'انصراف'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) {
                Navigator.pop(dialogContext, true);
              }
            },
            key: const Key('tool-save'),
            child: Text(submit),
          ),
        ],
      ),
    ),
  );
  return saved == true
      ? controllers.map(
          (key, controller) => MapEntry(key, controller.text.trim()),
        )
      : null;
}

Future<bool> _toolConfirm(
  BuildContext context,
  String message, {
  bool english = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(english ? 'Are you sure?' : 'آیا مطمئنی؟'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(english ? 'Cancel' : 'انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(english ? 'Confirm' : 'تأیید'),
          ),
        ],
      ),
    ) ??
    false;

void _toolNotice(BuildContext context, String message) => ScaffoldMessenger.of(
  context,
).showSnackBar(SnackBar(content: Text(message)));

Future<void> _toolOpenUrl(BuildContext context, String address) async {
  final uri = Uri.tryParse(address);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
    _toolNotice(context, 'فقط نشانی‌های امن (https://) مجاز هستند.');
    return;
  }
  try {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        context.mounted) {
      _toolNotice(context, 'باز کردن پیوند ممکن نشد.');
    }
  } catch (_) {
    if (context.mounted) {
      _toolNotice(context, 'باز کردن پیوند ممکن نشد. اتصال را بررسی کن.');
    }
  }
}

Future<void> _trashToolRecord(
  WidgetRef ref,
  String source,
  Map<String, dynamic> row,
  List<Map<String, dynamic>> records,
) async {
  final trash = _toolRecords(ref, 'tools.trash', listen: false);
  trash.insert(0, {
    'id': const Uuid().v4(),
    'source': source,
    'data': row,
    'title': row['title'] ?? row['name'] ?? '',
    'deletedAt': DateTime.now().toIso8601String(),
  });
  final db = ref.read(databaseProvider);
  await db.transaction(() async {
    await db.savePreference('tools.trash', jsonEncode(trash));
    await db.savePreference(
      source,
      jsonEncode(records.where((item) => item['id'] != row['id']).toList()),
    );
  });
}

class TemplatesPage extends ConsumerWidget {
  const TemplatesPage({super.key});
  static const _key = 'tools.templates';
  static const _defaults = <Map<String, dynamic>>[
    {
      'id': 'school',
      'title': 'روز مدرسه',
      'description': 'مطالعه، تمرین و مرور روزانه',
      'tasks':
          'مرور درس امروز\nحل تمرین ریاضی\nمطالعه کتاب درسی\nآماده کردن کیف فردا',
    },
    {
      'id': 'exam',
      'title': 'مرور شب امتحان',
      'description': 'یک مسیر کوتاه برای جمع‌بندی',
      'tasks':
          'مرور خلاصه‌ها\nحل نمونه سؤال\nبررسی پاسخ‌های نادرست\nخواب به‌موقع',
    },
  ];
  Future<void> _edit(
    BuildContext context,
    WidgetRef ref,
    List<Map<String, dynamic>> rows, [
    Map<String, dynamic>? row,
  ]) async {
    final values = await _toolForm(
      context,
      title: row == null ? 'الگوی جدید' : 'ویرایش الگو',
      fields: [
        ('title', 'نام الگو'),
        ('description', 'توضیحات'),
        ('tasks', 'عنوان کارها؛ هر کار در یک خط'),
      ],
      initial: row?.map((key, value) => MapEntry(key, value.toString())) ?? {},
    );
    if (values == null) return;
    final tasks = values['tasks']!
        .split('\n')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (tasks.length > 50) {
      if (context.mounted) _toolNotice(context, 'هر الگو حداکثر ۵۰ کار دارد.');
      return;
    }
    final changed = <String, dynamic>{
      'id': row?['id'] ?? const Uuid().v4(),
      ...values,
      'tasks': tasks.join('\n'),
    };
    await _saveToolRecords(ref, _key, [
      ...rows.where((r) => r['id'] != row?['id']),
      changed,
    ]);
  }

  Future<void> _apply(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> row,
  ) async {
    final lines = (row['tasks'] as String? ?? '')
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .toList();
    if (!await _toolConfirm(
      context,
      '${faDigits(lines.length)} کار از این الگو به کارهای امروز اضافه شود؟',
    )) {
      return;
    }
    final db = ref.read(databaseProvider);
    await db.transaction(() async {
      for (final title in lines) {
        await db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: const Uuid().v4(),
                title: title.trim(),
                createdAt: DateTime.now(),
                dueAt: Value(DateTime.now()),
                description: Value('از الگوی ${row['title']}'),
              ),
            );
      }
    });
    if (context.mounted) {
      _toolNotice(context, '${faDigits(lines.length)} کار اضافه شد.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = _toolRecords(ref, _key, defaults: _defaults);
    return _ToolLoading(
      child: PageFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ToolHeading(
              _toolText(ref, 'الگوهای روزانه', 'Task templates'),
              _toolText(
                ref,
                'برنامه‌ات را یک بار بساز و هر روز به کارهایت اضافه کن.',
                'Create a reusable plan and add its tasks whenever you need it.',
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _edit(context, ref, rows),
                icon: const Icon(Icons.add),
                label: Text(_toolText(ref, 'الگوی جدید', 'New template')),
              ),
            ),
            const SizedBox(height: 14),
            ...rows.map(
              (row) => _ToolPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: .13),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.dashboard_customize_outlined,
                            color: Theme.of(context).colorScheme.primary,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${row['title']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              if (('${row['description'] ?? ''}').isNotEmpty)
                                Text(
                                  '${row['description']}',
                                  style: TextStyle(
                                    color: AppColors.mutedOf(context),
                                    fontSize: 11.5,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Builder(
                          builder: (context) {
                            final stepCount = ('${row['tasks'] ?? ''}')
                                .split('\n')
                                .where((l) => l.trim().isNotEmpty)
                                .length;
                            return MiniCapsuleBadge(
                              label: '${faDigits(stepCount)} کار',
                              color: Theme.of(context).colorScheme.primary,
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'ویرایش',
                          onPressed: () => _edit(context, ref, rows, row),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        IconButton(
                          tooltip: 'انتقال به سطل زباله',
                          onPressed: () =>
                              _trashToolRecord(ref, _key, row, rows),
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest.withValues(
                          alpha: .42,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: ('${row['tasks'] ?? ''}')
                            .split('\n')
                            .where((l) => l.trim().isNotEmpty)
                            .toList()
                            .asMap()
                            .entries
                            .map(
                              (entry) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 20,
                                      height: 20,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: .16),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        faDigits(entry.key + 1),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        entry.value.trim(),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () => _apply(context, ref, row),
                      icon: const Icon(Icons.playlist_add, size: 18),
                      label: const Text('افزودن کارها به امروز'),
                    ),
                  ],
                ),
              ),
            ),
            if (rows.isEmpty) const Text('با دکمهٔ بالا اولین الگو را بساز.'),
          ],
        ),
      ),
    );
  }
}

class LeaguePage extends ConsumerStatefulWidget {
  const LeaguePage({super.key});
  @override
  ConsumerState<LeaguePage> createState() => _LeaguePageState();
}

class _LeaguePageState extends ConsumerState<LeaguePage> {
  String _selectedBoardId = pomodoroLeaderboardBoard.id;
  List<LeaderboardEntry> _entries = const [];
  LeaderboardEntry? _resetNotice;
  bool _loading = true;
  bool _syncing = false;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    // Online live refresh every 60 seconds when connected.
    _pollTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) {
        if (mounted && ref.read(onlineBackendProvider) != null) _refresh();
      },
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  List<LeaderboardBoard> _boards() {
    final grade = profilePreference(ref, 'profile.grade', '12');
    final subject = profilePreference(ref, 'profile.subject', '');
    final track = inferTrackFromText(subject);
    return leaderboardBoardsForProfile(
      grade: grade,
      track: track,
      customMajor: subject,
    );
  }

  int _minutesForBoard(List<StudySession> sessions, LeaderboardBoard board) {
    if (board.isPomodoro) {
      return sessions.fold<int>(0, (sum, s) => sum + s.durationMinutes);
    }
    final cleanBoardTitle = board.title
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '')
        .trim();
    return sessions
        .where(
          (s) =>
              s.subject.trim() == cleanBoardTitle ||
              s.subject.trim().startsWith(cleanBoardTitle),
        )
        .fold<int>(0, (sum, s) => sum + s.durationMinutes);
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    setState(() => _loading = true);
    final repo = ref.read(leaderboardRepositoryProvider);
    final user = ref.read(cloudUserProvider).asData?.value;
    final rows = await repo.fetchTop10(
      _selectedBoardId,
      currentUserId: user?.id,
    );
    final notice = user == null
        ? null
        : await repo.fetchResetNotice(_selectedBoardId, user.id);
    // Award fixed Top-10 bonus XP for ANY leaderboard type (`pomodoro`,
    // `general:*`, `specialized:*`, `uni:*`) unless the user was reset.
    final myIndex = rows.indexWhere((e) => e.isCurrentUser);
    if (myIndex >= 0 &&
        myIndex < kLeaderboardLimit &&
        !rows[myIndex].wasReset &&
        notice?.wasReset != true) {
      await recordLeaderboardTop10Reward(
        ref.read(databaseProvider),
        boardId: _selectedBoardId,
        rank: myIndex + 1,
      );
    }
    if (!mounted) return;
    setState(() {
      _entries = rows;
      _resetNotice = notice;
      _loading = false;
    });
  }

  Future<void> _syncMyHours(
    LeaderboardBoard board,
    int totalMinutes,
  ) async {
    final user = ref.read(cloudUserProvider).asData?.value;
    final en = ref.read(languageProvider);
    if (user == null) {
      _toolNotice(
        context,
        en
            ? 'Sign in with email first to publish your hours online.'
            : 'برای ثبت ساعت در لیدربورد آنلاین، اول از بخش حساب وارد شو.',
      );
      return;
    }
    final wholeHours = totalMinutes ~/ 60;
    if (wholeHours <= 0) {
      _toolNotice(
        context,
        en
            ? 'Only full hours (60 min+) count on leaderboards.'
            : 'در لیدربورد فقط هر ۱ ساعت کامل ثبت می‌شود؛ هنوز به ۱ ساعت کامل نرسیده‌ای.',
      );
      return;
    }
    setState(() => _syncing = true);
    try {
      await ref.read(leaderboardRepositoryProvider).publishWholeHours(
        boardId: board.id,
        user: user,
        totalMinutes: totalMinutes,
      );
      await _refresh();
      if (mounted) {
        _toolNotice(
          context,
          en
              ? 'Published $wholeHours hr to leaderboard!'
              : '${faDigits(wholeHours)} ساعت در لیدربورد «${board.title}» ثبت شد.',
        );
      }
    } catch (e) {
      if (mounted) _toolNotice(context, onlineError(e, english: en));
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = ref.watch(languageProvider);
    final sessions = ref.watch(_allStudySessionsProvider);
    final boards = _boards();
    final activeBoard = boards.firstWhere(
      (b) => b.id == _selectedBoardId,
      orElse: () => boards.first,
    );
    if (activeBoard.id != _selectedBoardId) {
      _selectedBoardId = activeBoard.id;
    }
    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.mutedOf(context);
    final amber = AppColors.amberOf(context);
    final user = ref.watch(cloudUserProvider).asData?.value;

    return PageFrame(
      child: sessions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Text('خواندن آمار ممکن نشد.'),
        data: (allSessions) {
          final myMinutes = _minutesForBoard(allSessions, activeBoard);
          final myWholeHours = myMinutes ~/ 60;
          final minsToNextHour = 60 - (myMinutes % 60);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ToolHeading(
                en ? 'Top 10 Leaderboards' : 'لیدربورد ۱۰ نفر برتر',
                en
                    ? 'Separate whole-hour boards for Pomodoro, general subjects (shared) and specialized subjects (per track).'
                    : 'رتبه‌بندی آنلاین ۱۰ نفر برتر فقط بر اساس ساعت کامل (بدون دقیقه): پومودورو، دروس عمومی مشترک و دروس تخصصی جدا برای هر رشته.',
              ),
              // Board selector capsules
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: boards.map((board) {
                    final sel = board.id == activeBoard.id;
                    return Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: AnimatedCapsule(
                        key: ValueKey('board-${board.id}'),
                        label: en ? board.titleEn : board.title,
                        icon: board.isPomodoro
                            ? Icons.timelapse_rounded
                            : board.isGeneral
                            ? Icons.menu_book_rounded
                            : Icons.science_rounded,
                        selected: sel,
                        onTap: () {
                          setState(() => _selectedBoardId = board.id);
                          _refresh();
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              // Admin cheat-reset banner with reason
              if (_resetNotice?.wasReset ?? false) ...[
                Container(
                  key: const Key('leaderboard-reset-banner'),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.redOf(context).withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: AppColors.redOf(context).withValues(alpha: .42),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.gpp_maybe_rounded,
                        color: AppColors.redOf(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              en
                                  ? 'Your record on this board was reset'
                                  : 'رکورد شما در این جدول ریست شده است',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: AppColors.redOf(context),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              en
                                  ? 'Reason: ${_resetNotice!.resetReason}'
                                  : 'دلیل: ${_resetNotice!.resetReason}',
                              style: const TextStyle(fontSize: 12, height: 1.6),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              // Whole-hour personal summary card
              _ToolPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        StatCard(
                          label: en ? 'Full hours (board)' : 'ساعت کامل ثبت‌پذیر',
                          value: en
                              ? '$myWholeHours hr'
                              : '${faDigits(myWholeHours)} ساعت',
                          icon: Icons.emoji_events_rounded,
                          color: amber,
                        ),
                        const SizedBox(width: 8),
                        StatCard(
                          label: en ? 'To next hour' : 'تا ساعت بعدی',
                          value: en
                              ? '$minsToNextHour m'
                              : '${faDigits(minsToNextHour)} د',
                          icon: Icons.hourglass_bottom_rounded,
                          color: primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    LinearProgressIndicator(
                      value: (myMinutes % 60) / 60.0,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const Key('leaderboard-sync'),
                          onPressed: _syncing
                              ? null
                              : () => _syncMyHours(activeBoard, myMinutes),
                          icon: _syncing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.cloud_upload_rounded, size: 18),
                          label: Text(
                            en ? 'Publish full hours' : 'ثبت ساعت کامل آنلاین',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: _loading ? null : _refresh,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: Text(en ? 'Refresh' : 'بروزرسانی'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SectionTitle(
                en
                    ? 'Top 10 · ${activeBoard.titleEn}'
                    : '۱۰ نفر برتر · ${activeBoard.title}',
              ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_entries.isEmpty)
                InfoTile(
                  icon: Icons.leaderboard_outlined,
                  title: en
                      ? 'No full-hour records yet'
                      : 'هنوز رکورد ساعت کاملی در این جدول ثبت نشده',
                  subtitle: user == null
                      ? (en
                            ? 'Sign in with email to see and join the online Top 10.'
                            : 'برای مشاهده و رقابت در ۱۰ نفر برتر آنلاین، از بخش حساب وارد شو.')
                      : (en
                            ? 'Log at least 1 full hour and press Publish.'
                            : 'حداقل ۱ ساعت کامل در این درس مطالعه کن و دکمه ثبت را بزن.'),
                  color: AppColors.blueOf(context),
                )
              else
                ...List.generate(_entries.length, (index) {
                  final entry = _entries[index];
                  final rank = index + 1;
                  final rankColor = rank == 1
                      ? const Color(0xFFF5B942)
                      : rank == 2
                      ? const Color(0xFF94A3B8)
                      : rank == 3
                      ? const Color(0xFFB45309)
                      : primary;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: rankColor.withValues(alpha: .18),
                        child: Text(
                          en ? '#$rank' : faDigits(rank),
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: rankColor,
                          ),
                        ),
                      ),
                      title: Text(
                        maskProfanity(entry.displayName),
                        style: TextStyle(
                          fontWeight: entry.isCurrentUser
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                      subtitle: entry.track.isNotEmpty
                          ? Text(
                              maskProfanity(entry.track),
                              style: TextStyle(fontSize: 11, color: muted),
                            )
                          : null,
                      // STRICTLY whole hours only — no minutes shown!
                      trailing: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          MiniCapsuleBadge(
                            label: en
                                ? '${entry.hours} hr'
                                : '${faDigits(entry.hours)} ساعت',
                            color: rankColor,
                          ),
                          const SizedBox(height: 2),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              en
                                  ? '+${XpRules.leaderboardBonusForRank(rank)} XP'
                                  : '+${faDigits(XpRules.leaderboardBonusForRank(rank))} XP',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: amber,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

String _toolAscii(String value) {
  const persian = '۰۱۲۳۴۵۶۷۸۹', arabic = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    value = value.replaceAll(persian[i], '$i').replaceAll(arabic[i], '$i');
  }
  return value;
}

class StudyRoomsPage extends ConsumerWidget {
  const StudyRoomsPage({super.key});
  static const _key = 'tools.rooms';
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final rows = _toolRecords(ref, _key);
    return _ToolLoading(
      child: PageFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ToolHeading(
              _toolText(ref, 'اتاق‌های مطالعه', 'Study rooms'),
              _toolText(
                ref,
                'اتاق‌های شخصی برای نظم دادن به مطالعه؛ حضور چندنفره به سرور نیاز دارد.',
                'Personal study spaces. Live shared attendance requires a server connection.',
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () async {
                  final result = await _toolForm(
                    context,
                    title: english ? 'New room' : 'اتاق جدید',
                    fields: english
                        ? [
                            ('name', 'Room name'),
                            ('description', 'Topic and rules'),
                          ]
                        : [
                            ('name', 'نام اتاق'),
                            ('description', 'موضوع و قوانین'),
                          ],
                  );
                  if (result == null) return;
                  await _saveToolRecords(ref, _key, [
                    ...rows,
                    {
                      'id': const Uuid().v4(),
                      ...result,
                      'createdAt': DateTime.now().toIso8601String(),
                    },
                  ]);
                },
                icon: const Icon(Icons.add),
                label: Text(english ? 'New room' : 'اتاق جدید'),
              ),
            ),
            const SizedBox(height: 14),
            if (rows.isEmpty)
              InfoTile(
                icon: Icons.groups_outlined,
                title: english
                    ? 'Create your first room'
                    : 'اولین اتاقت را بساز',
                subtitle: english
                    ? 'Rooms stay saved even after you close the app.'
                    : 'اتاق‌ها پس از بستن برنامه هم نگه داشته می‌شوند.',
                color: Theme.of(context).colorScheme.primary,
              ),
            ...rows.map(
              (row) => _ToolPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${row['name']}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        IconButton(
                          tooltip: english ? 'Delete room' : 'حذف اتاق',
                          onPressed: () async {
                            if (await _toolConfirm(
                              context,
                              english ? 'Delete this room?' : 'این اتاق حذف شود؟',
                              english: english,
                            )) {
                              await _saveToolRecords(
                                ref,
                                _key,
                                rows
                                    .where((r) => r['id'] != row['id'])
                                    .toList(),
                              );
                            }
                          },
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                    Text(
                      '${row['description']}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.mutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SceneScaffold(
                            title: '${row['name']}',
                            body: const StudyTimerPage(),
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow, size: 18),
                      label: Text(
                        english
                            ? 'Enter & start studying'
                            : 'ورود و شروع مطالعه',
                      ),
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

class LocalChatPage extends ConsumerStatefulWidget {
  const LocalChatPage({super.key});
  @override
  ConsumerState<LocalChatPage> createState() => _LocalChatPageState();
}

class _LocalChatPageState extends ConsumerState<LocalChatPage> {
  final _message = TextEditingController();
  String _group = 'گفت‌وگوی عمومی';
  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send(List<Map<String, dynamic>> rows) async {
    final text = _message.text.trim();
    if (text.isEmpty) return;
    if (text.length > 2000) {
      _toolNotice(context, 'پیام باید کمتر از ۲۰۰۰ نویسه باشد.');
      return;
    }
    await _saveToolRecords(ref, 'tools.chat', [
      ...rows,
      {
        'id': const Uuid().v4(),
        'group': _group,
        'body': text,
        'createdAt': DateTime.now().toIso8601String(),
      },
    ]);
    _message.clear();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _toolRecords(ref, 'tools.chat');
    final custom = _toolRecords(ref, 'tools.chatGroups');
    final groups = {
      'گفت‌وگوی عمومی',
      'ریاضی',
      'تجربی',
      'انسانی',
      ...custom.map((g) => '${g['name']}'),
    }.toList();
    final groupMessages = rows.where((r) => r['group'] == _group).toList();
    final muted = AppColors.mutedOf(context);
    return _ToolLoading(
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ToolHeading(
                    _toolText(ref, 'گفت‌وگو و گروه‌ها', 'Chat and groups'),
                    _toolText(
                      ref,
                      'پیام‌های این بخش روی همین دستگاه ذخیره می‌شوند. ارسال به افراد دیگر نیازمند سرور است.',
                      'Messages are saved on this device. Messaging other people requires a server connection.',
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          menuMaxHeight: 300,
                          initialValue: _group,
                          items: groups
                              .map(
                                (g) =>
                                    DropdownMenuItem(value: g, child: Text(g)),
                              )
                              .toList(),
                          onChanged: (g) {
                            if (g != null) setState(() => _group = g);
                          },
                          decoration: const InputDecoration(labelText: 'گروه'),
                        ),
                      ),
                      IconButton(
                        tooltip: 'گروه جدید',
                        onPressed: () async {
                          final result = await _toolForm(
                            context,
                            title: 'گروه جدید',
                            fields: [('name', 'نام گروه')],
                          );
                          if (result == null ||
                              groups.contains(result['name'])) {
                            return;
                          }
                          await _saveToolRecords(ref, 'tools.chatGroups', [
                            ...custom,
                            {'name': result['name']},
                          ]);
                          if (mounted) setState(() => _group = result['name']!);
                        },
                        icon: Icon(
                          Icons.group_add_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...groupMessages.map(
                    (r) => _ToolPanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${r['body']}',
                            style: const TextStyle(height: 1.8),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'شما · ${formatClock(DateTime.tryParse('${r['createdAt']}') ?? DateTime.now())}',
                                  style: TextStyle(color: muted, fontSize: 10),
                                ),
                              ),
                              IconButton(
                                tooltip: 'حذف پیام',
                                onPressed: () => _saveToolRecords(
                                  ref,
                                  'tools.chat',
                                  rows.where((x) => x['id'] != r['id']).toList(),
                                ),
                                icon: const Icon(Icons.delete_outline, size: 16),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (groupMessages.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'اولین پیام این گروه را بنویس.',
                        style: TextStyle(color: muted),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: Theme.of(context).dividerColor),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _message,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 2000,
                    scrollPadding: const EdgeInsets.only(bottom: 100),
                    decoration: const InputDecoration(
                      hintText: 'پیام تو...',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.icon(
                      onPressed: () => _send(rows),
                      icon: const Icon(Icons.send, size: 17),
                      label: const Text('ذخیره پیام'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _resourceCatalog = <Map<String, dynamic>>[
  {
    'id': 'my_medu',
    'name': 'پنجره واحد آموزش و پرورش (my.medu)',
    'url': 'https://my.medu.ir',
    'description':
        'درگاه رسمی وزارت آموزش و پرورش برای دسترسی دانش‌آموزان به کتاب‌های درسی، کارنامه و سوابق تحصیلی.',
    'category': 'official',
  },
  {
    'id': 'roshd',
    'name': 'شبکه ملی مدارس رشد',
    'url': 'https://www.roshd.ir',
    'description':
        'پایگاه رسمی آموزش و پرورش با محتوای آموزشی، کتاب‌های درسی و راهنمای معلمان و دانش‌آموزان.',
    'category': 'official',
  },
  {
    'id': 'sanjesh',
    'name': 'سازمان سنجش آموزش کشور',
    'url': 'https://www.sanjesh.org',
    'description':
        'مرجع رسمی ثبت‌نام، دفترچه‌های راهنما، کلید سؤالات و اعلام نتایج آزمون سراسری کنکور.',
    'category': 'official',
  },
  {
    'id': 'shad',
    'name': 'شبکه آموزشی دانش‌آموز (شاد)',
    'url': 'https://shad.ir',
    'description':
        'بستر رسمی آموزش برخط و محتوای درسی مدارس ایران برای تمام مقاطع تحصیلی.',
    'category': 'official',
  },
  {
    'id': 'alaatv',
    'name': 'آلاء',
    'url': 'https://alaatv.com',
    'description':
        'آموزش رایگان ویدئویی دروس عمومی و تخصصی متوسطه دوم و کنکور با جزوات و آزمون‌های دوره‌ای.',
    'category': 'video',
  },
  {
    'id': 'maktabkhooneh',
    'name': 'مکتب‌خونه',
    'url': 'https://maktabkhooneh.org',
    'description':
        'دوره‌های ویدئویی دانشگاهی، علوم پایه، مهندسی و مهارت‌های تخصصی با همکاری استادان دانشگاه‌های ایران.',
    'category': 'video',
  },
  {
    'id': 'faradars',
    'name': 'فرادرس',
    'url': 'https://faradars.org',
    'description':
        'مجموعهٔ آموزش‌های ویدئویی در حوزه‌های درسی، دانشگاهی، برنامه‌نویسی، زبان و مهارت‌های علمی.',
    'category': 'video',
  },
  {
    'id': 'aparat',
    'name': 'آپارات (بخش آموزشی)',
    'url': 'https://www.aparat.com',
    'description':
        'پلتفرم اشتراک ویدئو با کانال‌های آموزشی دبیران و اساتید دروس عمومی و تخصصی.',
    'category': 'video',
  },
  {
    'id': 'kanoon',
    'name': 'کانون فرهنگی آموزش (قلم‌چی)',
    'url': 'https://www.kanoon.ir',
    'description':
        'برنامهٔ راهبردی، تحلیل آزمون‌های آزمایشی، کارنامه و نمونه سؤالات امتحانی و کنکوری.',
    'category': 'practice',
  },
  {
    'id': 'biomaze',
    'name': 'مؤسسه آموزشی ماز',
    'url': 'https://biomaze.ir',
    'description':
        'کلاس‌های آنلاین و آزمون‌های آزمایشی کنکور و نهایی در رشته‌های تجربی، ریاضی و انسانی.',
    'category': 'practice',
  },
  {
    'id': 'sibetorsh',
    'name': 'سیب‌ترش',
    'url': 'https://sibetorsh.ir',
    'description':
        'منابع مشاوره‌ای، آزمون و جمع‌بندی دروس تخصصی و عمومی ویژهٔ داوطلبان کنکور.',
    'category': 'practice',
  },
  {
    'id': 'kheilisabz',
    'name': 'خیلی سبز',
    'url': 'https://kheilisabz.com',
    'description':
        'منابع کمک‌آموزشی، کتاب‌های تست و امتحانی و آزمون‌های آنلاین برای مقاطع مختلف.',
    'category': 'practice',
  },
  {
    'id': 'gaj',
    'name': 'گاج',
    'url': 'https://www.gaj.ir',
    'description':
        'منابع کمک‌درسی، کتاب‌های کار و آزمون‌های جامع برای دبستان تا کنکور.',
    'category': 'practice',
  },
  {
    'id': 'quera',
    'name': 'کوئرا (Quera)',
    'url': 'https://quera.org',
    'description':
        'بانک تمرین‌های الگوریتم، المپیاد کامپیوتر و آموزش تعاملی برنامه‌نویسی به زبان فارسی.',
    'category': 'practice',
  },
  {
    'id': 'gama',
    'name': 'گاما',
    'url': 'https://gama.ir',
    'description':
        'بانک نمونه سؤالات امتحانات نهایی و کلاسی، جزوات و گام‌به‌گام دروس مدارس ایران.',
    'category': 'answer',
  },
  {
    'id': 'padars',
    'name': 'پادرس',
    'url': 'https://padars.com',
    'description':
        'گام‌به‌گام و پاسخ تمرین‌های کتاب‌های درسی مقاطع ابتدایی تا دوازدهم.',
    'category': 'answer',
  },
  {
    'id': 'magerta',
    'name': 'ماگرتا',
    'url': 'https://magerta.ir',
    'description':
        'مرجع پاسخ فعالیت‌ها و تمرین‌های کتاب‌های درسی مدارس ایران.',
    'category': 'answer',
  },
  {
    'id': 'fidibo',
    'name': 'فیدیبو',
    'url': 'https://fidibo.com',
    'description':
        'کتاب‌خوان الکترونیک و صوتی برای مطالعهٔ کتاب‌های علمی، ادبی و کمک‌آموزشی.',
    'category': 'other',
  },
  {
    'id': 'ostadbank',
    'name': 'استادبانک',
    'url': 'https://www.ostadbank.com',
    'description':
        'بانک نمونه سؤالات امتحانی مدارس و معرفی معلمان خصوصی دروس پایه و کنکور.',
    'category': 'other',
  },
];

class ResourcesPage extends ConsumerStatefulWidget {
  const ResourcesPage({super.key});
  @override
  ConsumerState<ResourcesPage> createState() => _ResourcesPageState();
}

class _ResourcesPageState extends ConsumerState<ResourcesPage> {
  String _query = '', _category = 'curriculum';
  String _grade = '12';
  StudyTrack _track = StudyTrack.tajrobi;
  bool _gradeInitialized = false;

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final primary = Theme.of(context).colorScheme.primary;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    if (!_gradeInitialized) {
      _gradeInitialized = true;
      final savedGrade = profilePreference(ref, 'profile.grade');
      final savedSubject = profilePreference(ref, 'profile.subject');
      if ({
        'elementary',
        '7',
        '8',
        '9',
        '10',
        '11',
        '12',
      }.contains(savedGrade)) {
        _grade = savedGrade;
      }
      if (savedSubject.isNotEmpty) {
        _track = inferTrackFromText(savedSubject);
      }
    }

    final custom = _toolRecords(ref, 'tools.resources');
    final bookmarks = _toolRecords(ref, 'tools.resourceBookmarks');
    final needle = normalizePersianSearch(_query);
    final rows = [..._resourceCatalog, ...custom].where((row) {
      final matchesCategory =
          _category == 'all' ||
          (_category == 'saved'
              ? bookmarks.any((b) => b['id'] == row['id'])
              : row['category'] == _category);
      if (!matchesCategory) return false;
      if (needle.isEmpty) return true;
      return normalizePersianSearch(
        '${row['name']} ${row['description']} ${row['url']}',
      ).contains(needle);
    }).toList();

    final isHighSchool = {'10', '11', '12'}.contains(_grade);
    final grouped = groupedCurriculumSubjects(
      grade: _grade,
      track: _track,
      query: _query,
    );

    return _ToolLoading(
      child: PageFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ToolHeading(
              english
                  ? 'Iranian curriculum & study resources'
                  : 'منابع درسی و برنامهٔ ایران',
              english
                  ? 'Official Iranian general and specialized subjects alongside verified educational portals.'
                  : 'دروس عمومی و تخصصی نظام آموزشی ایران همراه با پایگاه‌های معتبر درسی و کنکوری.',
            ),
            TextField(
              key: const Key('resource-search'),
              onChanged: (v) => setState(() => _query = v.trim()),
              decoration: InputDecoration(
                hintText: english
                    ? 'Search subjects or websites…'
                    : 'جست‌وجوی درس یا سایت آموزشی…',
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                (
                  'curriculum',
                  english ? 'Curriculum' : 'دروس عمومی و تخصصی',
                  Icons.auto_stories_rounded,
                  grouped.specialized.length + grouped.general.length,
                ),
                (
                  'all',
                  english ? 'All sites' : 'همه سایت‌ها',
                  Icons.public_rounded,
                  _resourceCatalog.length + custom.length,
                ),
                (
                  'official',
                  english ? 'Official' : 'رسمی',
                  Icons.verified_rounded,
                  [..._resourceCatalog, ...custom]
                      .where((r) => r['category'] == 'official')
                      .length,
                ),
                (
                  'video',
                  english ? 'Video' : 'ویدیو',
                  Icons.play_circle_outline_rounded,
                  [..._resourceCatalog, ...custom]
                      .where((r) => r['category'] == 'video')
                      .length,
                ),
                (
                  'practice',
                  english ? 'Practice' : 'آزمون',
                  Icons.quiz_outlined,
                  [..._resourceCatalog, ...custom]
                      .where((r) => r['category'] == 'practice')
                      .length,
                ),
                (
                  'answer',
                  english ? 'Answers' : 'پاسخنامه',
                  Icons.fact_check_outlined,
                  [..._resourceCatalog, ...custom]
                      .where((r) => r['category'] == 'answer')
                      .length,
                ),
                (
                  'saved',
                  english ? 'Saved' : 'نشان‌شده',
                  Icons.bookmark_rounded,
                  bookmarks.length,
                ),
              ]
                  .map(
                    (category) => AnimatedCapsule(
                      label: category.$2,
                      icon: category.$3,
                      badgeText: english
                          ? '${category.$4}'
                          : faDigits(category.$4),
                      selected: _category == category.$1,
                      compact: true,
                      onTap: () => setState(() => _category = category.$1),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 12),
            if (_category == 'curriculum') ...[
              DropdownButtonFormField<String>(
                key: const Key('curriculum-grade'),
                menuMaxHeight: 300,
                initialValue: _grade,
                decoration: InputDecoration(
                  labelText: english ? 'Grade' : 'پایهٔ تحصیلی',
                ),
                items: const ['elementary', '7', '8', '9', '10', '11', '12']
                    .map(
                      (g) => DropdownMenuItem(
                        value: g,
                        child: Text(educationGradeLabel(g, english: english)),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _grade = v);
                },
              ),
              if (isHighSchool) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StudyTrack.tajrobi,
                    StudyTrack.riyazi,
                    StudyTrack.ensani,
                    StudyTrack.fanni,
                  ]
                      .map(
                        (track) => AnimatedCapsule(
                          label: trackLabel(track, english: english),
                          selected: _track == track,
                          compact: true,
                          onTap: () => setState(() => _track = track),
                        ),
                      )
                      .toList(),
                ),
              ],
              SectionTitle(
                english
                    ? 'Specialized subjects (${grouped.specialized.length})'
                    : 'دروس تخصصی (${faDigits(grouped.specialized.length)})',
              ),
              if (grouped.specialized.isEmpty)
                Text(
                  english
                      ? 'No specialized subject matches this filter.'
                      : 'درس تخصصی با این جست‌وجو پیدا نشد.',
                  style: TextStyle(color: muted, fontSize: 12),
                )
              else
                ...grouped.specialized.map(
                  (subject) => InfoTile(
                    icon: Icons.science_outlined,
                    title: english ? subject.titleEn : subject.title,
                    subtitle: [
                      english ? subject.groupLabelEn : subject.groupLabel,
                      if (subject.track != StudyTrack.all)
                        trackLabel(subject.track, english: english),
                      if (subject.konkoorRelevant)
                        english ? 'Konkoor' : 'کنکور',
                      if (subject.finalExamRelevant)
                        english ? 'Final exam' : 'امتحان نهایی',
                    ].join(' · '),
                    color: primary,
                  ),
                ),
              SectionTitle(
                english
                    ? 'General subjects (${grouped.general.length})'
                    : 'دروس عمومی (${faDigits(grouped.general.length)})',
              ),
              if (grouped.general.isEmpty)
                Text(
                  english
                      ? 'No general subject matches this filter.'
                      : 'درس عمومی با این جست‌وجو پیدا نشد.',
                  style: TextStyle(color: muted, fontSize: 12),
                )
              else
                ...grouped.general.map(
                  (subject) => InfoTile(
                    icon: Icons.menu_book_outlined,
                    title: english ? subject.titleEn : subject.title,
                    subtitle: [
                      english ? subject.groupLabelEn : subject.groupLabel,
                      if (subject.finalExamRelevant)
                        english ? 'Final exam' : 'امتحان نهایی',
                    ].join(' · '),
                    color: AppColors.blueOf(context),
                  ),
                ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _toolOpenUrl(context, 'https://my.medu.ir'),
                icon: const Icon(Icons.open_in_new, size: 17),
                label: Text(
                  english
                      ? 'Official textbooks & student portal (my.medu.ir)'
                      : 'دریافت کتاب‌های درسی رسمی از سامانه آموزش و پرورش',
                ),
              ),
            ] else ...[
              OutlinedButton.icon(
                onPressed: () async {
                  final values = await _toolForm(
                    context,
                    title: english ? 'New resource' : 'منبع جدید',
                    fields: [
                      ('name', english ? 'Resource name' : 'نام منبع'),
                      ('url', english ? 'Full HTTPS URL' : 'نشانی کامل سایت (https://)'),
                      ('description', english ? 'Description' : 'توضیحات'),
                    ],
                    submit: english ? 'Save' : 'ذخیره',
                    english: english,
                  );
                  if (values == null) return;
                  final uri = Uri.tryParse(values['url']!);
                  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
                    if (context.mounted) {
                      _toolNotice(
                        context,
                        english
                            ? 'URL must start with https://'
                            : 'نشانی باید با https:// شروع شود.',
                      );
                    }
                    return;
                  }
                  await _saveToolRecords(ref, 'tools.resources', [
                    ...custom,
                    {'id': const Uuid().v4(), ...values, 'category': 'other'},
                  ]);
                },
                icon: const Icon(Icons.add, size: 18),
                label: Text(english ? 'Add resource' : 'منبع جدید'),
              ),
              const SizedBox(height: 10),
              ...rows.map(
                (row) => _ToolPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.menu_book_outlined, color: primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${row['name']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: english ? 'Bookmark' : 'نشان‌کردن',
                            onPressed: () async {
                              final marked = bookmarks.any(
                                (b) => b['id'] == row['id'],
                              );
                              await _saveToolRecords(
                                ref,
                                'tools.resourceBookmarks',
                                marked
                                    ? bookmarks
                                          .where((b) => b['id'] != row['id'])
                                          .toList()
                                    : [
                                        ...bookmarks,
                                        {'id': row['id']},
                                      ],
                              );
                            },
                            icon: Icon(
                              bookmarks.any((b) => b['id'] == row['id'])
                                  ? Icons.bookmark
                                  : Icons.bookmark_outline,
                              size: 20,
                              color: AppColors.amberOf(context),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${row['description'] ?? ''}',
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          height: 1.7,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextButton.icon(
                              onPressed: () =>
                                  _toolOpenUrl(context, '${row['url']}'),
                              icon: const Icon(Icons.open_in_new, size: 16),
                              label: Text(
                                english ? 'Open website' : 'باز کردن سایت',
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: english ? 'Copy link' : 'کپی پیوند',
                            onPressed: () {
                              Clipboard.setData(
                                ClipboardData(text: '${row['url']}'),
                              );
                              _toolNotice(
                                context,
                                english ? 'Link copied.' : 'پیوند کپی شد.',
                              );
                            },
                            icon: const Icon(Icons.copy, size: 17),
                          ),
                          if (custom.any((c) => c['id'] == row['id']))
                            IconButton(
                              tooltip: english ? 'Delete resource' : 'حذف منبع',
                              onPressed: () => _saveToolRecords(
                                ref,
                                'tools.resources',
                                custom
                                    .where((c) => c['id'] != row['id'])
                                    .toList(),
                              ),
                              icon: const Icon(Icons.delete_outline, size: 18),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (rows.isEmpty)
                Text(
                  english
                      ? 'No resource matches your search.'
                      : 'منبعی با این جست‌وجو پیدا نشد.',
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class CycleTrackerPage extends ConsumerWidget {
  const CycleTrackerPage({super.key});
  static const _key = 'tools.cycles';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final gender = profilePreference(ref, 'profile.gender');
    final rows = _toolRecords(ref, _key);
    return _ToolLoading(
      child: PageFrame(
        child: EvidenceBasedCycleTracker(
          gender: gender,
          english: english,
          rows: rows,
          onSave: (updated) => _saveToolRecords(ref, _key, updated),
        ),
      ),
    );
  }
}

class PlaceRemindersPage extends ConsumerStatefulWidget {
  const PlaceRemindersPage({super.key});
  @override
  ConsumerState<PlaceRemindersPage> createState() => _PlaceRemindersPageState();
}

class _PlaceRemindersPageState extends ConsumerState<PlaceRemindersPage> {
  Timer? _locationTimer;
  bool _checking = false;
  String? _status;
  final Set<String> _inside = {};
  @override
  void initState() {
    super.initState();
    _locationTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _check(auto: true),
    );
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    super.dispose();
  }

  Future<Position?> _position({bool request = true}) async {
    final english = ref.read(languageProvider);
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw Exception(
        english
            ? 'Device location services are off.'
            : 'مکان‌یابی دستگاه خاموش است.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied && request) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception(
        english
            ? 'Location permission is required; enable it in device settings.'
            : 'مجوز مکان لازم است؛ دسترسی را از تنظیمات دستگاه فعال کن.',
      );
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 20),
      ),
    );
  }

  Future<void> _check({bool auto = false}) async {
    if (_checking) return;
    final english = ref.read(languageProvider);
    final rows = _toolRecords(ref, 'tools.places', listen: false);
    if (auto && rows.every((r) => r['enabled'] != true)) return;
    setState(() => _checking = true);
    try {
      final position = await _position(request: !auto);
      if (position == null || !mounted) return;
      var nearby = 0;
      for (final row in rows.where((r) => r['enabled'] == true)) {
        final distance = Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          (row['latitude'] as num).toDouble(),
          (row['longitude'] as num).toDouble(),
        );
        if (distance <= (row['radius'] as num).toDouble()) {
          nearby++;
          if (_inside.add('${row['id']}')) {
            await SystemSound.play(SystemSoundType.alert);
            if (mounted) {
              _toolNotice(
                context,
                english
                    ? 'Arrived: ${row['title']} — ${row['description']}'
                    : 'رسیدی: ${row['title']} — ${row['description']}',
              );
            }
          }
        } else {
          _inside.remove('${row['id']}');
        }
      }
      if (mounted) {
        setState(
          () => _status = english
              ? 'Location checked · $nearby reminder(s) nearby'
              : 'مکان بررسی شد · ${faDigits(nearby)} یادآور در نزدیکی تو',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _status = error.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _add() async {
    if (_checking) return;
    final english = ref.read(languageProvider);
    final values = await _toolForm(
      context,
      title: english ? 'New place reminder' : 'یادآور مکان جدید',
      fields: english
          ? [
              ('title', 'Place name'),
              ('description', 'Remind me to'),
              ('radius', 'Radius in meters'),
            ]
          : [
              ('title', 'نام مکان'),
              ('description', 'وقتی رسیدم یادآوری کن'),
              ('radius', 'شعاع یادآوری به متر'),
            ],
      initial: {'radius': '150'},
      optional: {},
    );
    if (values == null || !mounted) return;
    final radius = int.tryParse(_toolAscii(values['radius']!));
    if (radius == null || radius < 50 || radius > 10000) {
      if (mounted) {
        _toolNotice(
          context,
          english
              ? 'Radius must be between 50 and 10000 meters.'
              : 'شعاع باید بین ۵۰ تا ۱۰۰۰۰ متر باشد.',
        );
      }
      return;
    }
    setState(() => _checking = true);
    try {
      final position = await _position();
      if (position == null || !mounted) return;
      final latestRows = _toolRecords(ref, 'tools.places', listen: false);
      await _saveToolRecords(ref, 'tools.places', [
        ...latestRows,
        {
          'id': const Uuid().v4(),
          ...values,
          'radius': radius,
          'latitude': position.latitude,
          'longitude': position.longitude,
          'enabled': true,
        },
      ]);
      if (mounted) {
        _toolNotice(
          context,
          english
              ? 'Saved with your current location.'
              : 'این مکان با موقعیت فعلی ذخیره شد.',
        );
      }
    } catch (error) {
      if (mounted) {
        _toolNotice(context, error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final rows = _toolRecords(ref, 'tools.places');
    return _ToolLoading(
      child: PageFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ToolHeading(
              _toolText(ref, 'یادآور مکان', 'Place reminders'),
              _toolText(
                ref,
                'مکان فعلی را ذخیره کن. بررسی خودکار هر ۳۰ ثانیه تا زمانی که این صفحه باز است انجام می‌شود؛ اجرای پس‌زمینه فعال نیست.',
                'Save your current location. Reminders are checked every 30 seconds while this page stays open; background monitoring is not enabled.',
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _checking ? null : _add,
                icon: const Icon(Icons.add_location_alt_outlined),
                label: Text(
                  english ? 'Add current location' : 'افزودن مکان فعلی',
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _checking ? null : () => _check(),
              icon: const Icon(Icons.my_location, size: 17),
              label: Text(
                _checking
                    ? (english ? 'Checking...' : 'در حال بررسی...')
                    : (english ? 'Check my location' : 'بررسی مکان من'),
              ),
            ),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _status!,
                  style: TextStyle(
                    color: AppColors.mutedOf(context),
                    fontSize: 12,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            ...rows.map(
              (row) => _ToolPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.place_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${row['title']}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Switch(
                          value: row['enabled'] == true,
                          onChanged: (v) => _saveToolRecords(
                            ref,
                            'tools.places',
                            rows
                                .map(
                                  (r) => r['id'] == row['id']
                                      ? {...r, 'enabled': v}
                                      : r,
                                )
                                .toList(),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      english
                          ? '${row['description']} · Radius ${row['radius']} m'
                          : '${row['description']} · شعاع ${faDigits(row['radius']!)} متر',
                      style: TextStyle(
                        color: AppColors.mutedOf(context),
                        fontSize: 12,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton.icon(
                            onPressed: () => _toolOpenUrl(
                              context,
                              'https://www.openstreetmap.org/?mlat=${row['latitude']}&mlon=${row['longitude']}#map=17/${row['latitude']}/${row['longitude']}',
                            ),
                            icon: const Icon(Icons.map_outlined, size: 17),
                            label: Text(english ? 'View map' : 'نمایش نقشه'),
                          ),
                        ),
                        IconButton(
                          tooltip: english ? 'Delete reminder' : 'حذف یادآور',
                          onPressed: () => _saveToolRecords(
                            ref,
                            'tools.places',
                            rows.where((r) => r['id'] != row['id']).toList(),
                          ),
                          icon: const Icon(Icons.delete_outline, size: 18),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (rows.isEmpty)
              InfoTile(
                icon: Icons.location_on_outlined,
                title: english ? 'No places saved' : 'مکانی ذخیره نشده',
                subtitle: english
                    ? 'Tap "Add current location" when you are at the spot.'
                    : 'در محل مورد نظر، افزودن مکان فعلی را بزن.',
                color: Theme.of(context).colorScheme.primary,
              ),
          ],
        ),
      ),
    );
  }
}

class _HabitsPanel extends ConsumerWidget {
  const _HabitsPanel();

  int _habitStreak(Set<String> days, DateTime now) {
    var cursor = DateTime(now.year, now.month, now.day);
    String iso(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    if (!days.contains(iso(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!days.contains(iso(cursor))) return 0;
    }
    var count = 0;
    while (days.contains(iso(cursor))) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  Future<void> _openHabitSheet(
    BuildContext context,
    WidgetRef ref,
    List<Map<String, dynamic>> rows,
    bool english, {
    Map<String, dynamic>? existing,
  }) async {
    final titleCtrl = TextEditingController(
      text: '${existing?['title'] ?? ''}',
    );
    var iconKey = '${existing?['icon'] ?? 'fire'}';
    var colorHex = '${existing?['color'] ?? '#10B981'}';
    final formKey = GlobalKey<FormState>();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _DialogControllers(
        controllers: [titleCtrl],
        child: StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
              ),
              decoration: BoxDecoration(
                color:
                    Theme.of(ctx).bottomSheetTheme.backgroundColor ??
                    Theme.of(ctx).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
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
                        color: Theme.of(ctx).dividerColor,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              existing == null
                                  ? (english ? 'New habit' : 'عادت جدید')
                                  : (english ? 'Edit habit' : 'ویرایش عادت'),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(sheetCtx, false),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                        child: Form(
                          key: formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextFormField(
                                key: const Key('tool-field-title'),
                                controller: titleCtrl,
                                maxLength: 60,
                                decoration: InputDecoration(
                                  labelText: english
                                      ? 'Habit name'
                                      : 'نام عادت',
                                ),
                                validator: (v) =>
                                    v == null || v.trim().isEmpty
                                    ? (english
                                          ? 'Enter a habit name'
                                          : 'نام عادت را وارد کن')
                                    : null,
                              ),
                              const SizedBox(height: 12),
                              IconColorPickerInline(
                                selectedIconKey: iconKey,
                                selectedColorHex: colorHex,
                                english: english,
                                onIconSelected: (k) =>
                                    setSheet(() => iconKey = k),
                                onColorSelected: (c) =>
                                    setSheet(() => colorHex = c),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const Key('tool-save'),
                          onPressed: () {
                            if (!formKey.currentState!.validate()) return;
                            Navigator.pop(sheetCtx, true);
                          },
                          child: Text(english ? 'Save' : 'ذخیره'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (saved != true) return;
    final cleanTitle = titleCtrl.text.trim();
    if (existing == null) {
      await _saveToolRecords(ref, 'tools.habits', [
        ...rows,
        {
          'id': const Uuid().v4(),
          'title': cleanTitle,
          'icon': iconKey,
          'color': colorHex,
          'days': <String>[],
        },
      ]);
    } else {
      await _saveToolRecords(
        ref,
        'tools.habits',
        rows
            .map(
              (r) => r['id'] == existing['id']
                  ? {
                      ...r,
                      'title': cleanTitle,
                      'icon': iconKey,
                      'color': colorHex,
                    }
                  : r,
            )
            .toList(),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final rows = _toolRecords(ref, 'tools.habits');
    final now = DateTime.now();
    String iso(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final today = iso(now);
    final last7Days = List.generate(
      7,
      (i) => DateTime(now.year, now.month, now.day).subtract(Duration(days: 6 - i)),
    );
    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.mutedOf(context);
    return _ToolLoading(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutlinedButton.icon(
            key: const Key('add-habit'),
            onPressed: () => _openHabitSheet(context, ref, rows, english),
            icon: const Icon(Icons.add, size: 17),
            label: Text(english ? 'New habit' : 'عادت جدید'),
          ),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                english
                    ? 'Build a small habit and practice it every day.'
                    : 'یک عادت کوچک بساز و هر روز انجامش بده.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ),
          const SizedBox(height: 8),
          ...rows.map((row) {
            final days = (row['days'] as List? ?? [])
                .map((d) => d.toString())
                .toSet();
            final doneToday = days.contains(today);
            final streak = _habitStreak(days, now);
            final customColor = resolveColorByHex(
              row['color'] as String?,
              fallback: doneToday ? primary : AppColors.amberOf(context),
            );
            final customIcon = resolveIconByKey(
              row['icon'] as String?,
              fallback: streak > 0 || doneToday
                  ? Icons.local_fire_department_rounded
                  : Icons.auto_awesome_rounded,
            );
            final accent = customColor;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
              decoration: BoxDecoration(
                color: doneToday
                    ? accent.withValues(alpha: .07)
                    : Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: doneToday
                      ? accent.withValues(alpha: .46)
                      : Theme.of(context).dividerColor,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      AnimatedScale(
                        scale: doneToday ? 1.08 : 1.0,
                        duration: const Duration(milliseconds: 200),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: .15),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            customIcon,
                            color: accent,
                            size: 19,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${row['title']}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              english
                                  ? '$streak day streak · ${days.length} total'
                                  : '${faDigits(streak)} روز متوالی · ${faDigits(days.length)} روز کل',
                              style: TextStyle(color: muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      Checkbox(
                        value: doneToday,
                        activeColor: accent,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        onChanged: (completed) async {
                          if (completed == true) {
                            days.add(today);
                          } else {
                            days.remove(today);
                          }
                          await _saveToolRecords(
                            ref,
                            'tools.habits',
                            rows
                                .map(
                                  (r) => r['id'] == row['id']
                                      ? {...r, 'days': days.toList()}
                                      : r,
                                )
                                .toList(),
                          );
                        },
                      ),
                      IconButton(
                        tooltip: english ? 'Edit habit' : 'ویرایش عادت',
                        onPressed: () => _openHabitSheet(
                          context,
                          ref,
                          rows,
                          english,
                          existing: row,
                        ),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.edit_outlined,
                          size: 17,
                          color: muted,
                        ),
                      ),
                      IconButton(
                        tooltip: english
                            ? 'Move habit to trash'
                            : 'انتقال عادت به سطل زباله',
                        onPressed: () =>
                            _trashToolRecord(ref, 'tools.habits', row, rows),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          english ? 'Last 7 days' : '۷ روز اخیر',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted, fontSize: 10.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        children: last7Days.map((day) {
                          final dayIso = iso(day);
                          final completed = days.contains(dayIso);
                          final isToday = dayIso == today;
                          return Container(
                            width: 14,
                            height: 14,
                            margin: const EdgeInsetsDirectional.only(start: 5),
                            decoration: BoxDecoration(
                              color: completed
                                  ? primary
                                  : primary.withValues(alpha: .08),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isToday
                                    ? primary
                                    : (completed
                                          ? primary
                                          : Theme.of(context).dividerColor),
                                width: isToday ? 1.6 : 1,
                              ),
                            ),
                            child: completed
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 9,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onPrimary,
                                  )
                                : null,
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ToolTrashPanel extends ConsumerWidget {
  const _ToolTrashPanel();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = _toolRecords(ref, 'tools.trash');
    return Column(
      children: rows
          .map(
            (row) => _ToolPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${row['title']}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    row['source'] == 'tools.habits'
                        ? 'عادت حذف‌شده'
                        : 'الگوی حذف‌شده',
                    style: TextStyle(
                      color: AppColors.mutedOf(context),
                      fontSize: 11,
                    ),
                  ),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          final source = '${row['source']}';
                          if (!{
                            'tools.habits',
                            'tools.templates',
                          }.contains(source)) {
                            return;
                          }
                          final current = _toolRecords(
                            ref,
                            source,
                            listen: false,
                          );
                          final restored = Map<String, dynamic>.from(
                            row['data'] as Map,
                          );
                          final db = ref.read(databaseProvider);
                          await db.transaction(() async {
                            await db.savePreference(
                              source,
                              jsonEncode([
                                ...current.where(
                                  (r) => r['id'] != restored['id'],
                                ),
                                restored,
                              ]),
                            );
                            await db.savePreference(
                              'tools.trash',
                              jsonEncode(
                                rows
                                    .where((r) => r['id'] != row['id'])
                                    .toList(),
                              ),
                            );
                          });
                          if (context.mounted) {
                            _toolNotice(context, 'بازیابی شد.');
                          }
                        },
                        icon: const Icon(Icons.restore, size: 17),
                        label: const Text('بازیابی'),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'حذف دائمی',
                        onPressed: () async {
                          if (await _toolConfirm(
                            context,
                            'برای همیشه حذف شود؟',
                          )) {
                            await _saveToolRecords(
                              ref,
                              'tools.trash',
                              rows.where((r) => r['id'] != row['id']).toList(),
                            );
                          }
                        },
                        icon: Icon(
                          Icons.delete_forever,
                          color: AppColors.redOf(context),
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}
