// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_scenes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/profanity_filter.dart';
import '../../core/widgets/animated_capsule.dart';
import '../../core/widgets/rahyar_logo.dart';
import '../../core/widgets/scene_scaffold.dart';
import '../../data/local/app_database.dart';
import '../../data/online/online_backend.dart';
import '../../data/repositories/providers.dart';
import '../online/account_page.dart';
import '../online/profile_setup_page.dart';
import 'planner_notification_settings_card.dart';

/// Compatibility alias so existing callers/tests referencing AppearancePage
/// open the unified full-screen Settings & Theme Gallery page.
typedef AppearancePage = SettingsPage;

/// Dedicated full-screen Settings & Theme Gallery page opened from the gear icon.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  AppScene? _saving;

  Future<void> _selectScene(AppScene scene) async {
    if (_saving != null) return;
    setState(() => _saving = scene);
    try {
      await ref
          .read(databaseProvider)
          .savePreference('appearance.scene', scene.name);
      if (!mounted) return;
      final english = ref.read(languageProvider);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              english ? '${scene.titleEn} applied' : 'تم ${scene.title} فعال شد',
            ),
          ),
        );
    } catch (_) {
      if (mounted) {
        final english = ref.read(languageProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              english
                  ? 'Could not save the theme. Try again.'
                  : 'ذخیرهٔ تم انجام نشد؛ دوباره امتحان کن.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = null);
    }
  }

  Future<void> _setDarkMode(bool value) async {
    try {
      await ref.read(databaseProvider).savePreference('darkMode', '$value');
      ref.read(darkModeProvider.notifier).state = value;
    } catch (_) {
      if (mounted) {
        final english = ref.read(languageProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              english ? 'Could not save this setting.' : 'تنظیم ذخیره نشد.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _setLanguage(bool englishValue) async {
    try {
      await ref
          .read(databaseProvider)
          .savePreference('languageEn', '$englishValue');
      ref.read(languageProvider.notifier).state = englishValue;
    } catch (_) {
      if (mounted) {
        final english = ref.read(languageProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              english ? 'Could not save this setting.' : 'تنظیم ذخیره نشد.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scene = ref.watch(appSceneProvider);
    final dark = ref.watch(darkModeProvider);
    final english = ref.watch(languageProvider);
    final accent = dark ? scene.accent : scene.lightAccent;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final onlineEnabled = ref.watch(onlineBackendProvider) != null;
    final user = ref.watch(cloudUserProvider).asData?.value;

    return SceneScaffold(
      title: english ? 'Settings' : 'تنظیمات',
      body: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 660
              ? 3
              : (constraints.maxWidth >= 340 ? 2 : 1);
          final textExtra =
              (MediaQuery.textScalerOf(context).scale(13) - 13).clamp(0.0, 22.0);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. PROFILE FIRST (above Settings)
                      _SettingsProfileHeader(
                        accent: accent,
                        dark: dark,
                        english: english,
                        onlineEnabled: onlineEnabled,
                        user: user,
                      ),
                      const SizedBox(height: 14),
                      // 2. SETTINGS SECTION HEADER
                      Row(
                        children: [
                          Icon(Icons.tune_rounded, color: accent, size: 19),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              english ? 'Appearance & language' : 'ظاهر و زبان',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // Hero appearance & language control glass card
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: accent.withValues(alpha: dark ? .28 : .22),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        accent.withValues(alpha: .26),
                                        scene
                                            .secondaryAccent(dark)
                                            .withValues(alpha: .18),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: Icon(
                                    scene.icon,
                                    color: accent,
                                    size: 19,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    english
                                        ? '${scene.titleEn} • ${dark ? 'Dark' : 'Light'}'
                                        : '${scene.title} · ${dark ? 'حالت تیره' : 'حالت روشن'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (constraints.maxWidth >= 460)
                              Row(
                                children: [
                                  Expanded(
                                    child: AnimatedCapsuleSegmented<bool>(
                                      key: const Key('settings-brightness'),
                                      selected: dark,
                                      onChanged: _setDarkMode,
                                      segments: [
                                        CapsuleSegment<bool>(
                                          key: const Key('settings-light'),
                                          value: false,
                                          label: english ? 'Light' : 'روشن',
                                          icon: Icons.light_mode_rounded,
                                        ),
                                        CapsuleSegment<bool>(
                                          key: const Key('settings-dark'),
                                          value: true,
                                          label: english ? 'Dark' : 'تیره',
                                          icon: Icons.dark_mode_rounded,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: AnimatedCapsuleSegmented<bool>(
                                      key: const Key('settings-language'),
                                      selected: english,
                                      onChanged: _setLanguage,
                                      segments: const [
                                        CapsuleSegment<bool>(
                                          key: Key('settings-lang-fa'),
                                          value: false,
                                          label: 'فارسی',
                                          icon: Icons.translate_rounded,
                                        ),
                                        CapsuleSegment<bool>(
                                          key: Key('settings-lang-en'),
                                          value: true,
                                          label: 'English',
                                          icon: Icons.language_rounded,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              )
                            else ...[
                              AnimatedCapsuleSegmented<bool>(
                                key: const Key('settings-brightness'),
                                selected: dark,
                                onChanged: _setDarkMode,
                                segments: [
                                  CapsuleSegment<bool>(
                                    key: const Key('settings-light'),
                                    value: false,
                                    label: english ? 'Light' : 'روشن',
                                    icon: Icons.light_mode_rounded,
                                  ),
                                  CapsuleSegment<bool>(
                                    key: const Key('settings-dark'),
                                    value: true,
                                    label: english ? 'Dark' : 'تیره',
                                    icon: Icons.dark_mode_rounded,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              AnimatedCapsuleSegmented<bool>(
                                key: const Key('settings-language'),
                                selected: english,
                                onChanged: _setLanguage,
                                segments: const [
                                  CapsuleSegment<bool>(
                                    key: Key('settings-lang-fa'),
                                    value: false,
                                    label: 'فارسی',
                                    icon: Icons.translate_rounded,
                                  ),
                                  CapsuleSegment<bool>(
                                    key: Key('settings-lang-en'),
                                    value: true,
                                    label: 'English',
                                    icon: Icons.language_rounded,
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(Icons.palette_rounded, color: accent, size: 19),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              english
                                  ? 'Themes & worlds'
                                  : 'تم‌ها و دنیای پس‌زمینه',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          MiniCapsuleBadge(
                            label: english ? '7 worlds' : '۷ تم ویژه',
                            color: accent,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
                sliver: SliverGrid.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: 256 + textExtra * 3.4,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: AppScene.values.length,
                  itemBuilder: (context, index) {
                    final item = AppScene.values[index];
                    return SceneChoiceCard(
                      scene: item,
                      selected: scene == item,
                      dark: dark,
                      english: english,
                      busy: _saving == item,
                      onTap: _saving != null ? null : () => _selectScene(item),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 28 + bottomInset),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const PlannerNotificationSettingsCard(),
                          const SizedBox(height: 14),
                          if (onlineEnabled)
                            Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: ListTile(
                                leading: Icon(
                                  Icons.cloud_done_outlined,
                                  color: accent,
                                ),
                                title: Text(
                                  english
                                      ? 'Online account'
                                      : 'مدیریت حساب و ایمیل',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  user != null
                                      ? user.email
                                      : (english
                                            ? 'Email OTP sign-in for leaderboards & forum'
                                            : 'ورود ایمیلی برای لیدربوردها و تالار گفت‌وگو'),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                ),
                                onTap: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => SceneScaffold(
                                      title: english ? 'Account' : 'حساب کاربری',
                                      body: const AccountPage(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: Icon(Icons.storage_rounded, color: accent),
                              title: Text(
                                english ? 'Offline storage' : 'ذخیره‌سازی آفلاین',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                english
                                    ? 'Local SQLite & Hive CE databases • private on this device'
                                    : 'پایگاه داده محلی SQLite و Hive CE · داده‌ها روی دستگاه می‌ماند',
                              ),
                            ),
                          ),
                          Card(
                            child: ListTile(
                              leading: const RahyarLogo(size: 28),
                              title: Text(
                                english
                                    ? 'Rahyar 1.0.0'
                                    : 'راهیار · نسخه ۱.۰.۰',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                english
                                    ? 'Personal study planner & focus companion'
                                    : 'همراه برنامه‌ریزی درسی، تمرکز و رشد شخصی',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class SceneChoiceCard extends StatefulWidget {
  const SceneChoiceCard({
    required this.scene,
    required this.selected,
    required this.dark,
    this.english = false,
    this.busy = false,
    this.onTap,
    super.key,
  });

  final AppScene scene;
  final bool selected, dark, english, busy;
  final VoidCallback? onTap;

  @override
  State<SceneChoiceCard> createState() => _SceneChoiceCardState();
}

class _SceneChoiceCardState extends State<SceneChoiceCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scene = widget.scene;
    final dark = widget.dark;
    final selected = widget.selected;
    final english = widget.english;
    final accent = dark ? scene.accent : scene.lightAccent;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      button: true,
      selected: selected,
      label: english ? scene.titleEn : scene.title,
      child: AnimatedScale(
        scale: _pressed && !reduceMotion ? 0.96 : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 120),
        curve: Curves.easeOutBack,
        child: Card(
          elevation: selected ? 4 : 0,
          shadowColor: selected ? accent.withValues(alpha: .35) : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: selected ? accent : Theme.of(context).dividerColor,
              width: selected ? 2.2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('scene-${scene.name}'),
            onTap: widget.onTap,
            onTapDown: (_) {
              if (widget.onTap != null) setState(() => _pressed = true);
            },
            onTapUp: (_) => setState(() => _pressed = false),
            onTapCancel: () => setState(() => _pressed = false),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Theme(
                    data: buildAppTheme(dark: dark, scene: scene),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: SceneBackground(
                            scene: scene,
                            dark: dark,
                            preview: true,
                            progress: .2,
                          ),
                        ),
                        PositionedDirectional(
                          top: 8,
                          start: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: scene.surface(dark),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: accent.withValues(alpha: .32),
                              ),
                            ),
                            child: Text(
                              dark
                                  ? (english ? 'Dark' : 'شب')
                                  : (english ? 'Light' : 'روز'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                        ),
                        PositionedDirectional(
                          top: 8,
                          end: 8,
                          child: AnimatedContainer(
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 200),
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: selected ? accent : scene.surface(dark),
                              shape: BoxShape.circle,
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: accent.withValues(alpha: .42),
                                        blurRadius: 10,
                                      ),
                                    ]
                                  : null,
                            ),
                            child: widget.busy
                                ? SizedBox(
                                    width: 17,
                                    height: 17,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: selected
                                          ? (dark
                                                ? const Color(0xFF121018)
                                                : Colors.white)
                                          : accent,
                                    ),
                                  )
                                : Icon(
                                    selected
                                        ? Icons.check_rounded
                                        : scene.icon,
                                    color: selected
                                        ? (dark
                                              ? const Color(0xFF121018)
                                              : Colors.white)
                                        : accent,
                                    size: 18,
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              english ? scene.titleEn : scene.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: accent,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          if (selected)
                            Icon(
                              Icons.auto_awesome_rounded,
                              size: 14,
                              color: accent,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        english ? scene.descriptionEn : scene.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, height: 1.45),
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
  }
}

class _SettingsProfileHeader extends ConsumerWidget {
  const _SettingsProfileHeader({
    required this.accent,
    required this.dark,
    required this.english,
    required this.onlineEnabled,
    required this.user,
  });

  final Color accent;
  final bool dark;
  final bool english;
  final bool onlineEnabled;
  final CloudUser? user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider).asData?.value ?? <AppPreference>[];
    String pref(String key) {
      final scoped = user == null ? 'profile.$key' : 'profile.$key:${user!.id}';
      for (final p in prefs) {
        if (p.key == scoped && p.value.isNotEmpty) return p.value;
      }
      for (final p in prefs) {
        if (p.key == 'profile.$key' && p.value.isNotEmpty) return p.value;
      }
      return '';
    }

    final rawName = (user?.profile.name.isNotEmpty ?? false)
        ? user!.profile.name
        : (user?.name.isNotEmpty ?? false)
        ? user!.name
        : pref('name');
    final displayName = rawName.trim().isEmpty
        ? (english ? 'Set up your profile' : 'پروفایل کاربری')
        : maskProfanity(rawName);
    final avatar = (user?.profile.avatar.isNotEmpty ?? false)
        ? user!.profile.avatar
        : pref('avatar');
    final photoPath = (user?.profile.photoPath.isNotEmpty ?? false)
        ? user!.profile.photoPath
        : pref('photoPath');
    final grade = (user?.profile.grade.isNotEmpty ?? false)
        ? user!.profile.grade
        : pref('grade');
    final subject = (user?.profile.subject.isNotEmpty ?? false)
        ? user!.profile.subject
        : pref('subject');
    final age = user?.profile.age?.toString() ?? pref('age');
    final gender = (user?.profile.gender.isNotEmpty ?? false)
        ? user!.profile.gender
        : pref('gender');
    final lockDate = user?.profile.lockedFieldsUpdatedAt ??
        DateTime.tryParse(pref('lockedFieldsUpdatedAt'));
    final lockDays = UserProfile(lockedFieldsUpdatedAt: lockDate).remainingLockDays();

    final details = [
      if (grade.isNotEmpty) educationGradeLabel(grade, english: english),
      if (!gradeHasNoTrack(grade) && subject.isNotEmpty) maskProfanity(subject),
      if (age.isNotEmpty) english ? '$age y/o' : '${faDigits(age)} سال',
      if (gender == 'female') (english ? 'Female' : 'خانم'),
      if (gender == 'male') (english ? 'Male' : 'آقا'),
    ].join(' · ');

    return Container(
      key: const Key('settings-profile-first'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: accent.withValues(alpha: dark ? .36 : .26),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProfileAvatar(avatar: avatar, photoPath: photoPath, radius: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.isEmpty
                          ? (english
                                ? 'Complete your age, grade, gender & major'
                                : 'سن، پایه، جنسیت و رشته را تکمیل کن')
                          : details,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.mutedOf(context),
                        fontSize: 11.5,
                      ),
                    ),
                    if (lockDays > 0) ...[
                      const SizedBox(height: 5),
                      MiniCapsuleBadge(
                        label: english
                            ? 'Details locked: $lockDays d'
                            : 'قفل تغییر مشخصات: ${faDigits(lockDays)} روز',
                        color: AppColors.amberOf(context),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                key: const Key('settings-edit-profile'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileSetupPage(
                      user: user,
                      editing: true,
                    ),
                  ),
                ),
                icon: const Icon(Icons.edit_rounded, size: 17),
                label: Text(
                  english ? 'Edit profile & photo' : 'ویرایش پروفایل و عکس',
                ),
              ),
              if (onlineEnabled)
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SceneScaffold(
                        title: english ? 'Account' : 'حساب کاربری',
                        body: const AccountPage(),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.alternate_email_rounded, size: 17),
                  label: Text(
                    user != null
                        ? (english ? 'Account' : 'حساب / خروج')
                        : (english ? 'Sign in' : 'ورود با ایمیل'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
