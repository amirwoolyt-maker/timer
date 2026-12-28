// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class AppIconEntry {
  const AppIconEntry({
    required this.key,
    required this.icon,
    required this.labelFa,
    required this.labelEn,
  });

  final String key;
  final IconData icon;
  final String labelFa;
  final String labelEn;
}

/// Curated registry of 52 diverse Material icons for quests, habits,
/// weekly map slots, and projects.
const List<AppIconEntry> kAppIconRegistry = [
  AppIconEntry(
    key: 'study',
    icon: Icons.menu_book_rounded,
    labelFa: 'مطالعه',
    labelEn: 'Study',
  ),
  AppIconEntry(
    key: 'code',
    icon: Icons.code_rounded,
    labelFa: 'کدنویسی',
    labelEn: 'Code',
  ),
  AppIconEntry(
    key: 'book',
    icon: Icons.auto_stories_rounded,
    labelFa: 'کتاب',
    labelEn: 'Book',
  ),
  AppIconEntry(
    key: 'science',
    icon: Icons.science_rounded,
    labelFa: 'علوم',
    labelEn: 'Science',
  ),
  AppIconEntry(
    key: 'math',
    icon: Icons.calculate_rounded,
    labelFa: 'ریاضی',
    labelEn: 'Math',
  ),
  AppIconEntry(
    key: 'sport',
    icon: Icons.fitness_center_rounded,
    labelFa: 'ورزش',
    labelEn: 'Sport',
  ),
  AppIconEntry(
    key: 'water',
    icon: Icons.water_drop_rounded,
    labelFa: 'آب',
    labelEn: 'Water',
  ),
  AppIconEntry(
    key: 'moon',
    icon: Icons.bedtime_rounded,
    labelFa: 'خواب',
    labelEn: 'Sleep',
  ),
  AppIconEntry(
    key: 'alarm',
    icon: Icons.alarm_rounded,
    labelFa: 'زمان‌بندی',
    labelEn: 'Alarm',
  ),
  AppIconEntry(
    key: 'star',
    icon: Icons.star_rounded,
    labelFa: 'ستاره',
    labelEn: 'Star',
  ),
  AppIconEntry(
    key: 'rocket',
    icon: Icons.rocket_launch_rounded,
    labelFa: 'پرتاب',
    labelEn: 'Rocket',
  ),
  AppIconEntry(
    key: 'fire',
    icon: Icons.local_fire_department_rounded,
    labelFa: 'انگیزه',
    labelEn: 'Fire',
  ),
  AppIconEntry(
    key: 'meditation',
    icon: Icons.self_improvement_rounded,
    labelFa: 'آرامش',
    labelEn: 'Mindful',
  ),
  AppIconEntry(
    key: 'trophy',
    icon: Icons.emoji_events_rounded,
    labelFa: 'جایزه',
    labelEn: 'Trophy',
  ),
  AppIconEntry(
    key: 'music',
    icon: Icons.music_note_rounded,
    labelFa: 'موسیقی',
    labelEn: 'Music',
  ),
  AppIconEntry(
    key: 'palette',
    icon: Icons.palette_rounded,
    labelFa: 'هنر',
    labelEn: 'Art',
  ),
  AppIconEntry(
    key: 'heart',
    icon: Icons.favorite_rounded,
    labelFa: 'سلامت',
    labelEn: 'Health',
  ),
  AppIconEntry(
    key: 'brain',
    icon: Icons.psychology_rounded,
    labelFa: 'تمرکز',
    labelEn: 'Focus',
  ),
  AppIconEntry(
    key: 'bolt',
    icon: Icons.bolt_rounded,
    labelFa: 'انرژی',
    labelEn: 'Energy',
  ),
  AppIconEntry(
    key: 'check',
    icon: Icons.check_circle_rounded,
    labelFa: 'تکمیل',
    labelEn: 'Check',
  ),
  AppIconEntry(
    key: 'calendar',
    icon: Icons.calendar_month_rounded,
    labelFa: 'تقویم',
    labelEn: 'Calendar',
  ),
  AppIconEntry(
    key: 'timer',
    icon: Icons.timer_rounded,
    labelFa: 'تایمر',
    labelEn: 'Timer',
  ),
  AppIconEntry(
    key: 'language',
    icon: Icons.translate_rounded,
    labelFa: 'زبان',
    labelEn: 'Language',
  ),
  AppIconEntry(
    key: 'writing',
    icon: Icons.edit_note_rounded,
    labelFa: 'یادداشت',
    labelEn: 'Writing',
  ),
  AppIconEntry(
    key: 'target',
    icon: Icons.track_changes_rounded,
    labelFa: 'هدف',
    labelEn: 'Target',
  ),
  AppIconEntry(
    key: 'leaf',
    icon: Icons.eco_rounded,
    labelFa: 'رشد',
    labelEn: 'Growth',
  ),
  AppIconEntry(
    key: 'physics',
    icon: Icons.wb_sunny_rounded,
    labelFa: 'فیزیک',
    labelEn: 'Physics',
  ),
  AppIconEntry(
    key: 'chemistry',
    icon: Icons.biotech_rounded,
    labelFa: 'شیمی',
    labelEn: 'Chemistry',
  ),
  AppIconEntry(
    key: 'biology',
    icon: Icons.grass_rounded,
    labelFa: 'زیست',
    labelEn: 'Biology',
  ),
  AppIconEntry(
    key: 'geometry',
    icon: Icons.change_history_rounded,
    labelFa: 'هندسه',
    labelEn: 'Geometry',
  ),
  AppIconEntry(
    key: 'stats',
    icon: Icons.bar_chart_rounded,
    labelFa: 'آمار و احتمال',
    labelEn: 'Statistics',
  ),
  AppIconEntry(
    key: 'literature',
    icon: Icons.history_edu_rounded,
    labelFa: 'ادبیات',
    labelEn: 'Literature',
  ),
  AppIconEntry(
    key: 'globe',
    icon: Icons.public_rounded,
    labelFa: 'جغرافیا / زبان',
    labelEn: 'World',
  ),
  AppIconEntry(
    key: 'exam',
    icon: Icons.assignment_turned_in_rounded,
    labelFa: 'آزمون',
    labelEn: 'Exam',
  ),
  AppIconEntry(
    key: 'review',
    icon: Icons.replay_rounded,
    labelFa: 'مرور',
    labelEn: 'Review',
  ),
  AppIconEntry(
    key: 'homework',
    icon: Icons.home_work_rounded,
    labelFa: 'مشق شب',
    labelEn: 'Homework',
  ),
  AppIconEntry(
    key: 'rest',
    icon: Icons.coffee_rounded,
    labelFa: 'استراحت',
    labelEn: 'Break',
  ),
  AppIconEntry(
    key: 'school',
    icon: Icons.school_rounded,
    labelFa: 'مدرسه / دانشگاه',
    labelEn: 'School',
  ),
  AppIconEntry(
    key: 'laptop',
    icon: Icons.laptop_mac_rounded,
    labelFa: 'کامپیوتر',
    labelEn: 'Computer',
  ),
  AppIconEntry(
    key: 'lightbulb',
    icon: Icons.lightbulb_rounded,
    labelFa: 'ایده',
    labelEn: 'Idea',
  ),
  AppIconEntry(
    key: 'bookmark',
    icon: Icons.bookmark_rounded,
    labelFa: 'نشانک',
    labelEn: 'Bookmark',
  ),
  AppIconEntry(
    key: 'clock',
    icon: Icons.schedule_rounded,
    labelFa: 'ساعت',
    labelEn: 'Schedule',
  ),
  AppIconEntry(
    key: 'run',
    icon: Icons.directions_run_rounded,
    labelFa: 'دویدن',
    labelEn: 'Running',
  ),
  AppIconEntry(
    key: 'bike',
    icon: Icons.pedal_bike_rounded,
    labelFa: 'دوچرخه',
    labelEn: 'Cycling',
  ),
  AppIconEntry(
    key: 'food',
    icon: Icons.restaurant_rounded,
    labelFa: 'تغذیه',
    labelEn: 'Nutrition',
  ),
  AppIconEntry(
    key: 'headphones',
    icon: Icons.headphones_rounded,
    labelFa: 'پادکست',
    labelEn: 'Audio',
  ),
  AppIconEntry(
    key: 'camera',
    icon: Icons.camera_alt_rounded,
    labelFa: 'عکاسی',
    labelEn: 'Camera',
  ),
  AppIconEntry(
    key: 'brush',
    icon: Icons.brush_rounded,
    labelFa: 'نقاشی',
    labelEn: 'Draw',
  ),
  AppIconEntry(
    key: 'diamond',
    icon: Icons.diamond_rounded,
    labelFa: 'ویژه',
    labelEn: 'Special',
  ),
  AppIconEntry(
    key: 'flag',
    icon: Icons.flag_rounded,
    labelFa: 'نقطه عطف',
    labelEn: 'Milestone',
  ),
  AppIconEntry(
    key: 'crown',
    icon: Icons.workspace_premium_rounded,
    labelFa: 'مدال',
    labelEn: 'Premium',
  ),
  AppIconEntry(
    key: 'pet',
    icon: Icons.pets_rounded,
    labelFa: 'پت همراه',
    labelEn: 'Pet',
  ),
];

