part of '../../feature_pages.dart';

String profileGenderKey(WidgetRef ref) {
  final userId = ref.read(cloudUserProvider).asData?.value?.id;
  return userId == null ? 'profile.gender' : 'profile.gender:$userId';
}

String profilePreference(WidgetRef ref, String key, [String fallback = '']) {
  final user = ref.watch(cloudUserProvider).asData?.value;
  final plain = key.replaceFirst('profile.', '');
  if (user != null && !plain.contains(':')) {
    final value = user.profile.toMap()[plain];
    if (value != null && '$value'.isNotEmpty) return '$value';
    if (plain == 'name' && user.name.isNotEmpty) return user.name;
    key = '$key:${user.id}';
  }
  final values =
      ref.watch(preferencesProvider).asData?.value ?? <AppPreference>[];
  for (final value in values) {
    if (value.key == key) return value.value;
  }
  return fallback;
}

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(languageProvider);
    final name = profilePreference(
      ref,
      'profile.name',
      english ? 'Your profile' : 'پروفایل من',
    );
    final grade = profilePreference(ref, 'profile.grade');
    final subject = profilePreference(ref, 'profile.subject');
    final gender = profilePreference(ref, 'profile.gender');
    final age = profilePreference(ref, 'profile.age');
    final avatar = profilePreference(ref, 'profile.avatar');
    final photoPath = profilePreference(ref, 'profile.photoPath');
    final user = ref.watch(cloudUserProvider).asData?.value;
    return PageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: ListTile(
              leading: Icon(
                Icons.cloud_done_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                english ? 'Online account' : 'حساب آنلاین و ورود ایمیلی',
              ),
              subtitle: Text(
                english
                    ? 'Email code • shared community'
                    : 'کد یک‌بارمصرف ایمیلی • فضای مشترک همراهان',
              ),
              trailing: const Icon(Icons.chevron_right),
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
          const SizedBox(height: 12),
          if (user?.isOffline ?? false)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                english
                    ? 'Offline mode: showing your saved profile. Connect to the internet to edit your online account.'
                    : 'حالت آفلاین؛ پروفایل ذخیره‌شده نمایش داده می‌شود. برای ویرایش اطلاعات حساب، به اینترنت وصل شو.',
                style: const TextStyle(height: 1.8),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  ProfileAvatar(avatar: avatar, photoPath: photoPath),
                  const SizedBox(height: 12),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    [
                      if (grade.isNotEmpty)
                        educationGradeLabel(grade, english: english),
                      if (subject.isNotEmpty) subject,
                      if (age.isNotEmpty)
                        english ? '$age years' : '${faDigits(age)} سال',
                      if (gender.isNotEmpty)
                        english
                            ? {
                                    'female': 'Female',
                                    'male': 'Male',
                                    'unspecified': 'Prefer not to say',
                                  }[gender] ??
                                  ''
                            : {
                                    'female': 'دختر / زن',
                                    'male': 'پسر / مرد',
                                    'unspecified': 'جنسیت: اعلام‌نشده',
                                  }[gender] ??
                                  '',
                    ].join(' · '),
                    style: TextStyle(color: AppColors.mutedOf(context)),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => _editProfile(context, ref),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: Text(
                      english
                          ? 'Edit education and profile'
                          : 'ویرایش پروفایل و اطلاعات تحصیلی',
                    ),
                  ),
                ],
              ),
            ),
          ),
          SectionTitle(
            english ? 'My books' : 'کتاب‌های من',
            action: english ? 'Add book' : 'افزودن کتاب',
            onTap: () => _editBook(context, ref),
          ),
          Text(
            english
                ? 'Saved books are available to your study timer.'
                : 'کتاب‌ها ذخیره می‌شوند و در تایمر درس قابل انتخاب‌اند.',
            style: TextStyle(color: AppColors.mutedOf(context), fontSize: 12),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('pick-curriculum-book'),
            onPressed: () => _pickFromCurriculum(context, ref, grade, subject),
            icon: const Icon(Icons.auto_stories_outlined, size: 18),
            label: Text(
              english
                  ? 'Add from Iranian curriculum (General & Specialized)'
                  : 'افزودن از کتاب‌های رسمی ایران (عمومی و تخصصی)',
            ),
          ),
          const SizedBox(height: 12),
          ref
              .watch(booksProvider)
              .when(
                data: (books) => books.isEmpty
                    ? EmptyState(
                        icon: Icons.menu_book_outlined,
                        title: english
                            ? 'Your bookshelf is empty'
                            : 'کتابخانه‌ات منتظر اولین کتاب است',
                        subtitle: english
                            ? 'Add any school or university book.'
                            : 'کتاب درسی یا دانشگاهی خودت را اضافه کن.',
                        action: english ? 'Add book' : 'افزودن کتاب',
                        onTap: () => _editBook(context, ref),
                      )
                    : Column(
                        children: books
                            .map(
                              (book) => Card(
                                margin: const EdgeInsets.only(bottom: 8),
                                child: ListTile(
                                  leading: Icon(
                                    Icons.menu_book_rounded,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                  ),
                                  title: Text(book.title),
                                  subtitle: Text(
                                    '${educationGradeLabel(book.grade, english: english)}${book.subject.isEmpty ? '' : ' · ${book.subject}'}',
                                  ),
                                  onTap: () => _editBook(context, ref, book),
                                  trailing: IconButton(
                                    tooltip: english
                                        ? 'Delete book'
                                        : 'حذف کتاب',
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 19,
                                    ),
                                    onPressed: () async {
                                      final remove = await showDialog<bool>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: Text(
                                            english
                                                ? 'Delete this book?'
                                                : 'این کتاب حذف شود؟',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, false),
                                              child: Text(
                                                english ? 'Cancel' : 'انصراف',
                                              ),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(context, true),
                                              child: Text(
                                                english ? 'Delete' : 'حذف',
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (remove == true) {
                                        final db = ref.read(databaseProvider);
                                        await db.transaction(() async {
                                          await (db.delete(db.books)..where(
                                                (row) => row.id.equals(book.id),
                                              ))
                                              .go();
                                          await CloudSyncService.recordTombstone(
                                            db,
                                            'books',
                                            book.id,
                                          );
                                        });
                                      }
                                    },
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                error: (_, _) => Text(
                  english
                      ? 'Could not load books. Try again.'
                      : 'خواندن کتاب‌ها انجام نشد. دوباره تلاش کن.',
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
              ),
        ],
      ),
    );
  }

  Future<void> _editProfile(BuildContext context, WidgetRef ref) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => ProfileSetupPage(
            user: ref.read(cloudUserProvider).asData?.value,
            editing: true,
          ),
        ),
      );

  Future<void> _pickFromCurriculum(
    BuildContext context,
    WidgetRef ref,
    String initialGrade,
    String initialSubject,
  ) async {
    final english = ref.read(languageProvider);
    var selectedGrade = {
      'elementary',
      '7',
      '8',
      '9',
      '10',
      '11',
      '12',
    }.contains(initialGrade)
        ? initialGrade
        : '12';
    var selectedTrack = inferTrackFromText(initialSubject);
    final chosen = await showModalBottomSheet<CurriculumSubject>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          final isHighSchool = {'10', '11', '12'}.contains(selectedGrade);
          final grouped = groupedCurriculumSubjects(
            grade: selectedGrade,
            track: selectedTrack,
          );
          final primary = Theme.of(sheetContext).colorScheme.primary;
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            minChildSize: 0.5,
            maxChildSize: 0.94,
            builder: (_, scrollController) => ListView(
              controller: scrollController,
              padding: EdgeInsets.fromLTRB(
                16,
                4,
                16,
                28 + MediaQuery.paddingOf(sheetContext).bottom,
              ),
              children: [
                Text(
                  english
                      ? 'Iranian curriculum books'
                      : 'انتخاب از برنامهٔ درسی ایران',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  menuMaxHeight: 300,
                  initialValue: selectedGrade,
                  decoration: InputDecoration(
                    labelText: english ? 'Grade' : 'پایهٔ تحصیلی',
                  ),
                  items: const ['elementary', '7', '8', '9', '10', '11', '12']
                      .map(
                        (g) => DropdownMenuItem(
                          value: g,
                          child: Text(
                            educationGradeLabel(g, english: english),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheet(() => selectedGrade = v);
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
                            selected: selectedTrack == track,
                            compact: true,
                            onTap: () =>
                                setSheet(() => selectedTrack = track),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  english ? 'Specialized subjects' : 'دروس تخصصی',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: primary,
                  ),
                ),
                const SizedBox(height: 6),
                ...grouped.specialized.map(
                  (item) => Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.science_outlined, color: primary),
                      title: Text(english ? item.titleEn : item.title),
                      subtitle: Text(
                        item.konkoorRelevant
                            ? (english
                                  ? 'Konkoor & Final Exam'
                                  : 'مهم در کنکور و امتحان نهایی')
                            : (english ? 'Specialized' : 'تخصصی'),
                      ),
                      trailing: const Icon(Icons.add_circle_outline),
                      onTap: () => Navigator.pop(sheetContext, item),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  english ? 'General subjects' : 'دروس عمومی',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.blueOf(sheetContext),
                  ),
                ),
                const SizedBox(height: 6),
                ...grouped.general.map(
                  (item) => Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      leading: Icon(
                        Icons.menu_book_outlined,
                        color: AppColors.blueOf(sheetContext),
                      ),
                      title: Text(english ? item.titleEn : item.title),
                      subtitle: Text(
                        item.finalExamRelevant
                            ? (english ? 'Final Exam' : 'امتحان نهایی')
                            : (english ? 'General' : 'عمومی'),
                      ),
                      trailing: const Icon(Icons.add_circle_outline),
                      onTap: () => Navigator.pop(sheetContext, item),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (chosen == null || !context.mounted) return;
    final db = ref.read(databaseProvider);
    await db
        .into(db.books)
        .insertOnConflictUpdate(
          BooksCompanion.insert(
            id: 'curriculum-${chosen.id}',
            title: english ? chosen.titleEn : chosen.title,
            grade: chosen.grade,
            subject: Value(
              english
                  ? '${chosen.groupLabelEn}${chosen.track == StudyTrack.all ? '' : ' · ${trackLabel(chosen.track, english: true)}'}'
                  : '${chosen.groupLabel}${chosen.track == StudyTrack.all ? '' : ' · ${trackLabel(chosen.track)}'}',
            ),
          ),
        );
    if (context.mounted) {
      _toolNotice(
        context,
        english ? '${chosen.titleEn} added.' : '${chosen.title} اضافه شد.',
      );
    }
  }

  Future<void> _editBook(
    BuildContext context,
    WidgetRef ref, [
    Book? book,
  ]) async {
    final english = ref.read(languageProvider);
    final prefs = {
      for (final p
          in ref.read(preferencesProvider).asData?.value ?? <AppPreference>[])
        p.key: p.value,
    };
    final title = TextEditingController(text: book?.title);
    final subject = TextEditingController(
      text: book?.subject ?? prefs['profile.subject'],
    );
    var grade = book?.grade ?? prefs['profile.grade'] ?? '12';
    if (!educationGrades.containsKey(grade)) grade = '12';
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _DialogControllers(
        controllers: [title, subject],
        child: AlertDialog(
          title: Text(
            english
                ? (book == null ? 'New book' : 'Edit book')
                : (book == null ? 'کتاب جدید' : 'ویرایش کتاب'),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: title,
                    maxLength: 100,
                    decoration: InputDecoration(
                      labelText: english ? 'Book title' : 'نام کتاب',
                    ),
                    validator: (v) => (v?.trim().isEmpty ?? true)
                        ? (english ? 'Enter a title' : 'نام کتاب لازم است')
                        : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    menuMaxHeight: 300,
                    initialValue: grade,
                    items: educationGrades.entries
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(
                              educationGradeLabel(e.key, english: english),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => grade = v!,
                    decoration: InputDecoration(
                      labelText: english ? 'Education level' : 'پایهٔ تحصیلی',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: subject,
                    maxLength: 80,
                    decoration: InputDecoration(
                      labelText: english ? 'Subject' : 'درس',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(english ? 'Cancel' : 'انصراف'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(context, true);
              },
              child: Text(english ? 'Save' : 'ذخیره'),
            ),
          ],
        ),
      ),
    );
    final titleText = title.text.trim();
    final subjectText = subject.text.trim();
    if (saved == true) {
      final db = ref.read(databaseProvider);
      await db
          .into(db.books)
          .insertOnConflictUpdate(
            BooksCompanion.insert(
              id: book?.id ?? const Uuid().v4(),
              title: titleText,
              grade: grade,
              subject: Value(subjectText),
            ),
          );
    }
  }
}
