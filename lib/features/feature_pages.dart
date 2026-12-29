import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageFilter;
import 'package:drift/drift.dart' hide Column, View;
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import '../core/gamification/xp_pet_service.dart';
import '../core/localization/app_strings.dart';
import '../core/notifications/reminder_schedule_calculator.dart';
import '../core/theme/app_scenes.dart';
import '../core/theme/app_theme.dart';
import '../core/state/app_state.dart';
import '../core/utils/alarm_challenge.dart';
import '../core/utils/formatters.dart';
import '../core/utils/profanity_filter.dart';
import '../core/utils/study_clock.dart';
import '../core/widgets/animated_capsule.dart';
import '../core/widgets/bubble_clock.dart';
import '../core/widgets/icon_color_picker.dart';
import '../core/widgets/rahyar_logo.dart';
import '../core/widgets/scene_scaffold.dart';
import '../core/platform/platform_services.dart';
import '../core/platform/task_reminders.dart';
import '../data/online/cloud_sync_service.dart';
import '../data/online/leaderboard_repository.dart';
import '../data/online/online_backend.dart';
import '../data/local/app_database.dart';
import '../data/local/note_meta.dart';
import '../data/catalog/iran_curriculum.dart';
import '../data/catalog/iran_universities.dart';
import '../data/konkoor_db/konkoor_db.dart';
import '../data/repositories/providers.dart';
import 'alarms/alarm_editor_sheet.dart';
import 'alarms/alarm_meta.dart';
import 'alarms/alarm_sound_picker_sheet.dart';
import 'analytics/study_analytics_page.dart';
import 'gamification/xp_rules_sheet.dart';
import 'more/presentation/cycle_health_section.dart';
import 'online/account_page.dart';
import 'online/profile_setup_page.dart';
import 'online/cloud_hub_page.dart';
import 'planner/weekly_map_page.dart';
import 'study_tools/daily_coach_card.dart';
import 'study_tools/dday_sheet.dart';
import 'study_tools/study_log_sheets.dart';
import 'study_tools/study_tools_store.dart';
import 'study_tools/syllabus_page.dart';

part 'tasks/presentation/tasks_page.dart';
part 'notes/presentation/notes_page.dart';
part 'timers/presentation/timer_pages.dart';
part 'social/presentation/community_page.dart';
part 'more/presentation/more_pages.dart';
part 'more/presentation/university_directory_page.dart';
part 'profile/presentation/profile_page.dart';

Future<void> _restoreNote(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  try {
    await ref.read(databaseProvider).restoreNote(id);
  } catch (error) {
    if (context.mounted) {
      _toolNotice(
        context,
        error is StateError && error.message == 'NOTE_LIMIT'
            ? 'سقف ۱۵ یادداشت پر است؛ اول یکی را به سطل زباله منتقل کن.'
            : 'بازیابی انجام نشد؛ دوباره تلاش کن.',
      );
    }
  }
}

/// Keep dialog controllers alive until the route has finished its exit animation.
class _DialogControllers extends StatefulWidget {
  const _DialogControllers({required this.controllers, required this.child});
  final List<TextEditingController> controllers;
  final Widget child;
  @override
  State<_DialogControllers> createState() => _DialogControllersState();
}

class _DialogControllersState extends State<_DialogControllers> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

const featureTitles = <String, String>{
  'dashboard': 'داشبورد آمار',
  'quests': 'مأموریت‌ها و عادت‌ها',
  'calendar': 'تقویم جلالی',
  'weeklyMap': 'نقشه هفتگی',
  'studyTimer': 'تایمر درس',
  'league': 'مطالعهٔ همراهان',
  'projects': 'پروژه‌ها',
  'studyRoom': 'اتاق مطالعه',
  'templates': 'الگوها',
  'trash': 'سطل زباله',
  'resources': 'منابع و دروس',
  'uniRanking': 'شناخت دانشگاه‌ها',
  'chat': 'تالار گفت‌وگو',
  'focus': 'حالت تمرکز',
  'location': 'یادآور مکان',
  'smartAlarm': 'بیدار شو!',
  'period': 'چرخه سلامت',
  'profile': 'پروفایل',
  'account': 'حساب کاربری',
};

