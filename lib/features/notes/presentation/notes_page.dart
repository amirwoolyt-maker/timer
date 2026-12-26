part of '../../feature_pages.dart';

class NotesPage extends ConsumerStatefulWidget {
  const NotesPage({super.key});
  @override
  ConsumerState<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends ConsumerState<NotesPage> {
  String query = '';
  String _selectedTag = 'all';
  bool _saving = false;
  String _tr(String fa, String en) => ref.read(languageProvider) ? en : fa;

  NoteMeta _metaFor(List<AppPreference> prefs, String noteId) {
    final key = 'note.meta:$noteId';
    for (final p in prefs) {
      if (p.key == key) return NoteMeta.fromJson(p.value);
    }
    return const NoteMeta();
  }

  Future<void> _saveMeta(String noteId, NoteMeta meta) =>
      ref.read(databaseProvider).savePreference('note.meta:$noteId', meta.toJson());

  Future<void> _toggleChecklistItem(Note note, NoteMeta meta, String itemId) async {
    final updated = meta.checklist
        .map((c) => c.id == itemId ? c.copyWith(done: !c.done) : c)
        .toList();
    await _saveMeta(note.id, meta.copyWith(checklist: updated));
  }

  @override
  Widget build(BuildContext context) {
    final prefs =
        ref.watch(preferencesProvider).asData?.value ?? <AppPreference>[];
    final english = ref.watch(languageProvider);
    return PageFrame(
      child: ref
          .watch(notesProvider)
          .when(
            data: (notes) {
              final needle = normalizeTaskSearch(query);
              final visible = notes.where((note) {
                final meta = _metaFor(prefs, note.id);
                if (_selectedTag != 'all' && meta.tag != _selectedTag) {
                  return false;
                }
                if (needle.isEmpty) return true;
                return normalizeTaskSearch(
                  '${note.title} ${note.body} ${meta.checklist.map((c) => c.text).join(' ')}',
                ).contains(needle);
              }).toList();
              final pinned = visible.where((n) => n.pinned).toList();
              final other = visible.where((n) => !n.pinned).toList();
              final muted = AppColors.mutedOf(context);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _tr(
                      'یادداشت‌های رنگی، چک‌لیست‌دار و همراه با عکس جزوه.',
                      'Colorful notes with checklists, templates and photo attachments.',
                    ),
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('note-search'),
                    onChanged: (value) => setState(() => query = value),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: _tr('جستجوی یادداشت‌ها…', 'Search notes…'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Category filter capsules
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: AnimatedCapsule(
                            label: _tr('همه', 'All'),
                            selected: _selectedTag == 'all',
                            onTap: () => setState(() => _selectedTag = 'all'),
                          ),
                        ),
                        ...noteTags.map(
                          (tag) => Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: AnimatedCapsule(
                              label: english ? tag.en : tag.fa,
                              icon: tag.icon,
                              selected: _selectedTag == tag.id,
                              onTap: () =>
                                  setState(() => _selectedTag = tag.id),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Quick template capsules
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: noteTemplates.map((tpl) {
                        final disabled = notes.length >= 15 || _saving;
                        return Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: AnimatedCapsule(
                            label: english ? tpl.en : '+ ${tpl.fa}',
                            icon: Icons.auto_awesome_rounded,
                            selected: false,
                            onTap: disabled
                                ? null
                                : () => _editNote(
                                    templateTitle: tpl.title,
                                    templateBody: tpl.body,
                                    templateMeta: NoteMeta(
                                      tag: tpl.tag,
                                      checklist: tpl.checklist
                                          .map(
                                            (t) => NoteChecklistItem(
                                              id: const Uuid().v4(),
                                              text: t,
                                            ),
                                          )
                                          .toList(),
                                    ),
                                  ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    key: const Key('add-note'),
                    onPressed: notes.length >= 15 || _saving
                        ? null
                        : () => _editNote(),
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: Text(
                      notes.length >= 15
                          ? _tr('سقف ۱۵ یادداشت پر شده', '15-note limit reached')
                          : _tr('یادداشت جدید', 'New note'),
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${english ? notes.length : faDigits(notes.length)} / ${_tr('۱۵ یادداشت آفلاین', '15 offline notes')}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                  const SizedBox(height: 12),
                  if (visible.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(28),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.edit_note_rounded,
                            size: 40,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            needle.isEmpty
                                ? _tr(
                                    'اولین ایده‌ات را ثبت کن',
                                    'Save your first idea',
                                  )
                                : _tr('یادداشتی پیدا نشد', 'No matching notes'),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _tr(
                              'می‌توانی رنگ، برچسب، چک‌لیست و عکس جزوه اضافه کنی.',
                              'Add colors, tags, checklists and photos.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  if (pinned.isNotEmpty) ...[
                    SectionTitle(_tr('سنجاق‌شده', 'Pinned')),
                    _notesGrid(pinned, prefs),
                  ],
                  if (other.isNotEmpty) ...[
                    if (pinned.isNotEmpty)
                      SectionTitle(_tr('سایر یادداشت‌ها', 'Other notes')),
                    _notesGrid(other, prefs),
                  ],
                ],
              );
            },
            error: (_, _) => Column(
              children: [
                Text(
                  _tr('خواندن یادداشت‌ها ممکن نشد.', 'Could not load notes.'),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(notesProvider),
                  child: Text(_tr('تلاش دوباره', 'Retry')),
                ),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
          ),
    );
  }

  Widget _notesGrid(List<Note> notes, List<AppPreference> prefs) =>
      LayoutBuilder(
        builder: (context, size) {
          final columns = size.maxWidth >= 560
              ? 3
              : size.maxWidth >= 330
              ? 2
              : 1;
          final width = (size.maxWidth - 10 * (columns - 1)) / columns;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: notes.map((note) {
              final meta = _metaFor(prefs, note.id);
              return SizedBox(
                width: width,
                child: NoteTile(
                  note: note,
                  meta: meta,
                  english: ref.watch(languageProvider),
                  onEdit: () => _editNote(note: note, existingMeta: meta),
                  onDelete: () => _delete(note),
                  onPin: () => _pin(note),
                  onToggleChecklist: (itemId) =>
                      _toggleChecklistItem(note, meta, itemId),
                ),
              );
            }).toList(),
          );
        },
      );

  Future<void> _pin(Note note) async {
    try {
      final db = ref.read(databaseProvider);
      await (db.update(db.notes)..where((row) => row.id.equals(note.id))).write(
        NotesCompanion(
          pinned: Value(!note.pinned),
          updatedAt: Value(DateTime.now()),
        ),
      );
    } catch (_) {
      _error();
    }
  }

  Future<void> _delete(Note note) async {
    try {
      await ref.read(databaseProvider).softDeleteNote(note.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr('یادداشت به سطل زباله منتقل شد.', 'Note moved to trash.'),
          ),
          action: SnackBarAction(
            label: _tr('بازگردانی', 'Undo'),
            onPressed: () => _restoreNote(context, ref, note.id),
          ),
        ),
      );
    } catch (_) {
      _error();
    }
  }

  void _error() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(
              'ذخیره انجام نشد؛ دوباره تلاش کن.',
              'Could not save. Please retry.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _editNote({
    Note? note,
    NoteMeta existingMeta = const NoteMeta(),
    String? templateTitle,
    String? templateBody,
    NoteMeta? templateMeta,
  }) async {
    if (_saving) return;
    final db = ref.read(databaseProvider);
    if (note == null &&
        (await (db.select(
          db.notes,
        )..where((n) => n.deletedAt.isNull())).get()).length >=
            15) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr(
                'حداکثر ۱۵ یادداشت مجاز است؛ یکی را به سطل زباله منتقل کن.',
                'You can keep 15 notes. Move one to trash to add another.',
              ),
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    final result =
        await showDialog<({String title, String body, NoteMeta meta})>(
          context: context,
          builder: (context) => _NoteEditor(
            note: note,
            initialMeta: templateMeta ?? existingMeta,
            initialTitle: templateTitle,
            initialBody: templateBody,
            english: ref.read(languageProvider),
          ),
        );
    if (result == null || !mounted) return;
    setState(() => _saving = true);
    try {
      late final String savedId;
      await db.transaction(() async {
        if (note == null) {
          if ((await (db.select(
                db.notes,
              )..where((n) => n.deletedAt.isNull())).get()).length >=
              15) {
            throw StateError('note_limit');
          }
          savedId = const Uuid().v4();
          await db
              .into(db.notes)
              .insert(
                NotesCompanion.insert(
                  id: savedId,
                  title: Value(result.title),
                  body: result.body,
                  updatedAt: DateTime.now(),
                ),
              );
        } else {
          savedId = note.id;
          await (db.update(
            db.notes,
          )..where((row) => row.id.equals(note.id))).write(
            NotesCompanion(
              title: Value(result.title),
              body: Value(result.body),
              updatedAt: Value(DateTime.now()),
            ),
          );
        }
        await db.savePreference('note.meta:$savedId', result.meta.toJson());
      });
    } catch (_) {
      _error();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _NoteEditor extends StatefulWidget {
  const _NoteEditor({
    required this.note,
    required this.initialMeta,
    this.initialTitle,
    this.initialBody,
    required this.english,
  });
  final Note? note;
  final NoteMeta initialMeta;
  final String? initialTitle;
  final String? initialBody;
  final bool english;
  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  final form = GlobalKey<FormState>();
  late final TextEditingController title = TextEditingController(
    text: widget.note?.title ?? widget.initialTitle ?? '',
  );
  late final TextEditingController body = TextEditingController(
    text: widget.note?.body ?? widget.initialBody ?? '',
  );
  final checkCtrl = TextEditingController();
  late String _colorId = widget.initialMeta.colorId;
  late String _tag = widget.initialMeta.tag;
  late double _fontScale = widget.initialMeta.fontScale;
  late List<NoteChecklistItem> _checklist = [...widget.initialMeta.checklist];
  late final List<String> _imagePaths = [...widget.initialMeta.imagePaths];

  String tr(String fa, String en) => widget.english ? en : fa;

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    checkCtrl.dispose();
    super.dispose();
  }

  void _insertSnippet(String snippet) {
    final prefix = body.text.isEmpty || body.text.endsWith('\n') ? '' : '\n';
    body.text = '${body.text}$prefix$snippet';
    body.selection = TextSelection.collapsed(offset: body.text.length);
  }

  Future<void> _attachImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final dir = await getApplicationDocumentsDirectory();
      final notesDir = Directory(
        '${dir.path}${Platform.pathSeparator}note_images',
      );
      if (!notesDir.existsSync()) notesDir.createSync(recursive: true);
      final target = File(
        '${notesDir.path}${Platform.pathSeparator}${const Uuid().v4()}.jpg',
      );
      await File(picked.path).copy(target.path);
      if (mounted) setState(() => _imagePaths.add(target.path));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr('افزودن عکس انجام نشد.', 'Could not attach image.'),
            ),
          ),
        );
      }
    }
  }

  void _addChecklistItem() {
    final txt = checkCtrl.text.trim();
    if (txt.isEmpty) return;
    setState(() {
      _checklist.add(NoteChecklistItem(id: const Uuid().v4(), text: txt));
      checkCtrl.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorPreset = noteColorById(_colorId);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: Color.alphaBlend(
        dark ? colorPreset.darkTint : colorPreset.lightTint,
        Theme.of(context).colorScheme.surface,
      ),
      title: Text(
        widget.note == null
            ? tr('یادداشت جدید', 'New note')
            : tr('ویرایش یادداشت', 'Edit note'),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Color picker dots
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      tr('رنگ:', 'Color:'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    ...noteColorPresets.map((p) {
                      final sel = p.id == _colorId;
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _colorId = p.id),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: p.id == 'default'
                                ? Theme.of(context).dividerColor
                                : p.accent.withValues(alpha: .72),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: sel
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Colors.transparent,
                              width: 2.2,
                            ),
                          ),
                          child: sel
                              ? const Icon(
                                  Icons.check,
                                  size: 14,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 10),
                // Tag selector
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: noteTags.map((t) {
                    final sel = _tag == t.id;
                    return ChoiceChip(
                      label: Text(
                        widget.english ? t.en : t.fa,
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: sel,
                      onSelected: (_) =>
                          setState(() => _tag = sel ? '' : t.id),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('note-title'),
                  controller: title,
                  maxLength: 120,
                  decoration: InputDecoration(
                    labelText: tr('عنوان دلخواه', 'Title (optional)'),
                  ),
                ),
                const SizedBox(height: 8),
                // Quick formatting helper buttons
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final chip in [
                        '• نکته: ',
                        '★ مهم: ',
                        '❓ سؤال: ',
                        '✓ جمع‌بندی: ',
                      ])
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: ActionChip(
                            label: Text(
                              chip.trim(),
                              style: const TextStyle(fontSize: 11),
                            ),
                            onPressed: () => _insertSnippet(chip),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('note-body'),
                  controller: body,
                  minLines: 4,
                  maxLines: 10,
                  maxLength: 12000,
                  style: TextStyle(fontSize: 14 * _fontScale),
                  decoration: InputDecoration(
                    labelText: tr('متن یادداشت', 'Note'),
                  ),
                  validator: (value) =>
                      (value == null || value.trim().isEmpty) &&
                          _checklist.isEmpty &&
                          _imagePaths.isEmpty
                      ? tr('متن یادداشت را بنویس.', 'Write a note.')
                      : null,
                ),
                // Font scale slider
                Row(
                  children: [
                    Text(
                      tr('اندازه متن:', 'Text size:'),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    Expanded(
                      child: Slider(
                        value: _fontScale,
                        min: 0.85,
                        max: 1.35,
                        divisions: 5,
                        onChanged: (v) => setState(() => _fontScale = v),
                      ),
                    ),
                  ],
                ),
                // Checklist editor
                const SizedBox(height: 4),
                Text(
                  tr('چک‌لیست داخل یادداشت:', 'Checklist:'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                ..._checklist.map(
                  (item) => Row(
                    children: [
                      Checkbox(
                        value: item.done,
                        onChanged: (v) => setState(() {
                          _checklist = _checklist
                              .map(
                                (c) => c.id == item.id
                                    ? c.copyWith(done: v == true)
                                    : c,
                              )
                              .toList();
                        }),
                      ),
                      Expanded(
                        child: Text(
                          item.text,
                          style: TextStyle(
                            fontSize: 12,
                            decoration: item.done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () => setState(
                          () => _checklist.removeWhere((c) => c.id == item.id),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: checkCtrl,
                        decoration: InputDecoration(
                          hintText: tr('مورد چک‌لیست…', 'Add checklist item…'),
                          isDense: true,
                        ),
                        onSubmitted: (_) => _addChecklistItem(),
                      ),
                    ),
                    IconButton(
                      onPressed: _addChecklistItem,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                // Photo attachments
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _attachImage(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 16),
                      label: Text(tr('عکس از گالری', 'Gallery photo')),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _attachImage(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 16),
                      label: Text(tr('دوربین', 'Camera')),
                    ),
                  ],
                ),
                if (_imagePaths.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _imagePaths.map((path) {
                      final file = File(path);
                      return Stack(
                        children: [
                          InkWell(
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (_) => Dialog(
                                child: InteractiveViewer(
                                  child: file.existsSync()
                                      ? Image.file(file)
                                      : const Padding(
                                          padding: EdgeInsets.all(24),
                                          child: Icon(Icons.broken_image),
                                        ),
                                ),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(
                                width: 68,
                                height: 68,
                                child: file.existsSync()
                                    ? Image.file(file, fit: BoxFit.cover)
                                    : Container(
                                        color: Colors.black12,
                                        child: const Icon(Icons.broken_image),
                                      ),
                              ),
                            ),
                          ),
                          PositionedDirectional(
                            top: -6,
                            end: -6,
                            child: IconButton(
                              icon: const Icon(Icons.cancel, size: 18),
                              color: Colors.redAccent,
                              onPressed: () => setState(
                                () => _imagePaths.remove(path),
                              ),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('انصراف', 'Cancel')),
        ),
        FilledButton(
          key: const Key('save-note'),
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, (
                title: title.text.trim(),
                body: body.text.trim(),
                meta: NoteMeta(
                  colorId: _colorId,
                  tag: _tag,
                  fontScale: _fontScale,
                  checklist: _checklist,
                  imagePaths: _imagePaths,
                ),
              ));
            }
          },
          child: Text(tr('ذخیره', 'Save')),
        ),
      ],
    );
  }
}

class NoteTile extends StatelessWidget {
  const NoteTile({
    required this.note,
    this.meta = const NoteMeta(),
    required this.onEdit,
    required this.onDelete,
    required this.onPin,
    this.onToggleChecklist,
    this.english = false,
    super.key,
  });
  final Note note;
  final NoteMeta meta;
  final VoidCallback onEdit, onDelete, onPin;
  final ValueChanged<String>? onToggleChecklist;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final preset = noteColorById(meta.colorId);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = dark ? preset.darkTint : preset.lightTint;
    final surface = Color.alphaBlend(
      tint,
      Theme.of(context).colorScheme.surface,
    );
    final tagInfo = noteTags.where((t) => t.id == meta.tag).firstOrNull;
    final firstPhoto = meta.imagePaths
        .map((p) => File(p))
        .where((f) => f.existsSync())
        .firstOrNull;

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onEdit,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          constraints: const BoxConstraints(minHeight: 154),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: note.pinned
                  ? AppColors.amberOf(context).withValues(alpha: .5)
                  : meta.colorId != 'default'
                  ? preset.accent.withValues(alpha: .35)
                  : Theme.of(context).dividerColor,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      note.title.isEmpty
                          ? (english ? 'Untitled note' : 'یادداشت بی‌عنوان')
                          : note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (note.pinned)
                    Icon(
                      Icons.push_pin_rounded,
                      size: 14,
                      color: AppColors.amberOf(context),
                    ),
                  PopupMenuButton<String>(
                    tooltip: english ? 'Note actions' : 'گزینه‌های یادداشت',
                    padding: EdgeInsets.zero,
                    onSelected: (value) {
                      if (value == 'pin') {
                        onPin();
                      } else if (value == 'edit') {
                        onEdit();
                      } else {
                        onDelete();
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(english ? 'Edit' : 'ویرایش'),
                      ),
                      PopupMenuItem(
                        value: 'pin',
                        child: Text(
                          note.pinned
                              ? (english ? 'Unpin' : 'برداشتن سنجاق')
                              : (english ? 'Pin' : 'سنجاق کردن'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'trash',
                        child: Text(
                          english ? 'Move to trash' : 'انتقال به سطل زباله',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (tagInfo != null) ...[
                const SizedBox(height: 4),
                MiniCapsuleBadge(
                  label: english ? tagInfo.en : tagInfo.fa,
                  color: preset.accent,
                ),
              ],
              if (firstPhoto != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    height: 82,
                    width: double.infinity,
                    child: Image.file(firstPhoto, fit: BoxFit.cover),
                  ),
                ),
              ],
              if (note.body.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  note.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12 * meta.fontScale,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.65,
                  ),
                ),
              ],
              if (meta.checklist.isNotEmpty) ...[
                const SizedBox(height: 6),
                ...meta.checklist.take(3).map(
                  (item) => InkWell(
                    onTap: onToggleChecklist == null
                        ? null
                        : () => onToggleChecklist!(item.id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          Icon(
                            item.done
                                ? Icons.check_box_rounded
                                : Icons.check_box_outline_blank_rounded,
                            size: 15,
                            color: item.done
                                ? Theme.of(context).colorScheme.primary
                                : AppColors.mutedOf(context),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              item.text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                decoration: item.done
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                formatJalali(note.updatedAt),
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.mutedOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