/// Curated vibrant color hex presets (12 colors).
const List<String> kAppColorPresets = [
  '#10B981',
  '#6366F1',
  '#F59E0B',
  '#EC4899',
  '#06B6D4',
  '#8B5CF6',
  '#EF4444',
  '#14B8A6',
  '#3B82F6',
  '#F97316',
  '#84CC16',
  '#E11D48',
];

IconData resolveIconByKey(
  String? key, {
  IconData fallback = Icons.star_rounded,
}) {
  if (key == null || key.isEmpty) return fallback;
  for (final entry in kAppIconRegistry) {
    if (entry.key == key) return entry.icon;
  }
  return fallback;
}

Color resolveColorByHex(
  String? hex, {
  Color fallback = const Color(0xFF10B981),
}) {
  if (hex == null || hex.trim().isEmpty) return fallback;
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

/// Interactive visual picker for selecting any of the 52 icons and 12 colors.
class IconColorPickerInline extends StatelessWidget {
  const IconColorPickerInline({
    required this.selectedIconKey,
    required this.selectedColorHex,
    required this.onIconSelected,
    required this.onColorSelected,
    this.english = false,
    super.key,
  });

  final String selectedIconKey;
  final String selectedColorHex;
  final ValueChanged<String> onIconSelected;
  final ValueChanged<String> onColorSelected;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final activeColor = resolveColorByHex(
      selectedColorHex,
      fallback: Theme.of(context).colorScheme.primary,
    );
    final surface = Theme.of(context).colorScheme.surface;
    final divider = Theme.of(context).dividerColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          english ? 'Color' : 'رنگ',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final hex in kAppColorPresets)
              _ColorSwatchButton(
                key: Key('color-option-$hex'),
                hex: hex,
                selected: selectedColorHex.toUpperCase() == hex.toUpperCase(),
                onTap: () => onColorSelected(hex),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          english ? 'Icon' : 'نماد',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in kAppIconRegistry)
              _IconTileButton(
                key: Key('icon-option-${entry.key}'),
                entry: entry,
                selected: selectedIconKey == entry.key,
                activeColor: activeColor,
                surface: surface,
                divider: divider,
                english: english,
                onTap: () => onIconSelected(entry.key),
              ),
          ],
        ),
      ],
    );
  }
}

class _ColorSwatchButton extends StatelessWidget {
  const _ColorSwatchButton({
    required this.hex,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String hex;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = resolveColorByHex(hex);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : Colors.transparent,
            width: 2.5,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: .42),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: selected
            ? Icon(
                Icons.check_rounded,
                size: 16,
                color: AppColors.onColor(color),
              )
            : null,
      ),
    );
  }
}

class _IconTileButton extends StatelessWidget {
  const _IconTileButton({
    required this.entry,
    required this.selected,
    required this.activeColor,
    required this.surface,
    required this.divider,
    required this.english,
    required this.onTap,
    super.key,
  });

  final AppIconEntry entry;
  final bool selected;
  final Color activeColor;
  final Color surface;
  final Color divider;
  final bool english;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: english ? entry.labelEn : entry.labelFa,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: selected ? activeColor.withValues(alpha: .16) : surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? activeColor : divider,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Icon(
            entry.icon,
            size: 20,
            color: selected
                ? activeColor
                : Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
