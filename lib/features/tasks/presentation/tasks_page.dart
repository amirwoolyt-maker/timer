part of '../../feature_pages.dart';

String normalizeTaskSearch(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('‌', ' ');

DateTime nextTaskOccurrence(DateTime date, String repeat) {
  if (repeat == 'daily') {
    return DateTime(
      date.year,
      date.month,
      date.day + 1,
      date.hour,
      date.minute,
    );
  }
  if (repeat == 'weekly') {
    return DateTime(
      date.year,
      date.month,
      date.day + 7,
      date.hour,
      date.minute,
    );
  }
  final lastDay = DateTime(date.year, date.month + 2, 0).day;
  return DateTime(
    date.year,
    date.month + 1,
    date.day.clamp(1, lastDay),
    date.hour,
    date.minute,
  );
}

class TasksPage extends ConsumerStatefulWidget {
  const TasksPage({super.key});
  @override
  ConsumerState<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends ConsumerState<TasksPage>
    with WidgetsBindingObserver {
  String filter = 'all', query = '';
  String? category;
  String? selectedTag;
  bool _saving = false;
  final Set<String> _togglingIds = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _tr(String fa, String en) => ref.read(languageProvider) ? en : fa;
  String _digits(Object value) =>
      ref.read(languageProvider) ? '$value' : faDigits(value);
  @override
  Widget build(BuildContext context) {
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? <AppPreference>[];
    final projects =
        ref.watch(projectsProvider).asData?.value ?? <Project>[];
    final projectNames = <String, String>{
      for (final p in projects) p.id: p.name,
    };
    final english = ref.watch(languageProvider);
    return Stack(
      fit: StackFit.expand,
      children: [
        PageFrame(
          child: ref
              .watch(tasksProvider)
              .when(
                data: (tasks) {
                  final now = DateTime.now(), today = DateTime.now();
                  final midnight = DateTime(today.year, today.month, today.day);
                  final completed = tasks.where((t) => t.completed).length;
                  final sessions = ref
                      .watch(_allStudySessionsProvider)
                      .maybeWhen(
                        data: (rows) => rows,
                        orElse: () => const <StudySession>[],
                      );
                  final streak = calculateActivityStreak(tasks, sessions, now);
                  final primary = Theme.of(context).colorScheme.primary;
                  final categories = tasks.map((t) => t.category).toSet().toList()
                    ..sort();
                  final configs = <String, TaskConfigData>{
                    for (final t in tasks) t.id: parseTaskConfig(prefs, t.id),
                  };
                  final allTags = <String>{
                    for (final c in configs.values) ...c.tags,
                  }.toList()
                    ..sort();
                  final activeCategory =
                      category != null && categories.contains(category)
                      ? category
                      : null;
                  final activeTag =
                      selectedTag != null && allTags.contains(selectedTag)
                      ? selectedTag
                      : null;
                  final search = normalizeTaskSearch(query);
                  bool matchesCategoryAndSearch(Task task) {
                    final cfg = configs[task.id]!;
                    return (activeCategory == null ||
                            task.category == activeCategory) &&
                        (activeTag == null || cfg.tags.contains(activeTag)) &&
                        (search.isEmpty ||
                            normalizeTaskSearch(
                              '${task.title} ${task.description} ${task.category} ${cfg.tags.join(' ')}',
                            ).contains(search));
                  }

                  bool matchesFilter(Task task, String key) {
                    final due = task.dueAt;
                    final tomorrow = midnight.add(const Duration(days: 1));
                    return switch (key) {
                      'today' =>
                        !task.completed &&
                            due != null &&
                            !due.isBefore(now) &&
                            due.isBefore(tomorrow),
                      'upcoming' =>
                        !task.completed &&
                            (due == null || !due.isBefore(tomorrow)),
                      'overdue' =>
                        !task.completed && due != null && due.isBefore(now),
                      'done' => task.completed,
                      _ => true,
                    };
                  }

                  final scoped = tasks.where(matchesCategoryAndSearch).toList();
                  final filterCounts = <String, int>{
                    for (final key in [
                      'all',
                      'today',
                      'upcoming',
                      'overdue',
                      'done',
                    ])
                      key: scoped.where((t) => matchesFilter(t, key)).length,
                  };
                  final filtered = scoped
                      .where((task) => matchesFilter(task, filter))
                      .toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Greeting(
                        total: tasks.where((t) => !t.completed).length,
                        completed: completed,
                        sessions: sessions,
                        prefs: prefs,
                        english: english,
                      ),
                      const SizedBox(height: 8),
                      _DailyQuestBanner(
                        tasks: tasks,
                        sessions: sessions,
                        prefs: prefs,
                        english: english,
                        onTap: () => openFeaturePage(context, ref, 'quests'),
                      ),
                      const SizedBox(height: 7),
                      InkWell(
                        key: const Key('tasks-open-weekly-map'),
                        onTap: () => openFeaturePage(context, ref, 'weeklyMap'),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: primary.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: primary.withValues(alpha: .24),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.view_week_rounded,
                                size: 18,
                                color: primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  english
                                      ? 'Weekly study map & schedule'
                                      : 'نقشه هفتگی و برنامه زمانی',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: primary,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      DailyCoachCard(
                        sessions: sessions,
                        prefs: prefs,
                        tasks: tasks,
                        english: english,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          StatCard(
                            label: _tr('در پیش', 'Remaining'),
                            value: _digits(tasks.length - completed),
                            countValue: tasks.length - completed,
                            countFormatter: (v) => _digits(v),
                            icon: Icons.bolt_rounded,
                            color: primary,
                          ),
                          const SizedBox(width: 8),
                          StatCard(
                            label: _tr('انجام‌شده', 'Completed'),
                            value: _digits(completed),
                            countValue: completed,
                            countFormatter: (v) => _digits(v),
                            icon: Icons.check_circle_outline_rounded,
                            color: AppColors.blueOf(context),
                          ),
                          const SizedBox(width: 8),
                          StatCard(
                            label: _tr('پیوستگی', 'Day streak'),
                            value: _digits(streak),
                            countValue: streak,
                            countFormatter: (v) => _digits(v),
                            icon: Icons.local_fire_department_outlined,
                            color: AppColors.amberOf(context),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('task-search'),
                        onChanged: (value) => setState(() => query = value),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: _tr(
                            'جستجوی عنوان، توضیح، دسته یا برچسب…',
                            'Search tasks, categories or tags…',
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final item in <({String id, String label, IconData icon})>[
                              (
                                id: 'all',
                                label: _tr('همه', 'All'),
                                icon: Icons.apps_rounded,
                              ),
                              (
                                id: 'today',
                                label: _tr('امروز', 'Today'),
                                icon: Icons.today_rounded,
                              ),
                              (
                                id: 'upcoming',
                                label: _tr('در پیش', 'Upcoming'),
                                icon: Icons.upcoming_rounded,
                              ),
                              (
                                id: 'overdue',
                                label: _tr('عقب‌افتاده', 'Overdue'),
                                icon: Icons.warning_amber_rounded,
                              ),
                              (
                                id: 'done',
                                label: _tr('انجام‌شده', 'Completed'),
                                icon: Icons.task_alt_rounded,
                              ),
                            ])
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 7),
                                child: AnimatedCapsule(
                                  label: item.label,
                                  icon: item.icon,
                                  badgeText: _digits(filterCounts[item.id] ?? 0),
                                  selected: filter == item.id,
                                  compact: true,
                                  onTap: () => setState(() => filter = item.id),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (categories.length > 1 || allTags.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: 6,
                                  ),
                                  child: AnimatedCapsule(
                                    label: _tr('همه', 'All'),
                                    icon: Icons.filter_list_rounded,
                                    selected:
                                        activeCategory == null &&
                                        activeTag == null,
                                    compact: true,
                                    onTap: () => setState(() {
                                      category = null;
                                      selectedTag = null;
                                    }),
                                  ),
                                ),
                                for (final c in categories)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 6,
                                    ),
                                    child: AnimatedCapsule(
                                      label: c,
                                      icon: Icons.folder_outlined,
                                      selected: activeCategory == c,
                                      compact: true,
                                      onTap: () => setState(
                                        () => category =
                                            activeCategory == c ? null : c,
                                      ),
                                    ),
                                  ),
                                for (final tag in allTags)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 6,
                                    ),
                                    child: AnimatedCapsule(
                                      label: '#$tag',
                                      icon: Icons.label_outline_rounded,
                                      accentColor: AppColors.purpleOf(context),
                                      selected: activeTag == tag,
                                      compact: true,
                                      onTap: () => setState(
                                        () => selectedTag =
                                            activeTag == tag ? null : tag,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      SectionTitle(
                        '${_tr('کارهای من', 'My tasks')} · ${_digits(filtered.length)}',
                      ),
                      if (filtered.isEmpty)
                        EmptyState(
                          icon: Icons.checklist_rounded,
                          title:
                              search.isEmpty &&
                                  filter == 'all' &&
                                  activeCategory == null &&
                                  activeTag == null
                              ? _tr(
                                  'برای یک شروع کوچک آماده‌ای؟',
                                  'Ready for a fresh start?',
                                )
                              : _tr(
                                  'کاری با این فیلتر پیدا نشد',
                                  'No tasks match this filter',
                                ),
                          subtitle: _tr(
                            'عنوان، زمان و اولویت کار را انتخاب کن.',
                            'Add a title, due date and priority.',
                          ),
                          action: _tr('کار جدید', 'New task'),
                          onTap: _editTask,
                        )
                      else
                        ...filtered.map((task) {
                          final cfg = configs[task.id]!;
                          return TaskTile(
                            task: task,
                            tags: cfg.tags,
                            repeat: cfg.repeat,
                            projectName: cfg.projectId != null
                                ? projectNames[cfg.projectId]
                                : null,
                            onToggle: () => _toggle(task),
                            onDelete: () => _delete(task),
                            onEdit: () => _editTask(task),
                            english: english,
                          );
                        }),
                      const SizedBox(height: 84),
                    ],
                  );
                },
                error: (_, _) => Column(
                  children: [
                    Text(_tr('خواندن کارها ممکن نشد.', 'Could not load tasks.')),
                    TextButton(
                      onPressed: () => ref.invalidate(tasksProvider),
                      child: Text(_tr('تلاش دوباره', 'Retry')),
                    ),
                  ],
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
              ),
        ),
        if (MediaQuery.viewInsetsOf(context).bottom == 0 &&
            View.of(context).viewInsets.bottom == 0)
          PositionedDirectional(
            bottom: MediaQuery.paddingOf(context).bottom + 14,
            end: 16,
            child: GlowingActionCapsule(
              key: const Key('add-task'),
              onPressed: _saving ? null : _editTask,
              icon: Icons.add_rounded,
              label: _tr('کار جدید', 'New task'),
            ),
          ),
      ],
    );
  }

  Future<void> _delete(Task task) async {
    try {
      await ref.read(databaseProvider).softDeleteTask(task.id);
      await PlatformServices.cancelTask(task.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tr('به سطل زباله منتقل شد.', 'Moved to trash.')),
          action: SnackBarAction(
            label: _tr('بازگردانی', 'Undo'),
            onPressed: () async {
              await ref.read(databaseProvider).restoreTask(task.id);
              await _schedule(task);
            },
          ),
        ),
      );
    } catch (_) {
      _error();
    }
  }

  Future<void> _toggle(Task task) async {
    if (_togglingIds.contains(task.id)) return;
    _togglingIds.add(task.id);
    final db = ref.read(databaseProvider);
    try {
      String? createdNextId;
      bool wasCompleted = task.completed;
      try {
        await db.transaction(() async {
        final current =
            await (db.select(db.tasks)
                  ..where((row) => row.id.equals(task.id) & row.deletedAt.isNull()))
                .getSingleOrNull();
        if (current == null) return;
        wasCompleted = current.completed;
        await (db.update(db.tasks)
              ..where((row) => row.id.equals(current.id) & row.deletedAt.isNull()))
            .write(
              TasksCompanion(
                completed: Value(!wasCompleted),
                completedAt: Value(wasCompleted ? null : DateTime.now()),
              ),
            );
        if (wasCompleted) return;
        final preference =
            await (db.select(db.appPreferences)
                  ..where((p) => p.key.equals('taskConfig:${current.id}')))
                .getSingleOrNull();
        if (preference == null) return;
        final config = jsonDecode(preference.value) as Map<String, dynamic>;
        final repeat = config['repeat'] as String? ?? 'none';
        if (repeat == 'none') return;
        final existingNextId = config['nextTaskId'] as String?;
        if (existingNextId != null && existingNextId.isNotEmpty) {
          final existingNext =
              await (db.select(db.tasks)..where(
                    (t) =>
                        t.id.equals(existingNextId) & t.deletedAt.isNull(),
                  ))
                  .getSingleOrNull();
          if (existingNext != null) return;
        }
        // Guard against duplicate child tasks if another task already references this parentTaskId.
        final allConfigPrefs = await (db.select(db.appPreferences)
              ..where((p) => p.key.like('taskConfig:%')))
            .get();
        for (final pref in allConfigPrefs) {
          try {
            final parsed = jsonDecode(pref.value) as Map<String, dynamic>;
            if (parsed['parentTaskId'] == current.id) {
              final childId = pref.key.substring('taskConfig:'.length);
              final childTask = await (db.select(db.tasks)
                    ..where((t) =>
                        t.id.equals(childId) &
                        t.deletedAt.isNull() &
                        t.completed.equals(false)))
                  .getSingleOrNull();
              if (childTask != null) return;
            }
          } catch (_) {
            // Ignore malformed config entries.
          }
        }
        final nextId = const Uuid().v4();
        createdNextId = nextId;
        final due = nextTaskOccurrence(current.dueAt ?? DateTime.now(), repeat);
        await db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: nextId,
                title: current.title,
                description: Value(current.description),
                category: Value(current.category),
                priority: Value(current.priority),
                dueAt: Value(due),
                createdAt: DateTime.now(),
              ),
            );
        final nextConfig = <String, dynamic>{
          'repeat': repeat,
          'tags': config['tags'] ?? '',
          'parentTaskId': current.id,
          if ((config['projectId'] as String? ?? '').isNotEmpty)
            'projectId': config['projectId'],
        };
        await db.savePreference('taskConfig:$nextId', jsonEncode(nextConfig));
        await db.savePreference(
          'taskConfig:${current.id}',
          jsonEncode({...config, 'nextTaskId': nextId}),
        );
        });
      } finally {
        _togglingIds.remove(task.id);
      }
      if (wasCompleted) {
        final refreshed = await (db.select(db.tasks)
              ..where((t) => t.id.equals(task.id) & t.deletedAt.isNull()))
            .getSingleOrNull();
        if (refreshed != null) {
          try {
            await _schedule(refreshed);
          } catch (_) {
            // Reminder scheduling failure must not undo task toggle or wedge lock.
          }
        }
      } else {
        try {
          await PlatformServices.cancelTask(task.id);
        } catch (_) {
          // Best-effort native cancellation.
        }
        if (createdNextId != null) {
          final next = await (db.select(db.tasks)
                ..where(
                  (t) => t.id.equals(createdNextId!) & t.deletedAt.isNull(),
                ))
              .getSingleOrNull();
          if (next != null) {
            try {
              await _schedule(next);
            } catch (_) {
              // Reminder scheduling failure must not undo task toggle or wedge lock.
            }
          }
        }
      }
    } catch (_) {
      _error();
    }
  }

  Future<void> _schedule(Task task, {bool requestPermission = false}) async {
    final result = await TaskReminders.sync(
      task,
      requestPermission: requestPermission,
    );
    if (mounted &&
        {
          ReminderResult.failed,
          ReminderResult.permissionDenied,
        }.contains(result)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(
              'کار ذخیره شد، اما یادآوری فعال نشد؛ مجوز اعلان و آلارم را بررسی کن.',
              'Task saved, but its reminder is off. Check notification and alarm permissions.',
            ),
          ),
        ),
      );
    }
  }

  void _error() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(
              'ذخیرهٔ تغییر انجام نشد؛ دوباره تلاش کن.',
              'Could not save. Please retry.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _editTask([Task? task]) async {
    if (_saving) return;
    final db = ref.read(databaseProvider);
    final english = ref.read(languageProvider);
    final prefs =
        ref.read(preferencesProvider).asData?.value ?? <AppPreference>[];
    final projects =
        ref.read(projectsProvider).asData?.value ?? <Project>[];
    final existingTags = <String>{};
    for (final pref in prefs) {
      if (pref.key.startsWith('taskConfig:')) {
        try {
          final data = jsonDecode(pref.value) as Map<String, dynamic>;
          existingTags.addAll(parseTaskTags(data['tags'] as String?));
        } catch (_) {}
      }
    }
    final title = TextEditingController(text: task?.title ?? ''),
        detail = TextEditingController(text: task?.description ?? ''),
        categoryText = TextEditingController(
          text: task?.category ?? _tr('درسی', 'Study'),
        ),
        tagInput = TextEditingController();
    var priority = task?.priority ?? 'متوسط', repeat = 'none';
    var selectedTags = <String>[];
    String? projectId;
    String? existingNextTaskId;
    String? existingParentTaskId;
    DateTime? due = task?.dueAt;
    if (task != null) {
      final cfg = parseTaskConfig(prefs, task.id);
      repeat = cfg.repeat;
      selectedTags = [...cfg.tags];
      projectId = cfg.projectId;
      existingTags.addAll(cfg.tags);
      for (final pref in prefs) {
        if (pref.key == 'taskConfig:${task.id}') {
          try {
            final data = jsonDecode(pref.value) as Map<String, dynamic>;
            final rawNext = (data['nextTaskId'] as String? ?? '').trim();
            if (rawNext.isNotEmpty) existingNextTaskId = rawNext;
            final rawParent = (data['parentTaskId'] as String? ?? '').trim();
            if (rawParent.isNotEmpty) existingParentTaskId = rawParent;
          } catch (_) {}
          break;
        }
      }
    }
    if (!mounted) {
      title.dispose();
      detail.dispose();
      categoryText.dispose();
      tagInput.dispose();
      return;
    }
    final form = GlobalKey<FormState>();
    final saved = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _DialogControllers(
        controllers: [title, detail, categoryText, tagInput],
        child: StatefulBuilder(
          builder: (context, setSheet) {
            final scheme = Theme.of(context).colorScheme;
            final muted = AppColors.mutedOf(context);
            void addTagFromInput() {
              final added = parseTaskTags(tagInput.text);
              if (added.isEmpty) return;
              setSheet(() {
                for (final t in added) {
                  existingTags.add(t);
                  if (!selectedTags.contains(t)) {
                    selectedTags.add(t);
                  }
                }
                tagInput.clear();
              });
            }

            final sortedAllTags = existingTags.toList()..sort();
            final categoryPresets = english
                ? const ['Study', 'Homework', 'Exam', 'Personal']
                : const ['درسی', 'تکلیف', 'آزمون', 'شخصی'];
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.9,
                ),
                decoration: BoxDecoration(
                  color: scheme.surface,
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
                                task == null
                                    ? _tr('کار جدید', 'New task')
                                    : _tr('ویرایش کار', 'Edit task'),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              icon: const Icon(Icons.close_rounded),
                              tooltip: _tr('بستن', 'Close'),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                          child: Form(
                            key: form,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TextFormField(
                                  key: const Key('task-title'),
                                  controller: title,
                                  maxLength: 120,
                                  decoration: InputDecoration(
                                    labelText: _tr('عنوان', 'Title'),
                                    prefixIcon: const Icon(
                                      Icons.check_circle_outline_rounded,
                                    ),
                                  ),
                                  validator: (v) => v == null || v.trim().isEmpty
                                      ? _tr('عنوان را وارد کن.', 'Enter a title.')
                                      : null,
                                ),
                                const SizedBox(height: 10),
                                TextFormField(
                                  controller: detail,
                                  maxLines: 3,
                                  minLines: 2,
                                  maxLength: 2000,
                                  decoration: InputDecoration(
                                    labelText: _tr('توضیحات', 'Description'),
                                    alignLabelWithHint: true,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _tr('اولویت', 'Priority'),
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
                                  children: [
                                    for (final item in [
                                      (
                                        id: 'کم',
                                        label: _tr('کم', 'Low'),
                                        color: AppColors.blueOf(context),
                                      ),
                                      (
                                        id: 'متوسط',
                                        label: _tr('متوسط', 'Medium'),
                                        color: AppColors.amberOf(context),
                                      ),
                                      (
                                        id: 'زیاد',
                                        label: _tr('زیاد', 'High'),
                                        color: AppColors.redOf(context),
                                      ),
                                    ])
                                      AnimatedCapsule(
                                        label: item.label,
                                        icon: Icons.flag_outlined,
                                        accentColor: item.color,
                                        selected: priority == item.id,
                                        compact: true,
                                        onTap: () =>
                                            setSheet(() => priority = item.id),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                TextFormField(
                                  controller: categoryText,
                                  maxLength: 50,
                                  decoration: InputDecoration(
                                    labelText: _tr('دسته‌بندی', 'Category'),
                                    prefixIcon: const Icon(
                                      Icons.folder_outlined,
                                    ),
                                  ),
                                ),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final preset in categoryPresets)
                                      ActionChip(
                                        label: Text(
                                          preset,
                                          style: const TextStyle(fontSize: 11),
                                        ),
                                        onPressed: () => setSheet(
                                          () => categoryText.text = preset,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _tr('برچسب‌ها', 'Tags'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                if (sortedAllTags.isNotEmpty) ...[
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      for (final tag in sortedAllTags)
                                        AnimatedCapsule(
                                          label: '#$tag',
                                          accentColor: AppColors.purpleOf(
                                            context,
                                          ),
                                          selected: selectedTags.contains(tag),
                                          compact: true,
                                          onTap: () => setSheet(() {
                                            if (selectedTags.contains(tag)) {
                                              selectedTags.remove(tag);
                                            } else {
                                              selectedTags.add(tag);
                                            }
                                          }),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                ],
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: tagInput,
                                        decoration: InputDecoration(
                                          hintText: _tr(
                                            'برچسب جدید (مثلاً امتحان، فصل۱)…',
                                            'Add tag (e.g. exam, ch1)…',
                                          ),
                                          isDense: true,
                                        ),
                                        onSubmitted: (_) => addTagFromInput(),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton.filledTonal(
                                      onPressed: addTagFromInput,
                                      icon: const Icon(Icons.add_rounded),
                                      tooltip: _tr('افزودن برچسب', 'Add tag'),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _tr('تاریخ و ساعت', 'Schedule'),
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
                                      icon: const Icon(
                                        Icons.calendar_month_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        due == null
                                            ? _tr(
                                                'انتخاب تاریخ شمسی',
                                                'Choose Jalali date',
                                              )
                                            : formatJalali(due!),
                                      ),
                                      onPressed: () async {
                                        final picked = await pickJalaliTaskDate(
                                          context,
                                          initial: due,
                                          english: english,
                                        );
                                        if (picked != null && context.mounted) {
                                          setSheet(
                                            () => due = DateTime(
                                              picked.year,
                                              picked.month,
                                              picked.day,
                                              due?.hour ?? 9,
                                              due?.minute ?? 0,
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                    if (due != null) ...[
                                      OutlinedButton.icon(
                                        icon: const Icon(
                                          Icons.schedule_rounded,
                                          size: 18,
                                        ),
                                        label: Text(formatClock(due!)),
                                        onPressed: () async {
                                          final picked =
                                              await showBubbleTimePicker(
                                            context: context,
                                            english: ref.read(languageProvider),
                                            title: _tr(
                                              'ساعت یادآوری کار',
                                              'Task reminder time',
                                            ),
                                            initialTime: TimeOfDay.fromDateTime(
                                              due!,
                                            ),
                                          );
                                          if (picked != null && context.mounted) {
                                            setSheet(
                                              () => due = DateTime(
                                                due!.year,
                                                due!.month,
                                                due!.day,
                                                picked.hour,
                                                picked.minute,
                                              ),
                                            );
                                          }
                                        },
                                      ),
                                      IconButton(
                                        tooltip: _tr(
                                          'حذف زمان',
                                          'Remove due date',
                                        ),
                                        onPressed: () =>
                                            setSheet(() => due = null),
                                        icon: const Icon(Icons.close_rounded),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  _tr('تکرار', 'Repeat'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 7,
                                  runSpacing: 7,
                                  children: [
                                    for (final r in [
                                      (
                                        id: 'none',
                                        label: _tr('بدون تکرار', 'Never'),
                                      ),
                                      (
                                        id: 'daily',
                                        label: _tr('هر روز', 'Daily'),
                                      ),
                                      (
                                        id: 'weekly',
                                        label: _tr('هر هفته', 'Weekly'),
                                      ),
                                      (
                                        id: 'monthly',
                                        label: _tr('هر ماه', 'Monthly'),
                                      ),
                                    ])
                                      AnimatedCapsule(
                                        label: r.label,
                                        icon: Icons.repeat_rounded,
                                        selected: repeat == r.id,
                                        compact: true,
                                        onTap: () =>
                                            setSheet(() => repeat = r.id),
                                      ),
                                  ],
                                ),
                                if (repeat != 'none')
                                  Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      _tr(
                                        'پس از انجام، کار بعدی با همین تنظیمات ساخته می‌شود.',
                                        'Completing this task creates its next occurrence.',
                                      ),
                                      style: TextStyle(
                                        color: muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                if (projects.isNotEmpty) ...[
                                  const SizedBox(height: 14),
                                  Text(
                                    _tr('اتصال به پروژه', 'Link to project'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: muted,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 7,
                                    runSpacing: 7,
                                    children: [
                                      AnimatedCapsule(
                                        label: _tr('بدون پروژه', 'None'),
                                        selected: projectId == null,
                                        compact: true,
                                        onTap: () =>
                                            setSheet(() => projectId = null),
                                      ),
                                      for (final proj in projects)
                                        AnimatedCapsule(
                                          label: proj.name,
                                          icon: Icons.folder_copy_outlined,
                                          selected: projectId == proj.id,
                                          compact: true,
                                          onTap: () => setSheet(
                                            () => projectId =
                                                projectId == proj.id
                                                ? null
                                                : proj.id,
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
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
                              onPressed: () => Navigator.pop(sheetContext),
                              child: Text(_tr('انصراف', 'Cancel')),
                            ),
                            const Spacer(),
                            FilledButton.icon(
                              key: const Key('save-task'),
                              onPressed: () {
                                addTagFromInput();
                                if (form.currentState!.validate()) {
                                  Navigator.pop(sheetContext, {
                                    'title': title.text.trim(),
                                    'detail': detail.text.trim(),
                                    'category': categoryText.text.trim(),
                                    'tags': selectedTags.join(', '),
                                  });
                                }
                              },
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: Text(_tr('ذخیره', 'Save')),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    if (saved == null || !mounted) return;
    final titleValue = saved['title'] ?? '',
        detailValue = saved['detail'] ?? '',
        categoryValue = saved['category'] ?? '',
        tagsValue = saved['tags'] ?? '';
    setState(() => _saving = true);
    try {
      final id = task?.id ?? const Uuid().v4();
      await db.transaction(() async {
        if (task == null) {
          await db
              .into(db.tasks)
              .insert(
                TasksCompanion.insert(
                  id: id,
                  title: titleValue,
                  description: Value(detailValue),
                  category: Value(
                    categoryValue.isEmpty
                        ? _tr('درسی', 'Study')
                        : categoryValue,
                  ),
                  priority: Value(priority),
                  dueAt: Value(due),
                  createdAt: DateTime.now(),
                ),
              );
        } else {
          await (db.update(db.tasks)..where((t) => t.id.equals(id))).write(
            TasksCompanion(
              title: Value(titleValue),
              description: Value(detailValue),
              category: Value(
                categoryValue.isEmpty ? task.category : categoryValue,
              ),
              priority: Value(priority),
              dueAt: Value(due),
            ),
          );
        }
        await db.savePreference(
          'taskConfig:$id',
          jsonEncode({
            'repeat': repeat,
            'tags': tagsValue,
            'projectId': ?projectId,
            'parentTaskId': ?existingParentTaskId,
            if (repeat != 'none') 'nextTaskId': ?existingNextTaskId,
          }),
        );
      });
      await PlatformServices.cancelTask(id);
      final savedTask = await (db.select(
        db.tasks,
      )..where((t) => t.id.equals(id))).getSingle();
      if (!savedTask.completed && due != null && due!.isAfter(DateTime.now())) {
        await _schedule(savedTask, requestPermission: true);
      }
    } catch (_) {
      _error();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

Future<DateTime?> pickJalaliTaskDate(
  BuildContext context, {
  DateTime? initial,
  bool english = false,
}) async {
  var date = Jalali.fromDateTime(initial ?? DateTime.now());
  var year = date.year, month = date.month, day = date.day;
  String digits(int value) => english ? '$value' : faDigits(value);
  return showDialog<DateTime>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialog) {
        final maxDay = Jalali(year, month, 1).monthLength;
        if (day > maxDay) day = maxDay;
        final primary = Theme.of(context).colorScheme.primary;
        return AlertDialog(
          title: Text(english ? 'Choose Jalali date' : 'انتخاب تاریخ شمسی'),
          content: SizedBox(
            width: 340,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${digits(day)} ${jalaliMonths[month - 1]} ${digits(year)}',
                    style: TextStyle(
                      color: primary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          key: ValueKey('d:$maxDay:$day'),
                          menuMaxHeight: 300,
                          initialValue: day,
                          decoration: InputDecoration(
                            labelText: english ? 'Day' : 'روز',
                          ),
                          items: List.generate(
                            maxDay,
                            (i) => DropdownMenuItem(
                              value: i + 1,
                              child: Text(digits(i + 1)),
                            ),
                          ),
                          onChanged: (v) => setDialog(() => day = v ?? day),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 2,
                        child: DropdownButtonFormField<int>(
                          menuMaxHeight: 300,
                          initialValue: month,
                          decoration: InputDecoration(
                            labelText: english ? 'Month' : 'ماه',
                          ),
                          items: List.generate(
                            12,
                            (i) => DropdownMenuItem(
                              value: i + 1,
                              child: Text(jalaliMonths[i]),
                            ),
                          ),
                          onChanged: (v) => setDialog(() => month = v ?? month),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    menuMaxHeight: 300,
                    initialValue: year,
                    decoration: InputDecoration(
                      labelText: english ? 'Year' : 'سال',
                    ),
                    items: List.generate(31, (i) => Jalali.now().year - 10 + i)
                        .toSet()
                        .union({year})
                        .toList()
                        .map(
                          (y) => DropdownMenuItem(
                            value: y,
                            child: Text(digits(y)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setDialog(() => year = v ?? year),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(english ? 'Cancel' : 'انصراف'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, Jalali(year, month, day).toDateTime()),
              child: Text(english ? 'Select' : 'انتخاب'),
            ),
          ],
        );
      },
    ),
  );
}

class TaskTile extends StatelessWidget {
  const TaskTile({
    required this.task,
    required this.onToggle,
    required this.onDelete,
    required this.onEdit,
    this.tags = const [],
    this.repeat = 'none',
    this.projectName,
    this.english = false,
    super.key,
  });
  final Task task;
  final VoidCallback onToggle, onDelete, onEdit;
  final List<String> tags;
  final String repeat;
  final String? projectName;
  final bool english;
  @override
  Widget build(BuildContext context) {
    final overdue =
        !task.completed &&
        task.dueAt != null &&
        task.dueAt!.isBefore(DateTime.now());
    final primary = Theme.of(context).colorScheme.primary;
    final muted = AppColors.mutedOf(context);
    final color = task.priority == 'زیاد'
        ? AppColors.redOf(context)
        : task.priority == 'کم'
        ? AppColors.blueOf(context)
        : AppColors.amberOf(context);
    final priorityLabel = english
        ? {
                'کم': 'Low',
                'متوسط': 'Medium',
                'زیاد': 'High',
              }[task.priority] ??
              task.priority
        : task.priority;
    final repeatLabel = switch (repeat) {
      'daily' => english ? 'Daily' : 'هر روز',
      'weekly' => english ? 'Weekly' : 'هر هفته',
      'monthly' => english ? 'Monthly' : 'هر ماه',
      _ => null,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: task.completed
              ? primary.withValues(alpha: .35)
              : Theme.of(context).dividerColor,
        ),
      ),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            children: [
              Checkbox(
                value: task.completed,
                onChanged: (_) => onToggle(),
                semanticLabel: english ? 'Complete task' : 'انجام کار',
                activeColor: primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        decoration: task.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (task.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          task.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted, fontSize: 11.5),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      children: [
                        MiniCapsuleBadge(
                          label: task.category,
                          color: primary,
                          icon: Icons.folder_outlined,
                        ),
                        MiniCapsuleBadge(
                          label: priorityLabel,
                          color: color,
                          icon: Icons.flag_outlined,
                        ),
                        if (projectName != null)
                          MiniCapsuleBadge(
                            label: projectName!,
                            color: AppColors.blueOf(context),
                            icon: Icons.folder_copy_outlined,
                          ),
                        if (repeatLabel != null)
                          MiniCapsuleBadge(
                            label: repeatLabel,
                            color: AppColors.amberOf(context),
                            icon: Icons.repeat_rounded,
                          ),
                        for (final tag in tags)
                          MiniCapsuleBadge(
                            label: '#$tag',
                            color: AppColors.purpleOf(context),
                            icon: Icons.label_outline_rounded,
                          ),
                        if (task.dueAt != null)
                          MiniCapsuleBadge(
                            label:
                                '${formatJalali(task.dueAt!, withYear: false)} · ${formatClock(task.dueAt!)}',
                            color: overdue ? AppColors.redOf(context) : muted,
                            icon: Icons.schedule_rounded,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: english ? 'Task actions' : 'گزینه‌های کار',
                onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(english ? 'Edit' : 'ویرایش'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      english ? 'Move to trash' : 'انتقال به سطل زباله',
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

class _DailyQuestBanner extends StatelessWidget {
  const _DailyQuestBanner({
    required this.tasks,
    required this.sessions,
    required this.prefs,
    required this.english,
    required this.onTap,
  });

  final List<Task> tasks;
  final List<StudySession> sessions;
  final List<AppPreference> prefs;
  final bool english;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quests = computeDailyQuests(
      tasks: tasks,
      sessions: sessions,
      prefs: prefs,
      english: english,
    );
    final doneCount = quests.where((q) => q.completed).length;
    final progress = quests.isEmpty ? 0.0 : doneCount / quests.length;
    final purple = AppColors.purpleOf(context);
    final muted = AppColors.mutedOf(context);
    return InkWell(
      key: const Key('daily-quest-card'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: purple.withValues(alpha: .28)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: purple.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.emoji_events_rounded, color: purple, size: 19),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          english
                              ? 'Daily quests & habits'
                              : 'مأموریت‌های امروز و عادت‌ها',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        english
                            ? '$doneCount/${quests.length}'
                            : '${faDigits(doneCount)}/${faDigits(quests.length)}',
                        style: TextStyle(
                          color: purple,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 5,
                      color: purple,
                      backgroundColor: purple.withValues(alpha: .15),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right_rounded, color: muted, size: 20),
          ],
        ),
      ),
    );
  }
}

class _Greeting extends ConsumerWidget {
  const _Greeting({
    required this.total,
    required this.completed,
    required this.sessions,
    required this.prefs,
    required this.english,
  });
  final int total, completed;
  final List<StudySession> sessions;
  final List<AppPreference> prefs;
  final bool english;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hour = DateTime.now().hour;
    final greeting = english
        ? (hour < 12
              ? 'Good morning'
              : hour < 18
              ? 'Good afternoon'
              : 'Good evening')
        : (hour < 12
              ? 'صبح بخیر'
              : hour < 18
              ? 'روزت بخیر'
              : 'عصرت بخیر');
    final scene = ref.watch(appSceneProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final snapshot = ref.watch(unifiedXpSnapshotProvider);
    final progress = snapshot.levelProgress;
    final percent = snapshot.levelPercent;
    final xp = snapshot.totalXp;
    final level = snapshot.level;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: scene.heroGradient(dark),
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: (dark ? scene.accent : Colors.white).withValues(alpha: .30),
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? scene.accent : scene.lightAccent).withValues(
              alpha: .22,
            ),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$greeting ✨',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      english
                          ? '$total tasks ahead. One step at a time.'
                          : '${faDigits(total)} کار در مسیرت داری؛ قدم‌به‌قدم جلو برو.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .88),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const RahyarLogo(size: 32),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                key: const Key('tasks-open-xp-rules'),
                borderRadius: BorderRadius.circular(999),
                onTap: () => showXpRulesSheet(context, ref),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .24),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        size: 13,
                        color: Color(0xFFFDE68A),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Directionality(
                          textDirection: english
                              ? TextDirection.ltr
                              : Directionality.of(context),
                          child: Text(
                            english ? '$xp XP' : '${faDigits(xp)} امتیاز',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const DDayBadge(onDarkHero: true),
              Text(
                snapshot.isMaxLevel
                    ? (english
                          ? 'Lv.$level · Max'
                          : 'سطح ${faDigits(level)} · حداکثر')
                    : (english
                          ? 'Lv.$level · $percent%'
                          : 'سطح ${faDigits(level)} · \u2066${faDigits(percent)}٪\u2069'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .92),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              color: Colors.white,
              backgroundColor: Colors.white.withValues(alpha: .22),
            ),
          ),
        ],
      ),
    );
  }
}
