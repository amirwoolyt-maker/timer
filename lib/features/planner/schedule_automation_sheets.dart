// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/icon_color_picker.dart';
import '../../data/konkoor_db/konkoor_db.dart';
import 'planner_assets.dart';
import 'schedule_rule_engine.dart';

const _rahyarPlatformChannel = MethodChannel('rahyar/platform');

class _SheetControllers extends StatefulWidget {
  const _SheetControllers({required this.controllers, required this.child});
  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<_SheetControllers> createState() => _SheetControllersState();
}

class _SheetControllersState extends State<_SheetControllers> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

const List<String> _dayShortFa = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
const List<String> _dayShortEn = ['Sa', 'Su', 'Mo', 'Tu', 'We', 'Th', 'Fr'];
const List<String> _quickColors = [
  '#6366F1',
  '#10B981',
  '#EC4899',
  '#F59E0B',
  '#3B82F6',
  '#EF4444',
  '#8B5CF6',
];
const List<String> _quickIcons = [
  'study',
  'math',
  'physics',
  'chemistry',
  'biology',
  'literature',
  'language',
  'exam',
  'review',
  'homework',
];

Color _parseColor(String hex) {
  final clean = hex.replaceAll('#', '').trim();
  if (clean.length == 6) {
    final val = int.tryParse('FF$clean', radix: 16);
    if (val != null) return Color(val);
  }
  return const Color(0xFF6366F1);
}