const featureTitlesEn = <String, String>{
  'dashboard': 'Progress dashboard',
  'quests': 'Quests & habits',
  'calendar': 'Jalali calendar',
  'weeklyMap': 'Weekly map',
  'studyTimer': 'Study timer',
  'league': 'Study league',
  'projects': 'Projects',
  'studyRoom': 'Study rooms',
  'templates': 'Templates',
  'trash': 'Trash',
  'resources': 'Curriculum & resources',
  'uniRanking': 'Universities',
  'chat': 'Discussion forum',
  'focus': 'Focus mode',
  'location': 'Place reminders',
  'smartAlarm': 'Smart alarm',
  'period': 'Cycle tracker',
  'profile': 'Profile',
  'account': 'Account',
};

typedef TaskConfigData = ({List<String> tags, String repeat, String? projectId});

List<String> parseTaskTags(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final seen = <String>{};
  final result = <String>[];
  for (final part in raw.split(RegExp(r'[,،\n]'))) {
    final clean = part.trim();
    if (clean.isNotEmpty && seen.add(clean)) {
      result.add(clean);
    }
  }
  return result;
}

TaskConfigData parseTaskConfig(List<AppPreference> prefs, String taskId) {
  final key = 'taskConfig:$taskId';
  for (final pref in prefs) {
    if (pref.key == key) {
      try {
        final data = jsonDecode(pref.value) as Map<String, dynamic>;
        final repeat = data['repeat'] as String? ?? 'none';
        final rawProject = (data['projectId'] as String? ?? '').trim();
        return (
          tags: parseTaskTags(data['tags'] as String?),
          repeat: repeat.isEmpty ? 'none' : repeat,
          projectId: rawProject.isEmpty ? null : rawProject,
        );
      } catch (_) {
        return (tags: const <String>[], repeat: 'none', projectId: null);
      }
    }
  }
  return (tags: const <String>[], repeat: 'none', projectId: null);
}

void openFeaturePage(BuildContext context, WidgetRef ref, String feature) {
  final english = ref.read(languageProvider);
  final title =
      (english ? featureTitlesEn[feature] : featureTitles[feature]) ?? '';
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => SceneScaffold(
        title: title,
        body: FeaturePage(feature: feature),
      ),
    ),
  );
}

