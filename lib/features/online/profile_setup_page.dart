// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/profanity_filter.dart';
import '../../core/widgets/animated_capsule.dart';
import '../../core/widgets/scene_scaffold.dart';
import '../../data/online/online_backend.dart';
import '../../data/repositories/providers.dart';
import '../appearance/appearance_page.dart';
import 'avatar_photo_editor.dart';
import 'profile_avatar.dart';
export 'profile_avatar.dart';

/// One form is shared by first sign-in and subsequent profile editing.
/// - Age, grade, gender, and track/major (except elementary) are mandatory.
/// - Elementary students have no track/major field.
/// - University students can pick or type a custom major.
/// - Display name and profile photo are editable anytime; locked fields once every 30 days.
/// - Display name and custom major are filtered against obfuscated profanity.
class ProfileSetupPage extends ConsumerStatefulWidget {
  const ProfileSetupPage({this.user, this.editing = false, super.key});
  final CloudUser? user;
  final bool editing;
  @override
  ConsumerState<ProfileSetupPage> createState() => _ProfileSetupPageState();
}

class _ProfileSetupPageState extends ConsumerState<ProfileSetupPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _age = TextEditingController(),
      _subject = TextEditingController();
  String? _grade, _gender, _avatar, _error;
  String _photoPath = '';
  DateTime? _lockedUpdatedAt;
  UserProfile _initialProfile = const UserProfile();
  bool _busy = false, _loaded = false;

  bool get _lockedFieldsFrozen {
    if (!widget.editing || _lockedUpdatedAt == null) return false;
    return _initialProfile.remainingLockDays() > 0;
  }

  /// Legacy accounts saved with '' or 'unspecified' gender can pick a real gender once
  /// without being trapped by the 30-day lock.
  bool get _legacyUnspecifiedGender =>
      widget.editing &&
      !const ['female', 'male'].contains(_initialProfile.gender);

  int get _remainingLockDays =>
      widget.editing ? _initialProfile.remainingLockDays() : 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = widget.user;
    var p = user?.profile ?? const UserProfile();
    try {
      final db = ref.read(databaseProvider);
      final rows = await db.select(db.appPreferences).get();
      final values = {for (final row in rows) row.key: row.value};
      String local(String key) =>
          values[user == null ? 'profile.$key' : 'profile.$key:${user.id}'] ??
          '';
      final localLock = DateTime.tryParse(local('lockedFieldsUpdatedAt'));
      p = UserProfile(
        name: p.name.isNotEmpty
            ? p.name
            : (user?.name.isNotEmpty ?? false)
            ? user!.name
            : local('name'),
        age: p.age ?? int.tryParse(local('age')),
        grade: p.grade.isNotEmpty ? p.grade : local('grade'),
        gender: p.gender.isNotEmpty ? p.gender : local('gender'),
        avatar: p.avatar.isNotEmpty ? p.avatar : local('avatar'),
        subject: p.subject.isNotEmpty ? p.subject : local('subject'),
        photoPath: p.photoPath.isNotEmpty ? p.photoPath : local('photoPath'),
        lockedFieldsUpdatedAt: p.lockedFieldsUpdatedAt ?? localLock,
      );
    } catch (_) {
      // A cache problem must not prevent completing a real account profile.
    }
    if (!mounted) return;
    _initialProfile = p;
    _lockedUpdatedAt = p.lockedFieldsUpdatedAt;
    _name.text = p.name;
    _age.text = p.age?.toString() ?? '';
    _subject.text = gradeHasNoTrack(p.grade) ? '' : p.subject;
    setState(() {
      _grade = educationGrades.containsKey(p.grade) ? p.grade : null;
      _gender = const ['female', 'male'].contains(p.gender) ? p.gender : null;
      _avatar = profileAvatars.containsKey(p.avatar) ? p.avatar : 'fox';
      _photoPath = p.photoPath;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _age.dispose();
    _subject.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final en = ref.read(languageProvider);
    final userId = widget.user?.id ?? 'local';
    final path = await AvatarPhotoEditor.pickAndEdit(
      context,
      source: source,
      outputName: 'avatar_$userId',
      english: en,
    );
    if (path != null && mounted) {
      setState(() {
        _photoPath = path;
        _error = null;
      });
    }
  }

  Future<void> _showPhotoSourceSheet() async {
    final en = ref.read(languageProvider);
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                en ? 'Profile photo' : 'عکس پروفایل',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.photo_library_rounded),
                title: Text(en ? 'Choose from gallery' : 'انتخاب از گالری و تنظیم حرفه‌ای'),
                onTap: () => Navigator.of(ctx).pop('gallery'),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_rounded),
                title: Text(en ? 'Take a photo' : 'گرفتن عکس با دوربین'),
                onTap: () => Navigator.of(ctx).pop('camera'),
              ),
              if (_photoPath.isNotEmpty)
                ListTile(
                  leading: Icon(Icons.delete_outline, color: AppColors.redOf(ctx)),
                  title: Text(
                    en ? 'Remove custom photo' : 'حذف عکس و بازگشت به آواتار',
                    style: TextStyle(color: AppColors.redOf(ctx)),
                  ),
                  onTap: () => Navigator.of(ctx).pop('remove'),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'remove') {
      setState(() => _photoPath = '');
    } else if (choice == 'gallery') {
      await _pickPhoto(ImageSource.gallery);
    } else if (choice == 'camera') {
      await _pickPhoto(ImageSource.camera);
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final en = ref.read(languageProvider);
    if ((_avatar == null || _avatar!.isEmpty) && _photoPath.isEmpty) {
      setState(
        () => _error = en
            ? 'Choose an avatar or upload a photo.'
            : 'یک آواتار انتخاب کن یا عکس پروفایل بگذار.',
      );
      return;
    }

    final grade = _grade!;
    final gender = _gender!;
    final age = int.tryParse(normalizeEmailCode(_age.text));
    final rawSubject = gradeHasNoTrack(grade) ? '' : _subject.text.trim();
    final maskedName = maskProfanity(_name.text.trim());
    final maskedSubject = maskProfanity(rawSubject);

    final genderChangedFromReal =
        !_legacyUnspecifiedGender && _initialProfile.gender != gender;
    final choseRealGender =
        _legacyUnspecifiedGender && _initialProfile.gender != gender;
    final lockedChanged =
        !widget.editing ||
        _initialProfile.age != age ||
        _initialProfile.grade != grade ||
        genderChangedFromReal ||
        _initialProfile.subject.trim() != maskedSubject;

    if (widget.editing && lockedChanged && _lockedFieldsFrozen) {
      setState(
        () => _error = en
            ? 'Age, grade, gender, and major can only change once every 30 days ($_remainingLockDays days left).'
            : 'سن، پایه، جنسیت و رشته هر ماه فقط ۱ بار قابل تغییرند (${faDigits(_remainingLockDays)} روز دیگر مانده).',
      );
      return;
    }

    final newLockTimestamp = (lockedChanged || choseRealGender)
        ? DateTime.now()
        : _lockedUpdatedAt;

    final profile = UserProfile(
      name: maskedName,
      age: age,
      grade: grade,
      gender: gender,
      avatar: _avatar ?? 'fox',
      subject: maskedSubject,
      photoPath: _photoPath,
      lockedFieldsUpdatedAt: newLockTimestamp,
    );

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final db = ref.read(databaseProvider);
      final backend = ref.read(onlineBackendProvider);
      if (widget.user != null) {
        if (backend == null) {
          setState(
            () => _error = en
                ? 'Online service is not configured.'
                : 'اتصال حساب فعال نیست. برای ویرایش پروفایل، تنظیمات سرویس آنلاین را بررسی کن.',
          );
          return;
        }
        await backend.updateProfile(profile);
        // Mirror local photo path & lock timestamp per user for fast offline rendering.
        await db.savePreference(
          'profile.photoPath:${widget.user!.id}',
          profile.photoPath,
        );
        if (newLockTimestamp != null) {
          await db.savePreference(
            'profile.lockedFieldsUpdatedAt:${widget.user!.id}',
            newLockTimestamp.toIso8601String(),
          );
        }
        ref.invalidate(cloudUserProvider);
      } else {
        await db.transaction(() async {
          for (final entry in profile.toMap().entries) {
            await db.savePreference(
              'profile.${entry.key}',
              '${entry.value ?? ''}',
            );
          }
          if (gradeHasNoTrack(grade)) {
            await db.savePreference('profile.subject', '');
          }
          await db.savePreference('profile.photoPath', profile.photoPath);
          if (newLockTimestamp != null) {
            await db.savePreference(
              'profile.lockedFieldsUpdatedAt',
              newLockTimestamp.toIso8601String(),
            );
          }
        });
      }
      if (!mounted) return;
      if (widget.editing) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = onlineError(error, english: en));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(languageProvider);
    final scheme = Theme.of(context).colorScheme;
    final muted = AppColors.mutedOf(context);
    final grade = _grade ?? '';
    final isElem = gradeHasNoTrack(grade);
    final isHighSchool = const {'10', '11', '12'}.contains(grade);
    final isUni = gradeIsUniversity(grade);
    final frozen = _lockedFieldsFrozen;
    final nameHasBad = containsProfanity(_name.text);
    final majorHasBad = !isElem && containsProfanity(_subject.text);

    return SceneScaffold(
      title: widget.editing
          ? (english ? 'Edit profile' : 'ویرایش پروفایل')
          : null,
      actions: widget.editing
          ? [
              IconButton(
                key: const Key('open-settings'),
                tooltip: english ? 'Settings' : 'تنظیمات',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
                ),
                icon: const Icon(Icons.settings_rounded, size: 22),
              ),
            ]
          : null,
      maxWidth: 540,
      body: SafeArea(
        bottom: false,
        child: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  20,
                  widget.editing ? 12 : 20,
                  20,
                  32 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!widget.editing) ...[
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: IconButton(
                            key: const Key('open-settings'),
                            tooltip: english ? 'Settings' : 'تنظیمات',
                            style: IconButton.styleFrom(
                              backgroundColor: scheme.surface,
                            ),
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const SettingsPage(),
                              ),
                            ),
                            icon: const Icon(Icons.settings_rounded, size: 22),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          english
                              ? 'PROFILE SETUP'
                              : 'تکمیل پروفایل شخصی راهیار',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: scheme.primary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        english ? 'Make Rahyar yours' : 'راهیارت را شخصی کن',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        english
                            ? 'Upload your own photo or pick an avatar.'
                            : 'عکس خودت را بارگذاری و تنظیم کن یا یک آواتار انتخاب کن.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 12.5),
                      ),
                      const SizedBox(height: 18),
                      Center(
                        child: Stack(
                          children: [
                            InkWell(
                              onTap: _busy ? null : _showPhotoSourceSheet,
                              customBorder: const CircleBorder(),
                              child: ProfileAvatar(
                                avatar: _avatar ?? 'fox',
                                photoPath: _photoPath,
                                radius: 46,
                              ),
                            ),
                            PositionedDirectional(
                              bottom: 0,
                              end: 0,
                              child: InkWell(
                                key: const Key('profile-photo-upload'),
                                onTap: _busy ? null : _showPhotoSourceSheet,
                                customBorder: const CircleBorder(),
                                child: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: scheme.primary,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: scheme.surface,
                                      width: 2.5,
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.camera_alt_rounded,
                                    size: 16,
                                    color: scheme.onPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Center(
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _showPhotoSourceSheet,
                          icon: const Icon(Icons.tune_rounded, size: 17),
                          label: Text(
                            _photoPath.isEmpty
                                ? (english
                                      ? 'Upload & edit photo'
                                      : 'بارگذاری و ویرایش حرفه‌ای عکس')
                                : (english
                                      ? 'Change or edit photo'
                                      : 'تغییر یا حذف عکس پروفایل'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 10,
                        runSpacing: 10,
                        children: profileAvatars.entries
                            .map(
                              (entry) => Semantics(
                                selected:
                                    _photoPath.isEmpty && _avatar == entry.key,
                                button: true,
                                label:
                                    '${english ? 'Avatar' : 'آواتار'} ${entry.value.label}',
                                child: Tooltip(
                                  message: entry.value.label,
                                  child: InkWell(
                                    key: Key('avatar-${entry.key}'),
                                    borderRadius: BorderRadius.circular(17),
                                    onTap: _busy
                                        ? null
                                        : () => setState(() {
                                            _avatar = entry.key;
                                            _photoPath = '';
                                          }),
                                    child: AnimatedContainer(
                                      duration:
                                          MediaQuery.disableAnimationsOf(
                                            context,
                                          )
                                          ? Duration.zero
                                          : const Duration(milliseconds: 150),
                                      width: 48,
                                      height: 48,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color:
                                            (_photoPath.isEmpty &&
                                                _avatar == entry.key)
                                            ? scheme.primaryContainer
                                            : scheme.surface,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color:
                                              (_photoPath.isEmpty &&
                                                  _avatar == entry.key)
                                              ? scheme.primary
                                              : Theme.of(context).dividerColor,
                                          width:
                                              (_photoPath.isEmpty &&
                                                  _avatar == entry.key)
                                              ? 2
                                              : 1,
                                        ),
                                      ),
                                      child: AvatarGlyph(
                                        avatar: entry.key,
                                        size: 36,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 20),
                      if (frozen) ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.amberOf(
                              context,
                            ).withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.amberOf(
                                context,
                              ).withValues(alpha: .42),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.lock_clock_rounded,
                                color: AppColors.amberOf(context),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Only display name and photo can be edited now. Age, grade, gender & major unlock in $_remainingLockDays days.'
                                      : 'نام نمایشی و عکس همیشه قابل تغییرند؛ سن، پایه، جنسیت و رشته هر ماه فقط ۱ بار قابل ویرایش‌اند (${faDigits(_remainingLockDays)} روز باقی‌مانده).',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    height: 1.65,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        key: const Key('onboarding-name'),
                        controller: _name,
                        enabled: !_busy,
                        maxLength: 60,
                        scrollPadding: const EdgeInsets.only(bottom: 130),
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Display name (editable anytime)'
                              : 'نام نمایشی (همیشه قابل تغییر)',
                          prefixIcon: const Icon(Icons.person_outline_rounded),
                          helperText: nameHasBad
                              ? (english
                                    ? 'Inappropriate words will be masked as ***'
                                    : 'کلمات نامناسب به‌صورت خودکار با ستاره (*) نمایش داده می‌شوند.')
                              : (english
                                    ? 'Visible in leaderboards and community'
                                    : 'این نام در لیدربوردها و فضای همراهان نمایش داده می‌شود'),
                        ),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? (english ? 'Enter your name' : 'نامت را وارد کن')
                            : value.trim().length > 60
                            ? (english
                                  ? 'Use at most 60 characters'
                                  : 'نام حداکثر ۶۰ نویسه باشد')
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('onboarding-age'),
                        controller: _age,
                        enabled: !_busy && !frozen,
                        scrollPadding: const EdgeInsets.only(bottom: 130),
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        inputFormatters: [LengthLimitingTextInputFormatter(3)],
                        decoration: InputDecoration(
                          labelText: english ? 'Age *' : 'سن *',
                          suffixText: english ? 'years' : 'سال',
                          prefixIcon: const Icon(Icons.cake_outlined),
                        ),
                        validator: (value) {
                          final age = int.tryParse(
                            normalizeEmailCode(value ?? ''),
                          );
                          return age == null || age < 6 || age > 100
                              ? (english
                                    ? 'Enter an age from 6 to 100'
                                    : 'سن را بین ۶ تا ۱۰۰ سال وارد کن')
                              : null;
                        },
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        key: const Key('onboarding-grade'),
                        isExpanded: true,
                        menuMaxHeight: 300,
                        initialValue: _grade,
                        decoration: InputDecoration(
                          labelText: english
                              ? 'Education level *'
                              : 'پایهٔ تحصیلی *',
                          prefixIcon: const Icon(Icons.school_outlined),
                        ),
                        items: educationGrades.entries
                            .map(
                              (entry) => DropdownMenuItem(
                                value: entry.key,
                                child: Text(
                                  educationGradeLabel(
                                    entry.key,
                                    english: english,
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (_busy || frozen)
                            ? null
                            : (value) => setState(() {
                                _grade = value;
                                if (value != null && gradeHasNoTrack(value)) {
                                  _subject.clear();
                                }
                              }),
                        validator: (value) => value == null
                            ? (english
                                  ? 'Choose a level'
                                  : 'پایه‌ات را انتخاب کن')
                            : null,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        key: const Key('onboarding-gender'),
                        isExpanded: true,
                        menuMaxHeight: 300,
                        initialValue: _gender,
                        decoration: InputDecoration(
                          labelText: english ? 'Gender *' : 'جنسیت *',
                          prefixIcon: const Icon(Icons.badge_outlined),
                          helperText: english
                              ? 'Cycle Health tracker is enabled for female users only.'
                              : 'بخش چرخهٔ سلامت فقط برای کاربران خانم فعال می‌شود.',
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'female',
                            child: Text(english ? 'Female' : 'خانم / دختر'),
                          ),
                          DropdownMenuItem(
                            value: 'male',
                            child: Text(english ? 'Male' : 'آقا / پسر'),
                          ),
                        ],
                        onChanged: (_busy || (frozen && !_legacyUnspecifiedGender))
                            ? null
                            : (value) => setState(() => _gender = value),
                        validator: (value) => value == null
                            ? (english
                                  ? 'Choose gender'
                                  : 'جنسیت را انتخاب کن')
                            : null,
                      ),
                      // Elementary students have NO track/major field.
                      if (!isElem && grade.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        if (isHighSchool)
                          DropdownButtonFormField<String>(
                            key: const Key('onboarding-track'),
                            isExpanded: true,
                            menuMaxHeight: 280,
                            initialValue: highSchoolTracks.containsKey(
                                  _subject.text.trim(),
                                )
                                ? _subject.text.trim()
                                : null,
                            decoration: InputDecoration(
                              labelText: english ? 'Study track *' : 'رشتهٔ تحصیلی *',
                              prefixIcon: const Icon(Icons.auto_stories_outlined),
                            ),
                            items: highSchoolTracks.entries
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e.key,
                                    child: Text(english ? e.value : e.key),
                                  ),
                                )
                                .toList(),
                            onChanged: (_busy || frozen)
                                ? null
                                : (v) => setState(() => _subject.text = v ?? ''),
                            validator: (v) => (v == null || v.trim().isEmpty)
                                ? (english
                                      ? 'Select your study track'
                                      : 'رشتهٔ تحصیلی را انتخاب کن')
                                : null,
                          )
                        else ...[
                          if (isUni) ...[
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: universityMajorSuggestions
                                  .take(8)
                                  .map(
                                    (major) => AnimatedCapsule(
                                      label: major,
                                      selected: _subject.text.trim() == major,
                                      onTap: (_busy || frozen)
                                          ? null
                                          : () => setState(
                                              () => _subject.text = major,
                                            ),
                                    ),
                                  )
                                  .toList(),
                            ),
                            const SizedBox(height: 10),
                          ],
                          TextFormField(
                            key: const Key('onboarding-major'),
                            controller: _subject,
                            enabled: !_busy && !frozen,
                            maxLength: 60,
                            scrollPadding: const EdgeInsets.only(bottom: 130),
                            onChanged: (_) => setState(() {}),
                            validator: (value) {
                              final trimmed = value?.trim() ?? '';
                              if (isUni && trimmed.isEmpty) {
                                return english
                                    ? 'Enter your university major'
                                    : 'نام رشتهٔ دانشگاهی خودت را بنویس';
                              }
                              if (trimmed.length > 60) {
                                return english
                                    ? 'Use at most 60 characters'
                                    : 'رشته حداکثر ۶۰ نویسه باشد';
                              }
                              return null;
                            },
                            decoration: InputDecoration(
                              labelText: isUni
                                  ? (english
                                        ? 'University major (custom) *'
                                        : 'نام رشتهٔ دانشگاهی *')
                                  : (english
                                        ? 'Field of study (optional)'
                                        : 'رشته / گرایش (اختیاری)'),
                              prefixIcon: const Icon(
                                Icons.auto_stories_outlined,
                              ),
                              helperText: majorHasBad
                                  ? (english
                                        ? 'Inappropriate words will be masked as ***'
                                        : 'کلمات نامناسب به‌صورت خودکار با ستاره (*) نمایش داده می‌شوند.')
                                  : null,
                            ),
                          ),
                        ],
                      ],
                      if (isElem)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            english
                                ? 'Elementary level does not require a study track.'
                                : 'مقطع ابتدایی رشتهٔ تحصیلی ندارد.',
                            style: TextStyle(color: muted, fontSize: 11.5),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer.withValues(alpha: .32),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          english
                              ? 'Your personal details stay private. Age, grade, gender & major can be changed once every 30 days. Display name and photo can be updated anytime.'
                              : 'اطلاعات شخصی خصوصی می‌مانند. سن، پایه، جنسیت و رشته هر ۳۰ روز فقط ۱ بار قابل تغییرند؛ اما نام نمایشی و عکس پروفایل همیشه قابل ویرایش‌اند.',
                          style: const TextStyle(fontSize: 11, height: 1.85),
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _error!,
                              style: TextStyle(color: scheme.error),
                            ),
                          ),
                        ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        key: const Key('profile-save'),
                        onPressed: _busy ? null : _save,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check_rounded),
                        label: Text(
                          _busy
                              ? (english ? 'Saving…' : 'در حال ذخیره…')
                              : widget.editing
                              ? (english ? 'Save changes' : 'ذخیرهٔ تغییرات')
                              : (english
                                    ? 'Start my journey'
                                    : 'شروع کن؛ آماده‌ام'),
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
