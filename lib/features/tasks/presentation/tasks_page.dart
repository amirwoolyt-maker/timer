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
  bool _saving = false;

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
  Widget build(BuildContext context) => Stack(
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
                final search = normalizeTaskSearch(query);
                bool matchesCategoryAndSearch(Task task) =>
                    (category == null || task.category == category) &&
                    (search.isEmpty ||
                        normalizeTaskSearch(
                          '${task.title} ${task.description} ${task.category}',
                        ).contains(search));
                bool matchesFilter(Task task, String key) {
                  final due = task.dueAt;
                  final isToday =
                      due != null &&
                      due.year == now.year &&
                      due.month == now.month &&
                      due.day == now.day;
                  return switch (key) {
                    'today' => isToday,
                    'upcoming' =>
                      !task.completed &&
                          (due == null || !due.isBefore(midnight)),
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
                      all: tasks.length,
                      english: ref.watch(languageProvider),
                    ),
                    const SizedBox(height: 12),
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
                    const SizedBox(height: 14),
                    TextField(
                      key: const Key('task-search'),
                      onChanged: (value) => setState(() => query = value),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search_rounded),
                        hintText: _tr(
                          'جستجوی عنوان، توضیح یا دسته…',
                          'Search tasks…',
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
                    if (categories.length > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: DropdownButtonFormField<String>(
                          key: ValueKey(category),
                          menuMaxHeight: 300,
                          initialValue: categories.contains(category)
                              ? category
                              : null,
                          decoration: InputDecoration(
                            labelText: _tr('دسته‌بندی', 'Category'),
                            suffixIcon: category == null
                                ? null
                                : IconButton(
                                    icon: const Icon(Icons.close, size: 17),
                                    onPressed: () =>
                                        setState(() => category = null),
                                  ),
                          ),
                          hint: Text(_tr('همهٔ دسته‌ها', 'All categories')),
                          items: categories
                              .map(
                                (c) =>
                                    DropdownMenuItem(value: c, child: Text(c)),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => category = v),
                        ),
                      ),
                    SectionTitle(
                      '${_tr('کارهای من', 'My tasks')} · ${_digits(filtered.length)}',
                      action: _tr('افزودن', 'Add'),
                      onTap: _editTask,
                    ),
                    if (filtered.isEmpty)
                      EmptyState(
                        icon: Icons.checklist_rounded,
                        title: search.isEmpty && filter == 'all'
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
                      ...filtered.map(
                        (task) => TaskTile(
                          task: task,
                          onToggle: () => _toggle(task),
                          onDelete: () => _delete(task),
                          onEdit: () => _editTask(task),
                          english: ref.watch(languageProvider),
                        ),
                      ),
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
        Positioned(
          bottom: MediaQuery.paddingOf(context).bottom + 14,
          left: 0,
          right: 0,
          child: Center(
            child: GlowingActionCapsule(
              key: const Key('add-task'),
              onPressed: _saving ? null : _editTask,
              icon: Icons.add_rounded,
              label: _tr('کار جدید', 'New task'),
            ),
          ),
        ),
    ],
  );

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
    final db = ref.read(databaseProvider);
    try {
      String? createdNextId;
      await db.transaction(() async {
        await (db.update(db.tasks)
              ..where((row) => row.id.equals(task.id) & row.deletedAt.isNull()))
            .write(
              TasksCompanion(
                completed: Value(!task.completed),
                completedAt: Value(task.completed ? null : DateTime.now()),
              ),
            );
        if (task.completed) return;
        final preference =
            await (db.select(db.appPreferences)
                  ..where((p) => p.key.equals('taskConfig:${task.id}')))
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
        final nextId = const Uuid().v4();
        createdNextId = nextId;
        final due = nextTaskOccurrence(task.dueAt ?? DateTime.now(), repeat);
        await db
            .into(db.tasks)
            .insert(
              TasksCompanion.insert(
                id: nextId,
                title: task.title,
                description: Value(task.description),
                category: Value(task.category),
                priority: Value(task.priority),
                dueAt: Value(due),
                createdAt: DateTime.now(),
              ),
            );
        final nextConfig = <String, dynamic>{
          'repeat': repeat,
          'tags': config['tags'] ?? '',
        };
        await db.savePreference('taskConfig:$nextId', jsonEncode(nextConfig));
        await db.savePreference(
          'taskConfig:${task.id}',
          jsonEncode({...config, 'nextTaskId': nextId}),
        );
      });
      if (task.completed) {
        await _schedule(task);
      } else {
        await PlatformServices.cancelTask(task.id);
        if (createdNextId != null) {
          final next = await (db.select(db.tasks)
                ..where(
                  (t) => t.id.equals(createdNextId!) & t.deletedAt.isNull(),
                ))
              .getSingleOrNull();
          if (next != null) await _schedule(next);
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
    final title = TextEditingController(text: task?.title ?? ''),
        detail = TextEditingController(text: task?.description ?? ''),
        categoryText = TextEditingController(
          text: task?.category ?? _tr('درسی', 'Study'),
        ),
        tags = TextEditingController();
    var priority = task?.priority ?? 'متوسط', repeat = 'none';
    DateTime? due = task?.dueAt;
    if (task != null) {
      final p = await (db.select(
        db.appPreferences,
      )..where((p) => p.key.equals('taskConfig:${task.id}'))).getSingleOrNull();
      if (p != null) {
        try {
          final data = jsonDecode(p.value) as Map<String, dynamic>;
          repeat = data['repeat'] as String? ?? 'none';
          tags.text = data['tags'] as String? ?? '';
        } catch (_) {
          /* Older tasks have no optional repeat metadata. */
        }
      }
    }
    if (!mounted) {
      title.dispose();
      detail.dispose();
      categoryText.dispose();
      tags.dispose();
      return;
    }
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _DialogControllers(
        controllers: [title, detail, categoryText, tags],
        child: StatefulBuilder(
          builder: (context, setDialog) => AlertDialog(
            title: Text(
              task == null
                  ? _tr('کار جدید', 'New task')
                  : _tr('ویرایش کار', 'Edit task'),
            ),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        key: const Key('task-title'),
                        controller: title,
                        autofocus: true,
                        maxLength: 120,
                        decoration: InputDecoration(
                          labelText: _tr('عنوان', 'Title'),
                        ),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? _tr('عنوان را وارد کن.', 'Enter a title.')
                            : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: detail,
                        maxLines: 3,
                        maxLength: 2000,
                        decoration: InputDecoration(
                          labelText: _tr('توضیحات', 'Description'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: categoryText,
                        maxLength: 50,
                        decoration: InputDecoration(
                          labelText: _tr('دسته‌بندی', 'Category'),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        menuMaxHeight: 300,
                        initialValue: ['کم', 'متوسط', 'زیاد'].contains(priority)
                            ? priority
                            : 'متوسط',
                        decoration: InputDecoration(
                          labelText: _tr('اولویت', 'Priority'),
                        ),
                        items: ['کم', 'متوسط', 'زیاد']
                            .asMap()
                            .entries
                            .map(
                              (entry) => DropdownMenuItem(
                                value: entry.value,
                                child: Text(
                                  ref.read(languageProvider)
                                      ? ['Low', 'Medium', 'High'][entry.key]
                                      : entry.value,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) =>
                            setDialog(() => priority = v ?? priority),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        icon: const Icon(
                          Icons.calendar_month_rounded,
                          size: 18,
                        ),
                        label: Text(
                          due == null
                              ? _tr('انتخاب تاریخ شمسی', 'Choose a date')
                              : formatJalali(due!),
                        ),
                        onPressed: () async {
                          final picked = await pickJalaliTaskDate(
                            context,
                            initial: due,
                            english: ref.read(languageProvider),
                          );
                          if (picked != null) {
                            setDialog(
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
                      if (due != null)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                icon: const Icon(
                                  Icons.schedule_rounded,
                                  size: 18,
                                ),
                                label: Text(formatClock(due!)),
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: context,
                                    initialTime: TimeOfDay.fromDateTime(due!),
                                  );
                                  if (picked != null) {
                                    setDialog(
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
                            ),
                            IconButton(
                              tooltip: _tr('حذف زمان', 'Remove due date'),
                              onPressed: () => setDialog(() => due = null),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        menuMaxHeight: 300,
                        initialValue: repeat,
                        decoration: InputDecoration(
                          labelText: _tr('تکرار', 'Repeat'),
                        ),
                        items:
                            <String, String>{
                                  'none': _tr('بدون تکرار', 'Never'),
                                  'daily': _tr('هر روز', 'Daily'),
                                  'weekly': _tr('هر هفته', 'Weekly'),
                                  'monthly': _tr('هر ماه', 'Monthly'),
                                }.entries
                                .map(
                                  (e) => DropdownMenuItem(
                                    value: e.key,
                                    child: Text(e.value),
                                  ),
                                )
                                .toList(),
                        onChanged: (v) => setDialog(() => repeat = v ?? 'none'),
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: tags,
                        decoration: InputDecoration(
                          labelText: _tr('برچسب‌ها', 'Tags'),
                          hintText: _tr(
                            'با ویرگول جدا کن',
                            'Separate with commas',
                          ),
                        ),
                      ),
                      if (repeat != 'none')
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _tr(
                              'پس از انجام، کار بعدی با همین تنظیمات ساخته می‌شود.',
                              'Completing this task creates its next occurrence.',
                            ),
                            style: TextStyle(
                              color: AppColors.mutedOf(context),
                              fontSize: 11,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(_tr('انصراف', 'Cancel')),
              ),
              FilledButton(
                key: const Key('save-task'),
                onPressed: () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(context, true);
                  }
                },
                child: Text(_tr('ذخیره', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
    final titleValue = title.text.trim(),
        detailValue = detail.text.trim(),
        categoryValue = categoryText.text.trim(),
        tagsValue = tags.text.trim();
    if (saved != true || !mounted) return;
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
          jsonEncode({'repeat': repeat, 'tags': tagsValue}),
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
    this.english = false,
    super.key,
  });
  final Task task;
  final VoidCallback onToggle, onDelete, onEdit;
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

class _Greeting extends ConsumerWidget {
  const _Greeting({
    required this.total,
    required this.completed,
    required this.all,
    required this.english,
  });
  final int total, completed, all;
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
    final progress = all == 0 ? 0.0 : completed / all;
    final percent = (progress * 100).round();
    final xp = completed * 20;
    return Container(
      padding: const EdgeInsets.all(18),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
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
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  english ? '$percent% done' : '${faDigits(percent)}٪ پیشرفت',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .92),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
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