int calculateActivityStreak(
  List<Task> tasks,
  List<StudySession> sessions, [
  DateTime? nowOverride,
]) {
  final now = nowOverride ?? DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final activeDays = <DateTime>{
    for (final item in sessions)
      DateTime(item.startedAt.year, item.startedAt.month, item.startedAt.day),
    for (final task in tasks)
      if (task.completed && task.completedAt != null)
        DateTime(
          task.completedAt!.year,
          task.completedAt!.month,
          task.completedAt!.day,
        ),
  };
  var cursor = activeDays.contains(today)
      ? today
      : today.subtract(const Duration(days: 1));
  var streak = 0;
  while (activeDays.contains(cursor)) {
    streak++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return streak;
}

/// Single shared Riverpod source of truth for the fixed 8-level XP, streak,
/// breakdown, and pet evolution state across ALL app screens.
final unifiedXpSnapshotProvider = Provider<XpPetSnapshot>((ref) {
  final tasks = ref.watch(tasksProvider).asData?.value ?? const <Task>[];
  final sessions =
      ref.watch(_allStudySessionsProvider).asData?.value ??
      const <StudySession>[];
  final notes = ref.watch(notesProvider).asData?.value ?? const <Note>[];
  final prefs =
      ref.watch(preferencesProvider).asData?.value ?? const <AppPreference>[];
  final schedules =
      ref.watch(allSchedulesProvider).asData?.value ?? const <DailySchedule>[];

  var completedPlannerBlocks = 0;
  final plannerActiveDates = <DateTime>[];
  for (final schedule in schedules) {
    var hasDone = false;
    for (final block in schedule.blocks) {
      if (block.isCompleted) {
        completedPlannerBlocks += 1;
        hasDone = true;
      }
    }
    if (hasDone) plannerActiveDates.add(schedule.date);
  }

  return calculateUnifiedXpPetSnapshot(
    tasks: tasks,
    sessions: sessions,
    notes: notes,
    prefs: prefs,
    completedPlannerBlocks: completedPlannerBlocks,
    plannerActiveDates: plannerActiveDates,
  );
});

class AppNavigation extends ConsumerWidget {
  const AppNavigation({
    required this.selected,
    required this.onSelect,
    super.key,
  });
  final AppTab selected;
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final s = AppStrings(english);
    final labels = english
        ? [s.tasks, s.timer, s.notes, s.social, 'More']
        : ['کارها', s.timer, 'یادداشت', s.social, s.more];
    final compact =
        MediaQuery.sizeOf(context).width < 340 ||
        MediaQuery.textScalerOf(context).scale(10.5) > 12;
    const outlinedIcons = [
      Icons.checklist_rounded,
      Icons.timer_outlined,
      Icons.sticky_note_2_outlined,
      Icons.groups_2_outlined,
      Icons.grid_view_rounded,
    ];
    const activeIcons = [
      Icons.task_alt_rounded,
      Icons.timer_rounded,
      Icons.sticky_note_2_rounded,
      Icons.groups_2_rounded,
      Icons.grid_view_rounded,
    ];
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final primary = scheme.primary;
    final secondary = Color.lerp(primary, scheme.tertiary, .42) ?? primary;
    final muted = scheme.onSurfaceVariant;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 230);
    final count = AppTab.values.length;
    final alignmentX = -1.0 + (2.0 * selected.index) / (count - 1);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      decoration: ShapeDecoration(
        shape: StadiumBorder(
          side: BorderSide(
            color: primary.withValues(alpha: dark ? .28 : .22),
          ),
        ),
        shadows: [
          BoxShadow(
            color: (dark ? Colors.black : primary).withValues(
              alpha: dark ? .42 : .16,
            ),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: ShapeDecoration(
              color: scheme.surface.withValues(alpha: dark ? .82 : .88),
              shape: StadiumBorder(
                side: BorderSide(
                  color: primary.withValues(alpha: dark ? .24 : .18),
                ),
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedAlign(
                    alignment: AlignmentDirectional(alignmentX, 0),
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    child: FractionallySizedBox(
                      widthFactor: 1 / count,
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(
                          shape: const StadiumBorder(),
                          gradient: LinearGradient(
                            begin: AlignmentDirectional.topStart,
                            end: AlignmentDirectional.bottomEnd,
                            colors: [
                              primary.withValues(alpha: dark ? .26 : .18),
                              secondary.withValues(alpha: dark ? .20 : .14),
                            ],
                          ),
                          shadows: [
                            BoxShadow(
                              color: primary.withValues(
                                alpha: dark ? .25 : .14,
                              ),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  children: List.generate(count, (index) {
                    final active = selected.index == index;
                    return Expanded(
                      child: Semantics(
                        button: true,
                        selected: active,
                        label: labels[index],
                        child: Tooltip(
                          message: labels[index],
                          child: InkWell(
                            customBorder: const StadiumBorder(),
                            onTap: () {
                              HapticFeedback.selectionClick();
                              onSelect(AppTab.values[index]);
                            },
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 2,
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  AnimatedScale(
                                    scale: active && !reduceMotion ? 1.15 : 1.0,
                                    duration: duration,
                                    curve: Curves.easeOutBack,
                                    child: Icon(
                                      active
                                          ? activeIcons[index]
                                          : outlinedIcons[index],
                                      size: 21,
                                      color: active ? primary : muted,
                                    ),
                                  ),
                                  if (!compact) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      labels[index],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: active
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                        color: active ? primary : muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PageFrame extends StatelessWidget {
  const PageFrame({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        28 + MediaQuery.paddingOf(context).bottom,
      ),
      child: child,
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {this.action, this.onTap, super.key});
  final String title;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 15, bottom: 9),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
              visualDensity: VisualDensity.compact,
            ),
            child: Text(action!),
          ),
      ],
    ),
  );
}

class StatCard extends StatelessWidget {
  const StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.countValue,
    this.countFormatter,
    super.key,
  });
  final String label, value;
  final IconData icon;
  final Color color;
  final int? countValue;
  final String Function(int value)? countFormatter;
  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final numberWidget = countValue != null && countFormatter != null
              ? AnimatedCountText(
                  value: countValue!,
                  formatter: countFormatter!,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                )
              : Text(
                  value,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                );
          final labelWidget = Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          );
          final iconBox = Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          );
          if (constraints.maxWidth >= 156) {
            return Row(
              children: [
                iconBox,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [numberWidget, labelWidget],
                  ),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              iconBox,
              const SizedBox(height: 6),
              numberWidget,
              labelWidget,
            ],
          );
        },
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
    super.key,
  });
  final IconData icon;
  final String title, subtitle, action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(23),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: [
          Icon(icon, size: 36, color: primary),
          const SizedBox(height: 9),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 13),
          OutlinedButton.icon(
            onPressed: onTap,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: Text(action),
            style: OutlinedButton.styleFrom(
              foregroundColor: primary,
              side: BorderSide(color: primary),
            ),
          ),
        ],
      ),
    );
  }
}

class InfoTile extends StatelessWidget {
  const InfoTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    super.key,
  });
  final IconData icon;
  final String title, subtitle;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(13),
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
            color: color.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 10.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