/// Opens a solid-surface modal bottom sheet to create a recurring class/study
/// rule with Jalali start date, end date, weekdays, and date/range exceptions.
Future<({int writtenBlocks, int writtenDays})?> showRecurringRuleSheet(
  BuildContext context, {
  required KonkoorPlannerRepository repo,
  required bool english,
  required List<ScheduleColumn> columns,
  required DateTime initialDate,
}) async {
  final effectiveColumns = columns.isEmpty
      ? DailySchedule.defaultKonkoorColumns
      : columns;
  final titleCtrl = TextEditingController();
  final startDateCtrl = TextEditingController(
    text: formatJalaliSlashDate(initialDate, english: true),
  );
  final endDateCtrl = TextEditingController(
    text: formatJalaliSlashDate(
      initialDate.add(const Duration(days: 29)),
      english: true,
    ),
  );
  final startTimeCtrl = TextEditingController(text: '16:00');
  final endTimeCtrl = TextEditingController(text: '17:30');
  final tagsCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  final exFromCtrl = TextEditingController();
  final exToCtrl = TextEditingController();
  final exReasonCtrl = TextEditingController();

  var selectedColumnId = effectiveColumns.any((c) => c.id == kColumnTimeSlotId)
      ? kColumnTimeSlotId
      : effectiveColumns.first.id;
  var selectedWeekdays = <int>{0, 1, 2, 3, 4, 5, 6};
  var iconKey = 'study';
  var colorHex = '#6366F1';
  var exceptions = <ScheduleExceptionEntry>[];
  String? exError;
  var saving = false;

  RuleExpansionPreview computePreview() {
    final sDate = parseFlexibleDate(startDateCtrl.text);
    final eDate = parseFlexibleDate(endDateCtrl.text);
    final sMin = StudyBlock.parseHHmmToMinutes(
      startTimeCtrl.text,
      allowEndOfDay: false,
    );
    final eMin = StudyBlock.parseHHmmToMinutes(
      endTimeCtrl.text,
      allowEndOfDay: true,
    );
    if (sDate == null || eDate == null) {
      return RuleExpansionPreview(
        blocksByDate: const {},
        skippedDates: const [],
        warnings: const [],
        errors: [
          english
              ? 'Enter valid start & end dates (e.g. 1405/10/10).'
              : 'تاریخ شروع و پایان را با قالب درست وارد کن (مثلاً 1405/10/10).',
        ],
      );
    }
    if (sMin == null || eMin == null) {
      return RuleExpansionPreview(
        blocksByDate: const {},
        skippedDates: const [],
        warnings: const [],
        errors: [
          english
              ? 'Enter valid start & end times (HH:mm, e.g. 16:00).'
              : 'ساعت شروع و پایان را به شکل درست وارد کن (مثلاً 16:00).',
        ],
      );
    }
    if (selectedWeekdays.isEmpty) {
      return RuleExpansionPreview(
        blocksByDate: const {},
        skippedDates: const [],
        warnings: const [],
        errors: [
          english
              ? 'Select at least one weekday.'
              : 'حداقل یک روز هفته را انتخاب کن.',
        ],
      );
    }
    final rule = RecurringScheduleRule(
      id: titleCtrl.text.trim().isEmpty ? 'preview' : titleCtrl.text.trim(),
      title: titleCtrl.text.trim().isEmpty ? (english ? 'Class' : 'کلاس') : titleCtrl.text.trim(),
      startMinutes: sMin,
      endMinutes: eMin,
      startDate: sDate,
      endDate: eDate,
      weekdays: selectedWeekdays.toList()..sort(),
      columnId: selectedColumnId,
      iconKey: iconKey,
      colorHex: colorHex,
      tags: tagsCtrl.text
          .split(RegExp(r'[,،]'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      note: noteCtrl.text.trim(),
      exceptions: exceptions,
    );
    return expandRecurringRules([rule], english: english);
  }

  return showModalBottomSheet<({int writtenBlocks, int writtenDays})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _SheetControllers(
      controllers: [
        titleCtrl,
        startDateCtrl,
        endDateCtrl,
        startTimeCtrl,
        endTimeCtrl,
        tagsCtrl,
        noteCtrl,
        exFromCtrl,
        exToCtrl,
        exReasonCtrl,
      ],
      child: StatefulBuilder(
        builder: (ctx, setState) {
          final theme = Theme.of(ctx);
          final scheme = theme.colorScheme;
          final solid =
              theme.bottomSheetTheme.backgroundColor ?? scheme.surface;
          final muted = AppColors.mutedOf(ctx);
          final preview = computePreview();
          final canSave = !saving &&
              titleCtrl.text.trim().isNotEmpty &&
              preview.errors.isEmpty &&
              preview.generatedCount > 0;

          void setQuickEndDays(int days) {
            final base = parseFlexibleDate(startDateCtrl.text) ?? initialDate;
            endDateCtrl.text = formatJalaliSlashDate(
              base.add(Duration(days: days - 1)),
              english: true,
            );
            setState(() {});
          }

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: Material(
              key: const Key('recurring-rule-sheet'),
              color: solid,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: theme.dividerColor,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(Icons.date_range_rounded, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              english
                                  ? 'Recurring rule & exceptions'
                                  : 'ساخت برنامه تکرارشونده و استثنا',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      Text(
                        english
                            ? 'Create a class or study block from a Jalali start date until an end date, skipping any canceled days or weeks.'
                            : 'یک درس یا کلاس را از تاریخ شروع تا تاریخ پایان (شمسی) بچین و روزها یا هفته‌های تعطیل را استثنا کن.',
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('rule-title-input'),
                        controller: titleCtrl,
                        maxLength: 80,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          counterText: '',
                          labelText: english
                              ? 'Subject / class name'
                              : 'نام درس یا کلاس',
                          hintText: english
                              ? 'e.g. Farsi class'
                              : 'مثلاً: کلاس فارسی',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('rule-start-time'),
                              controller: startTimeCtrl,
                              textDirection: TextDirection.ltr,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: english ? 'Start (HH:mm)' : 'ساعت شروع',
                                hintText: '16:00',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              key: const Key('rule-end-time'),
                              controller: endTimeCtrl,
                              textDirection: TextDirection.ltr,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: english ? 'End (HH:mm)' : 'ساعت پایان',
                                hintText: '17:30',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              key: const Key('rule-start-date'),
                              controller: startDateCtrl,
                              textDirection: TextDirection.ltr,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: english
                                    ? 'Start date (Jalali)'
                                    : 'تاریخ شروع (شمسی)',
                                hintText: '1405/10/09',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              key: const Key('rule-end-date'),
                              controller: endDateCtrl,
                              textDirection: TextDirection.ltr,
                              onChanged: (_) => setState(() {}),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: english
                                    ? 'End date (Jalali)'
                                    : 'تا تاریخ (شمسی)',
                                hintText: '1405/11/05',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final preset in [(7, '۷ روز'), (30, '۱ ماه'), (60, '۲ ماه'), (90, '۳ ماه')])
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                english ? '${preset.$1}d' : preset.$2,
                                style: const TextStyle(fontSize: 11),
                              ),
                              onPressed: () => setQuickEndDays(preset.$1),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        english ? 'Weekdays' : 'روزهای هفته',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (var i = 0; i < 7; i++)
                            FilterChip(
                              key: Key('rule-day-$i'),
                              visualDensity: VisualDensity.compact,
                              label: Text(english ? _dayShortEn[i] : _dayShortFa[i]),
                              selected: selectedWeekdays.contains(i),
                              onSelected: (on) => setState(() {
                                if (on) {
                                  selectedWeekdays.add(i);
                                } else {
                                  selectedWeekdays.remove(i);
                                }
                              }),
                            ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              english ? 'All' : 'همه',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onPressed: () => setState(
                              () => selectedWeekdays = {0, 1, 2, 3, 4, 5, 6},
                            ),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              english ? 'Even' : 'زوج',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onPressed: () => setState(
                              () => selectedWeekdays = {0, 2, 4},
                            ),
                          ),
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              english ? 'Odd' : 'فرد',
                              style: const TextStyle(fontSize: 11),
                            ),
                            onPressed: () => setState(
                              () => selectedWeekdays = {1, 3, 5},
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Column + icon + color row
                      DropdownButtonFormField<String>(
                        value: selectedColumnId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: english ? 'Column' : 'ستون جدول',
                        ),
                        items: effectiveColumns
                            .map(
                              (c) => DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  displayColumnTitle(c, english: english),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => selectedColumnId = v);
                        },
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final c in _quickColors)
                            InkWell(
                              onTap: () => setState(() => colorHex = c),
                              borderRadius: BorderRadius.circular(99),
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: _parseColor(c),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: colorHex == c
                                        ? scheme.onSurface
                                        : Colors.transparent,
                                    width: 2.2,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 5,
                        children: [
                          for (final k in _quickIcons)
                            ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              label: Icon(
                                resolveIconByKey(k),
                                size: 16,
                              ),
                              selected: iconKey == k,
                              onSelected: (_) => setState(() => iconKey = k),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Exceptions box
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: scheme.surface.withValues(alpha: .55),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: theme.dividerColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              english
                                  ? 'Exceptions / canceled dates'
                                  : 'استثناها و روزهای تعطیل این کلاس',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const Key('rule-ex-from'),
                                    controller: exFromCtrl,
                                    textDirection: TextDirection.ltr,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: english
                                          ? 'From date'
                                          : 'از تاریخ',
                                      hintText: '1405/10/10',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    key: const Key('rule-ex-to'),
                                    controller: exToCtrl,
                                    textDirection: TextDirection.ltr,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      labelText: english
                                          ? 'To (optional)'
                                          : 'تا (اختیاری)',
                                      hintText: '1405/10/16',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    key: const Key('rule-ex-reason'),
                                    controller: exReasonCtrl,
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: english
                                          ? 'Reason (e.g. canceled)'
                                          : 'علت (مثلاً: تعطیلی این هفته)',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(
                                  key: const Key('rule-add-ex'),
                                  onPressed: () {
                                    final f = parseFlexibleDate(exFromCtrl.text);
                                    final tRaw = exToCtrl.text.trim();
                                    final t = tRaw.isEmpty
                                        ? f
                                        : parseFlexibleDate(tRaw);
                                    if (f == null || t == null || t.isBefore(f)) {
                                      setState(() {
                                        exError = english
                                            ? 'Enter valid exception date(s).'
                                            : 'تاریخ استثنا معتبر نیست.';
                                      });
                                      return;
                                    }
                                    setState(() {
                                      exError = null;
                                      exceptions = [
                                        ...exceptions,
                                        ScheduleExceptionEntry(
                                          from: f,
                                          to: t,
                                          reason: exReasonCtrl.text.trim(),
                                        ),
                                      ];
                                      exFromCtrl.clear();
                                      exToCtrl.clear();
                                      exReasonCtrl.clear();
                                    });
                                  },
                                  icon: const Icon(Icons.add_rounded, size: 16),
                                  label: Text(english ? 'Add' : 'افزودن'),
                                ),
                              ],
                            ),
                            if (exError != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                exError!,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.error,
                                ),
                              ),
                            ],
                            if (exceptions.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (var i = 0; i < exceptions.length; i++)
                                    Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        exceptions[i].label(english: english),
                                        style: const TextStyle(fontSize: 10.5),
                                      ),
                                      onDeleted: () => setState(() {
                                        exceptions = [
                                          for (var j = 0; j < exceptions.length; j++)
                                            if (j != i) exceptions[j],
                                        ];
                                      }),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Live preview banner
                      Container(
                        key: const Key('rule-preview-box'),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (preview.errors.isNotEmpty
                                  ? scheme.error
                                  : scheme.primary)
                              .withValues(alpha: .1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: (preview.errors.isNotEmpty
                                    ? scheme.error
                                    : scheme.primary)
                                .withValues(alpha: .3),
                          ),
                        ),
                        child: Text(
                          preview.errors.isNotEmpty
                              ? preview.errors.first
                              : (english
                                    ? '${preview.generatedCount} blocks across ${preview.affectedDaysCount} days (${preview.skippedDates.length} exception day(s) skipped).'
                                    : 'پیش‌نمایش: ${faDigits(preview.generatedCount)} بازه در ${faDigits(preview.affectedDaysCount)} روز ساخته می‌شود (${faDigits(preview.skippedDates.length)} روز استثنا رد می‌شود).'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: preview.errors.isNotEmpty
                                ? scheme.error
                                : scheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('rule-save-btn'),
                        onPressed: !canSave
                            ? null
                            : () async {
                                setState(() => saving = true);
                                try {
                                  final sDate = parseFlexibleDate(startDateCtrl.text)!;
                                  final eDate = parseFlexibleDate(endDateCtrl.text)!;
                                  final sMin = StudyBlock.parseHHmmToMinutes(
                                    startTimeCtrl.text,
                                    allowEndOfDay: false,
                                  )!;
                                  final eMin = StudyBlock.parseHHmmToMinutes(
                                    endTimeCtrl.text,
                                    allowEndOfDay: true,
                                  )!;
                                  final rule = RecurringScheduleRule(
                                    id: const Uuid().v4().substring(0, 8),
                                    title: titleCtrl.text.trim(),
                                    startMinutes: sMin,
                                    endMinutes: eMin,
                                    startDate: sDate,
                                    endDate: eDate,
                                    weekdays: selectedWeekdays.toList()..sort(),
                                    columnId: selectedColumnId,
                                    iconKey: iconKey,
                                    colorHex: colorHex,
                                    tags: tagsCtrl.text
                                        .split(RegExp(r'[,،]'))
                                        .map((e) => e.trim())
                                        .where((e) => e.isNotEmpty)
                                        .toList(),
                                    note: noteCtrl.text.trim(),
                                    exceptions: exceptions,
                                  );
                                  final expanded = expandRecurringRules(
                                    [rule],
                                    english: english,
                                  );
                                  final result = await applyExpandedRulesToRepo(
                                    repo: repo,
                                    preview: expanded,
                                  );
                                  if (ctx.mounted) {
                                    Navigator.pop(ctx, (
                                      writtenBlocks: result.writtenBlocks,
                                      writtenDays: result.writtenDays,
                                    ));
                                  }
                                } finally {
                                  if (ctx.mounted) setState(() => saving = false);
                                }
                              },
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(
                          saving
                              ? (english ? 'Saving...' : 'در حال ثبت...')
                              : (english
                                    ? 'Apply to schedule'
                                    : 'ثبت یکجا روی برنامه'),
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

/// Opens the AI JSON Schedule Import sheet with a complete downloadable/copyable
/// prompt, live JSON validator & preview, and safe merge/replace import.
Future<({int writtenBlocks, int writtenDays})?> showAiScheduleImportSheet(
  BuildContext context, {
  required KonkoorPlannerRepository repo,
  required bool english,
  required List<ScheduleColumn> columns,
  required DateTime today,
}) async {
  final promptText = buildScheduleAiPrompt(today: today, columns: columns);
  final jsonCtrl = TextEditingController();
  AiScheduleImportPlan? plan;
  var replaceExisting = false;
  var showPromptPreview = false;
  var busy = false;
  String? statusNotice;

  Future<void> copyPrompt(StateSetter setState) async {
    await Clipboard.setData(ClipboardData(text: promptText));
    setState(() {
      statusNotice = english
          ? 'Prompt copied to clipboard.'
          : 'متن راهنما کپی شد. کنار توضیح خودت به هوش مصنوعی بده.';
    });
  }

  Future<void> downloadPromptTxt(StateSetter setState) async {
    try {
      final res = await _rahyarPlatformChannel.invokeMethod<Object?>(
        'saveTextFile',
        {
          'content': promptText,
          'fileName': 'rahyar-schedule-prompt.txt',
        },
      );
      final map = res is Map ? res : const {};
      final mode = '${map['mode'] ?? ''}';
      if (mode == 'cancelled') return;
      setState(() {
        statusNotice = mode == 'downloads'
            ? (english
                  ? 'Saved rahyar-schedule-prompt.txt to Downloads.'
                  : 'فایل rahyar-schedule-prompt.txt در پوشه دانلودها ذخیره شد.')
            : (english
                  ? 'Prompt text file saved successfully.'
                  : 'فایل متنی پرامپت با موفقیت ذخیره شد.');
      });
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: promptText));
      setState(() {
        statusNotice = english
            ? 'File download runs on Android builds; prompt copied to clipboard instead.'
            : 'دانلود مستقیم روی نسخه اندروید فعال است؛ متن راهنما در کلیپ‌بورد کپی شد.';
      });
    } catch (_) {
      try {
        await _rahyarPlatformChannel.invokeMethod('shareTextFile', {
          'content': promptText,
          'fileName': 'rahyar-schedule-prompt.txt',
          'title': english
              ? 'Rahyar AI Schedule Prompt'
              : 'پرامپت برنامه‌ریزی راهیار',
        });
      } catch (e) {
        setState(() {
          statusNotice = english
              ? 'Could not save file: $e'
              : 'ذخیره فایل انجام نشد؛ از دکمه کپی استفاده کن.';
        });
      }
    }
  }

  return showModalBottomSheet<({int writtenBlocks, int writtenDays})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) => _SheetControllers(
      controllers: [jsonCtrl],
      child: StatefulBuilder(
        builder: (ctx, setState) {
          final theme = Theme.of(ctx);
          final scheme = theme.colorScheme;
          final solid =
              theme.bottomSheetTheme.backgroundColor ?? scheme.surface;
          final muted = AppColors.mutedOf(ctx);

          final canApply = !busy &&
              plan != null &&
              !plan!.hasErrors &&
              plan!.hasContent;

          return Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
            child: Material(
              key: const Key('ai-import-sheet'),
              color: solid,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: theme.dividerColor,
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Icon(Icons.auto_awesome_rounded, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              english
                                  ? 'Smart AI schedule import'
                                  : 'ورود هوشمند برنامه با هوش مصنوعی',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Step 1: Complete AI prompt (copy + download .txt)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: .09),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: scheme.primary.withValues(alpha: .28),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              english
                                  ? '1. Get the complete prompt'
                                  : '۱. پرامپت کامل را کپی یا دانلود کن',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              english
                                  ? 'Includes today\'s exact Jalali date, weekdays, columns, and exception rules.'
                                  : 'شامل تاریخ دقیق امروز، ستون‌های جدول، روزهای هفته، قوانین تعطیلی و نمونه آماده است.',
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.icon(
                                  key: const Key('ai-copy-prompt'),
                                  onPressed: () => copyPrompt(setState),
                                  icon: const Icon(Icons.copy_rounded, size: 17),
                                  label: Text(
                                    english ? 'Copy prompt' : 'کپی پرامپت',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('ai-download-prompt'),
                                  onPressed: () => downloadPromptTxt(setState),
                                  icon: const Icon(
                                    Icons.download_rounded,
                                    size: 17,
                                  ),
                                  label: Text(
                                    english ? 'Download .txt' : 'دانلود فایل txt',
                                  ),
                                ),
                              ],
                            ),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton.icon(
                                key: const Key('ai-toggle-prompt-preview'),
                                onPressed: () => setState(
                                  () => showPromptPreview = !showPromptPreview,
                                ),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                ),
                                icon: Icon(
                                  showPromptPreview
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  showPromptPreview
                                      ? (english
                                            ? 'Hide prompt text'
                                            : 'بستن متن پرامپت')
                                      : (english
                                            ? 'Preview prompt text'
                                            : 'مشاهده متن کامل پرامپت'),
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ),
                            if (showPromptPreview)
                              Container(
                                constraints: const BoxConstraints(maxHeight: 160),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: scheme.surface.withValues(alpha: .8),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: theme.dividerColor),
                                ),
                                child: SingleChildScrollView(
                                  child: SelectableText(
                                    promptText,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (statusNotice != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          statusNotice!,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      // Step 2: Paste AI JSON
                      Text(
                        english
                            ? '2. Paste AI JSON output'
                            : '۲. خروجی JSON هوش مصنوعی را بچسبان',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('ai-json-input'),
                        controller: jsonCtrl,
                        minLines: 4,
                        maxLines: 8,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                        ),
                        decoration: InputDecoration(
                          hintText: '{ "rules": [ ... ] }',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            key: const Key('ai-paste-clipboard'),
                            onPressed: () async {
                              final data = await Clipboard.getData(
                                Clipboard.kTextPlain,
                              );
                              final text = data?.text ?? '';
                              if (text.trim().isEmpty) return;
                              jsonCtrl.text = text;
                              setState(() {
                                plan = parseAiScheduleJson(
                                  jsonCtrl.text,
                                  english: english,
                                );
                              });
                            },
                            icon: const Icon(Icons.paste_rounded, size: 16),
                            label: Text(
                              english ? 'Paste & check' : 'چسباندن و بررسی',
                            ),
                          ),
                          FilledButton.tonalIcon(
                            key: const Key('ai-validate-btn'),
                            onPressed: () => setState(() {
                              plan = parseAiScheduleJson(
                                jsonCtrl.text,
                                english: english,
                              );
                            }),
                            icon: const Icon(Icons.fact_check_outlined, size: 16),
                            label: Text(
                              english ? 'Preview' : 'بررسی و پیش‌نمایش',
                            ),
                          ),
                        ],
                      ),
                      if (plan != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          key: const Key('ai-preview-card'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: (plan!.hasErrors
                                    ? scheme.error
                                    : scheme.primary)
                                .withValues(alpha: .09),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: (plan!.hasErrors
                                      ? scheme.error
                                      : scheme.primary)
                                  .withValues(alpha: .3),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (plan!.hasErrors) ...[
                                for (final err in plan!.errors)
                                  Text(
                                    '• $err',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: scheme.error,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                              ] else if (plan!.isNativeBackup) ...[
                                Text(
                                  english
                                      ? 'Valid full backup: ${plan!.nativeSchedulesCount} days ready to import.'
                                      : 'فایل پشتیبان معتبر: ${faDigits(plan!.nativeSchedulesCount)} روز آماده ثبت است.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: scheme.primary,
                                  ),
                                ),
                              ] else ...[
                                Text(
                                  english
                                      ? '${plan!.expansion.generatedCount} blocks in ${plan!.expansion.affectedDaysCount} days (${plan!.expansion.skippedDates.length} exceptions skipped, ${plan!.holidays.length} holidays).'
                                      : 'آماده ثبت: ${faDigits(plan!.expansion.generatedCount)} بازه در ${faDigits(plan!.expansion.affectedDaysCount)} روز (${faDigits(plan!.expansion.skippedDates.length)} استثنا رد شد · ${faDigits(plan!.holidays.length)} تعطیلی)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: scheme.primary,
                                  ),
                                ),
                              ],
                              if (plan!.sampleLines.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                for (final line in plan!.sampleLines)
                                  Text(
                                    '• $line',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                              ],
                              if (plan!.warnings.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                for (final warn in plan!.warnings.take(4))
                                  Text(
                                    '! $warn',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.amberOf(ctx),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: replaceExisting,
                        onChanged: (v) => setState(() => replaceExisting = v),
                        title: Text(
                          english
                              ? 'Replace current schedule'
                              : 'جایگزین کردن کل برنامه فعلی',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        subtitle: Text(
                          english
                              ? 'Off = merge safely with existing days'
                              : 'خاموش = ادغام امن با برنامه قبلی',
                          style: TextStyle(fontSize: 10.5, color: muted),
                        ),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        key: const Key('ai-apply-btn'),
                        onPressed: !canApply
                            ? null
                            : () async {
                                setState(() => busy = true);
                                try {
                                  final activePlan = plan!;
                                  if (activePlan.isNativeBackup &&
                                      activePlan.nativePayload != null) {
                                    await repo.importJson(
                                      activePlan.nativePayload!,
                                      replaceExisting: replaceExisting,
                                    );
                                    if (ctx.mounted) {
                                      Navigator.pop(ctx, (
                                        writtenBlocks:
                                            activePlan.nativeSchedulesCount,
                                        writtenDays:
                                            activePlan.nativeSchedulesCount,
                                      ));
                                    }
                                    return;
                                  }
                                  if (activePlan.customIntervals != null) {
                                    await repo.saveTimeIntervals(
                                      activePlan.customIntervals!,
                                    );
                                  }
                                  if (activePlan.customColumns != null) {
                                    await repo.saveDefaultColumns(
                                      activePlan.customColumns!,
                                    );
                                  }
                                  final result = await applyExpandedRulesToRepo(
                                    repo: repo,
                                    preview: activePlan.expansion,
                                    fullDayHolidays: activePlan.holidays,
                                    replaceExisting: replaceExisting,
                                  );
                                  if (ctx.mounted) {
                                    Navigator.pop(ctx, (
                                      writtenBlocks: result.writtenBlocks,
                                      writtenDays: result.writtenDays,
                                    ));
                                  }
                                } finally {
                                  if (ctx.mounted) setState(() => busy = false);
                                }
                              },
                        icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                        label: Text(
                          busy
                              ? (english ? 'Applying...' : 'در حال ثبت...')
                              : (english
                                    ? 'Apply schedule'
                                    : 'اعمال برنامه روی نقشه هفتگی'),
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
